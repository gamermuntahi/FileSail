param(
    [string]$SignThumbprint = $env:FILESAIL_SIGN_THUMBPRINT,
    [string]$TimestampUrl = 'http://timestamp.digicert.com'
)

$ErrorActionPreference = 'Stop'

$scriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$packageRoot = Split-Path -Parent $scriptDir
$appDir = Join-Path $packageRoot 'app'

if (Test-Path -LiteralPath $appDir) {
    $bat = Join-Path $appDir 'filesail.bat'
    $assetsDir = Join-Path $appDir 'assets'
    $outDir = $packageRoot
} else {
    $bat = Join-Path $scriptDir 'filesail.bat'
    $assetsDir = Join-Path $scriptDir 'assets'
    $outDir = $scriptDir
}

$versionFile = Join-Path $packageRoot 'VERSION'
if (-not (Test-Path -LiteralPath $versionFile)) { $versionFile = Join-Path $scriptDir 'VERSION' }

$uiSource = Join-Path $scriptDir 'Installer.cs'
$cliSource = Join-Path $scriptDir 'InstallerCLI.cs'
$commonSource = Join-Path $scriptDir 'InstallerCommon.cs'
$manifest = Join-Path $scriptDir 'Installer.manifest'
$assetBuilder = Join-Path $scriptDir 'build_assets.ps1'
$uiOutput = Join-Path $outDir 'FileSailInstaller.exe'
$cliOutput = Join-Path $outDir 'FileSailInstallerCLI.exe'
$checksumOutput = Join-Path $outDir 'SHA256SUMS.txt'

$logoSource = Join-Path $assetsDir 'logo.jpeg'
$icon = Join-Path $assetsDir 'logo.ico'
$logoMark = Join-Path $assetsDir 'logo-mark.png'

foreach ($required in @($bat, $versionFile, $uiSource, $cliSource, $commonSource, $manifest, $assetBuilder, $logoSource)) {
    if (-not (Test-Path -LiteralPath $required)) { throw "Missing: $required" }
}

$version = ([IO.File]::ReadAllText($versionFile)).Trim()
$semverPattern = '^[0-9]+\.[0-9]+\.[0-9]+(?:-[0-9A-Za-z.-]+)?(?:\+[0-9A-Za-z.-]+)?$'
if ($version -notmatch $semverPattern) {
    throw "Invalid version in $versionFile : '$version'. Use Semantic Versioning, for example 1.1.0."
}

$batText = [IO.File]::ReadAllText($bat)
$marker = "`$script:appVersion = '"
$markerIndex = $batText.IndexOf($marker)
if ($markerIndex -lt 0) { throw "Could not find the embedded appVersion fallback in $bat" }
$valueStart = $markerIndex + $marker.Length
$valueEnd = $batText.IndexOf("'", $valueStart)
if ($valueEnd -lt 0) { throw "Could not parse the embedded appVersion fallback in $bat" }
$embeddedVersion = $batText.Substring($valueStart, $valueEnd - $valueStart)
if ($embeddedVersion -ne $version) {
    throw "Version mismatch: VERSION is '$version' but filesail.bat embedded fallback is '$embeddedVersion'. Update both before building."
}

$numericVersion = ($version -split '[+-]', 2)[0]
$parts = $numericVersion.Split('.')
$assemblyVersion = '{0}.{1}.{2}.0' -f [int]$parts[0], [int]$parts[1], [int]$parts[2]
$versionLiteral = $version.Replace('\', '\\').Replace('"', '\"')
$copyrightLiteral = 'Copyright (c) 2026 ahrabd'

Write-Host "FileSail version: $version"

Write-Host "Generating logo assets..."
& $assetBuilder -Source $logoSource -IcoPath $icon -MarkPath $logoMark
Write-Host ""

$candidates = @(
    (Join-Path $env:WINDIR 'Microsoft.NET\Framework64\v4.0.30319\csc.exe'),
    (Join-Path $env:WINDIR 'Microsoft.NET\Framework\v4.0.30319\csc.exe'),
    (Join-Path $env:WINDIR 'Microsoft.NET\Framework64\v3.5\csc.exe'),
    (Join-Path $env:WINDIR 'Microsoft.NET\Framework\v3.5\csc.exe')
)
$csc = $candidates | Where-Object { Test-Path -LiteralPath $_ } | Select-Object -First 1
if (-not $csc) { throw 'Could not find csc.exe (.NET Framework C# compiler).' }

Write-Host "Using compiler: $csc"
Write-Host ""

$buildDir = Join-Path $env:TEMP ('FileSailBuild_' + [Guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $buildDir | Out-Null
$generatedVersion = Join-Path $buildDir 'BuildInfo.g.cs'
$generatedText = @"
using System.Reflection;
using System.Runtime.InteropServices;

#if CLI_BUILD
[assembly: AssemblyTitle("FileSail Console Installer")]
[assembly: AssemblyDescription("FileSail command-line installer for the FileSail terminal file manager")]
#else
[assembly: AssemblyTitle("FileSail Installer")]
[assembly: AssemblyDescription("FileSail graphical installer for the FileSail terminal file manager")]
#endif
[assembly: AssemblyConfiguration("")]
[assembly: AssemblyCompany("FileSail")]
[assembly: AssemblyProduct("FileSail")]
[assembly: AssemblyCopyright("$copyrightLiteral")]
[assembly: AssemblyTrademark("")]
[assembly: AssemblyCulture("")]
[assembly: ComVisible(false)]
[assembly: AssemblyVersion("$assemblyVersion")]
[assembly: AssemblyFileVersion("$assemblyVersion")]
[assembly: AssemblyInformationalVersion("$versionLiteral")]

namespace FileSailBuild
{
    internal static class BuildInfo
    {
        public const string Version = "$versionLiteral";
    }
}
"@
[IO.File]::WriteAllText($generatedVersion, $generatedText, (New-Object System.Text.UTF8Encoding($false)))

try {
    Write-Host "Building GUI installer (no console window, asInvoker manifest)..."
    & $csc /nologo /target:winexe /platform:anycpu /optimize+ /debug- /warn:4 `
        /win32icon:"$icon" `
        /win32manifest:"$manifest" `
        /resource:"$logoMark,FileSailLogo.png" `
        /out:"$uiOutput" `
        "$uiSource" "$commonSource" "$generatedVersion"
    if ($LASTEXITCODE -ne 0) { throw "GUI installer compilation failed with exit code $LASTEXITCODE" }

    Write-Host "Building CLI installer (console, asInvoker manifest)..."
    & $csc /nologo /target:exe /platform:anycpu /optimize+ /debug- /warn:4 `
        /define:CLI_BUILD `
        /win32icon:"$icon" `
        /win32manifest:"$manifest" `
        /out:"$cliOutput" `
        "$cliSource" "$commonSource" "$generatedVersion"
    if ($LASTEXITCODE -ne 0) { throw "CLI installer compilation failed with exit code $LASTEXITCODE" }
}
finally {
    Remove-Item -LiteralPath $buildDir -Recurse -Force -ErrorAction SilentlyContinue
}

# Optional Authenticode signing: only when the caller supplies the thumbprint of an
# existing, trusted code-signing certificate. Never creates or trusts a self-signed cert.
$signingRequested = -not [string]::IsNullOrWhiteSpace($SignThumbprint)
if ($signingRequested) {
    $thumb = ($SignThumbprint -replace '[^0-9A-Fa-f]', '').ToUpperInvariant()
    if ($thumb.Length -ne 40) { throw "Invalid code-signing certificate thumbprint: $SignThumbprint" }
    if ([string]::IsNullOrWhiteSpace($TimestampUrl)) { throw 'TimestampUrl is required when signing.' }

    $cert = $null
    foreach ($store in @('Cert:\CurrentUser\My', 'Cert:\LocalMachine\My')) {
        if (Test-Path -LiteralPath $store) {
            $cert = Get-ChildItem -LiteralPath $store -ErrorAction SilentlyContinue |
                Where-Object { $_.Thumbprint -eq $thumb } | Select-Object -First 1
        }
        if ($cert) { break }
    }
    if (-not $cert) { throw "Code-signing certificate $thumb was not found in CurrentUser\\My or LocalMachine\\My." }
    if (-not $cert.HasPrivateKey) { throw 'The selected code-signing certificate has no private key.' }
    $now = Get-Date
    if ($cert.NotBefore -gt $now -or $cert.NotAfter -lt $now) { throw 'The selected code-signing certificate is not currently valid.' }
    $codeSigningOid = '1.3.6.1.5.5.7.3.3'
    $hasCodeSigningEku = $false
    foreach ($eku in $cert.EnhancedKeyUsageList) {
        if ($eku.ObjectId -and $eku.ObjectId.Value -eq $codeSigningOid) { $hasCodeSigningEku = $true }
    }
    if (-not $hasCodeSigningEku) { throw 'The selected certificate is not valid for code signing (missing Code Signing EKU).' }

    $chain = New-Object System.Security.Cryptography.X509Certificates.X509Chain
    $chain.ChainPolicy.RevocationMode = [System.Security.Cryptography.X509Certificates.X509RevocationMode]::Online
    $isTrusted = $chain.Build($cert)
    if (-not $isTrusted) {
        $problems = ($chain.ChainStatus | ForEach-Object { $_.Status.ToString() }) -join ', '
        throw "Refusing to sign: the certificate chain is not trusted ($problems). Self-signed certificates are not treated as trusted."
    }

    $signtool = $null
    $cmd = Get-Command signtool.exe -ErrorAction SilentlyContinue
    if ($cmd) { $signtool = $cmd.Source }
    if (-not $signtool) {
        $kitRoots = @(
            (Join-Path ${env:ProgramFiles(x86)} 'Windows Kits\10\bin'),
            (Join-Path $env:ProgramFiles 'Windows Kits\10\bin'),
            (Join-Path ${env:ProgramFiles(x86)} 'Windows Kits\8.1\bin'),
            (Join-Path $env:ProgramFiles 'Windows Kits\8.1\bin')
        )
        foreach ($root in $kitRoots) {
            if ($root -and (Test-Path -LiteralPath $root)) {
                $found = Get-ChildItem -LiteralPath $root -Recurse -Filter 'signtool.exe' -ErrorAction SilentlyContinue |
                    Where-Object { $_.FullName -match '\\(x64|x86)\\' } | Sort-Object FullName -Descending | Select-Object -First 1
                if ($found) { $signtool = $found.FullName; break }
            }
        }
    }
    if (-not $signtool) { throw 'signtool.exe from the Windows SDK was not found; install the Windows SDK or build without signing.' }

    foreach ($exe in @($uiOutput, $cliOutput)) {
        Write-Host "Signing $exe ..."
        & $signtool sign /sha1 $thumb /fd sha256 /tr $TimestampUrl /td sha256 "$exe"
        if ($LASTEXITCODE -ne 0) { throw "signtool sign failed for $exe with exit code $LASTEXITCODE" }
        & $signtool verify /pa /v "$exe" | Out-Null
        if ($LASTEXITCODE -ne 0) { throw "signtool verify failed for $exe with exit code $LASTEXITCODE" }
    }
} else {
    Write-Host "Code signing: skipped (no trusted certificate configured; build is unsigned)."
}

# Verify embedded assembly metadata and version consistency.
foreach ($item in @(
    @{ Path = $uiOutput; Description = 'FileSail Installer' },
    @{ Path = $cliOutput; Description = 'FileSail Console Installer' }
)) {
    $vi = [Diagnostics.FileVersionInfo]::GetVersionInfo($item.Path)
    if ($vi.FileVersion -ne $assemblyVersion -or $vi.ProductVersion -ne $version) {
        throw "Version metadata mismatch for $($item.Path): FileVersion=$($vi.FileVersion) ProductVersion=$($vi.ProductVersion)"
    }
    if ($vi.CompanyName -ne 'FileSail' -or $vi.ProductName -ne 'FileSail' -or
        $vi.FileDescription -ne $item.Description -or $vi.LegalCopyright -ne $copyrightLiteral) {
        throw "Unexpected version metadata for $($item.Path): Company=$($vi.CompanyName) Product=$($vi.ProductName) Description=$($vi.FileDescription) Copyright=$($vi.LegalCopyright)"
    }
}

# Generate SHA-256 manifest for every release asset. Installers download the app
# assets from the latest GitHub release and verify them against this manifest.
$checksumEntries = @(
    @{ Name = 'FileSailInstaller.exe'; Path = $uiOutput },
    @{ Name = 'FileSailInstallerCLI.exe'; Path = $cliOutput },
    @{ Name = 'filesail.bat'; Path = $bat },
    @{ Name = 'logo.ico'; Path = $icon },
    @{ Name = 'VERSION'; Path = $versionFile }
)
$checksumLines = @()
foreach ($entry in $checksumEntries) {
    $hash = (Get-FileHash -LiteralPath $entry.Path -Algorithm SHA256).Hash.ToLowerInvariant()
    $checksumLines += ('{0}  {1}' -f $hash, $entry.Name)
}
[IO.File]::WriteAllText($checksumOutput, (($checksumLines -join "`n") + "`n"), (New-Object System.Text.UTF8Encoding($false)))
Write-Host ""
Write-Host "SHA-256 checksums written to: $checksumOutput"
foreach ($line in $checksumLines) { Write-Host "  $line" }

Write-Host ""
foreach ($item in @((Get-Item -LiteralPath $uiOutput), (Get-Item -LiteralPath $cliOutput))) {
    Write-Host ("Built: {0}  ({1:N1} KB)" -f $item.FullName, ($item.Length / 1KB))
}
Write-Host ""
Write-Host "Main installer (double-click): FileSailInstaller.exe"
Write-Host "Silent/scripting installer:    FileSailInstallerCLI.exe"
Write-Host "Release upload assets: FileSailInstaller.exe, FileSailInstallerCLI.exe, filesail.bat (from app\), logo.ico (from app\assets\), VERSION, SHA256SUMS.txt"
