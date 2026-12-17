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
$assetBuilder = Join-Path $scriptDir 'build_assets.ps1'
$uiOutput = Join-Path $outDir 'FileSailInstaller.exe'
$cliOutput = Join-Path $outDir 'FileSailInstallerCLI.exe'

$logoSource = Join-Path $assetsDir 'logo.jpeg'
$icon = Join-Path $assetsDir 'logo.ico'
$logoMark = Join-Path $assetsDir 'logo-mark.png'

foreach ($required in @($bat, $versionFile, $uiSource, $cliSource, $commonSource, $assetBuilder, $logoSource)) {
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

[assembly: AssemblyTitle("FileSail Installer")]
[assembly: AssemblyProduct("FileSail")]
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
    Write-Host "Building GUI installer (no console window)..."
    & $csc /nologo /target:winexe /platform:anycpu /optimize+ `
        /win32icon:"$icon" `
        /resource:"$logoMark,FileSailLogo.png" `
        /out:"$uiOutput" `
        "$uiSource" "$commonSource" "$generatedVersion"
    if ($LASTEXITCODE -ne 0) { throw "GUI installer compilation failed with exit code $LASTEXITCODE" }

    Write-Host "Building CLI installer (console)..."
    & $csc /nologo /target:exe /platform:anycpu /optimize+ `
        /win32icon:"$icon" `
        /out:"$cliOutput" `
        "$cliSource" "$commonSource" "$generatedVersion"
    if ($LASTEXITCODE -ne 0) { throw "CLI installer compilation failed with exit code $LASTEXITCODE" }
}
finally {
    Remove-Item -LiteralPath $buildDir -Recurse -Force -ErrorAction SilentlyContinue
}

Write-Host ""
foreach ($item in @((Get-Item -LiteralPath $uiOutput), (Get-Item -LiteralPath $cliOutput))) {
    Write-Host ("Built: {0}  ({1:N1} KB)" -f $item.FullName, ($item.Length / 1KB))
}
Write-Host ""
Write-Host "Main installer (double-click): FileSailInstaller.exe"
Write-Host "Silent/scripting installer:    FileSailInstallerCLI.exe"
