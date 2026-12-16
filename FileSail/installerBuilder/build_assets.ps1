# build_assets.ps1 - derive a square app icon and header mark from the full logo.
# Usage: powershell -ExecutionPolicy Bypass -File build_assets.ps1
param(
    [string]$Source = (Join-Path (Split-Path -Parent $PSScriptRoot) 'app\assets\logo.jpeg'),
    [string]$IcoPath = (Join-Path (Split-Path -Parent $PSScriptRoot) 'app\assets\logo.ico'),
    [string]$MarkPath = (Join-Path (Split-Path -Parent $PSScriptRoot) 'app\assets\logo-mark.png')
)

$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Drawing

if (-not (Test-Path -LiteralPath $Source)) { throw "Logo source not found: $Source" }

Add-Type -ReferencedAssemblies 'System.Drawing' -TypeDefinition @"
using System;
using System.Drawing;
using System.Drawing.Imaging;
using System.Runtime.InteropServices;

public sealed class LogoRow
{
    public int MinX;
    public int MaxX;
    public int Count;
}

public static class LogoSlicer
{
    // Return per-row ink bounds. Ink is any pixel darker than 200/255 luminance.
    public static LogoRow[] AnalyzeRows(string path)
    {
        using (Bitmap bmp = new Bitmap(path))
        {
            int w = bmp.Width;
            int h = bmp.Height;
            BitmapData data = bmp.LockBits(
                new Rectangle(0, 0, w, h),
                ImageLockMode.ReadOnly,
                PixelFormat.Format24bppRgb);

            byte[] buffer = new byte[data.Stride * h];
            Marshal.Copy(data.Scan0, buffer, 0, buffer.Length);
            bmp.UnlockBits(data);

            LogoRow[] rows = new LogoRow[h];
            for (int y = 0; y < h; y++)
            {
                int minX = int.MaxValue;
                int maxX = -1;
                int count = 0;
                for (int x = 0; x < w; x++)
                {
                    int i = y * data.Stride + x * 3;
                    int b = buffer[i];
                    int g = buffer[i + 1];
                    int r = buffer[i + 2];
                    int lum = (r * 299 + g * 587 + b * 114) / 1000;
                    if (lum < 200)
                    {
                        if (x < minX) minX = x;
                        if (x > maxX) maxX = x;
                        count++;
                    }
                }
                rows[y] = new LogoRow { MinX = minX, MaxX = maxX, Count = count };
            }
            return rows;
        }
    }
}
"@

function New-DrawingBitmap([int]$w, [int]$h) {
    return [Drawing.Bitmap]::new($w, $h, [Drawing.Imaging.PixelFormat]::Format32bppArgb)
}

function Set-HighQuality([Drawing.Graphics]$g) {
    $g.InterpolationMode = [Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
    $g.PixelOffsetMode = [Drawing.Drawing2D.PixelOffsetMode]::HighQuality
    $g.SmoothingMode = [Drawing.Drawing2D.SmoothingMode]::HighQuality
}

Write-Host "Analyzing logo: $Source"
$rows = [LogoSlicer]::AnalyzeRows($Source)
$height = $rows.Length

# Group row ranges that contain ink; blank gaps longer than 12 px split groups.
$inkRows = New-Object System.Collections.Generic.List[int]
for ($y = 0; $y -lt $height; $y++) {
    if ($rows[$y].Count -gt 0) { $inkRows.Add($y) }
}
if ($inkRows.Count -eq 0) { throw 'The logo contains no visible pixels.' }

$groups = New-Object System.Collections.Generic.List[object]
$start = $inkRows[0]
$prev = $inkRows[0]
for ($i = 1; $i -lt $inkRows.Count; $i++) {
    $y = $inkRows[$i]
    if (($y - $prev) -gt 12) {
        $groups.Add(@($start, $prev))
        $start = $y
    }
    $prev = $y
}
$groups.Add(@($start, $prev))

Write-Host ("Detected {0} ink region(s): {1}" -f $groups.Count, (($groups | ForEach-Object { "$($_[0])-$($_[1])" }) -join ', '))

# The full logo is a mark followed by a wordmark. Treat the last region
# (the wordmark) as separate, and crop everything above it. If the image has
# only one region, the whole image is the mark.
$splitY = if ($groups.Count -ge 2) { [int]$groups[$groups.Count - 1][0] } else { $height }

$minX = [int]::MaxValue
$maxX = -1
$minY = $height
$maxY = -1
for ($y = 0; $y -lt $splitY; $y++) {
    $row = $rows[$y]
    if ($row.Count -le 0) { continue }
    if ($y -lt $minY) { $minY = $y }
    $maxY = $y
    if ($row.MinX -lt $minX) { $minX = $row.MinX }
    if ($row.MaxX -gt $maxX) { $maxX = $row.MaxX }
}
if ($maxX -lt 0) { throw 'Could not locate the logo mark.' }

$markW = $maxX - $minX + 1
$markH = $maxY - $minY + 1
$side = [int][Math]::Ceiling(([Math]::Max($markW, $markH)) * 1.10)
Write-Host ("Mark bounds: x={0} y={1} w={2} h={3}; square canvas {4}px" -f $minX, $minY, $markW, $markH, $side)

$logoImage = [Drawing.Image]::FromFile($Source)
$square = New-DrawingBitmap $side $side
$g = [Drawing.Graphics]::FromImage($square)
$g.Clear([Drawing.Color]::White)
Set-HighQuality $g
$destRect = [Drawing.Rectangle]::new(
    [int](($side - $markW) / 2),
    [int](($side - $markH) / 2),
    $markW,
    $markH)
$srcRect = [Drawing.Rectangle]::new($minX, $minY, $markW, $markH)
$g.DrawImage($logoImage, $destRect, $srcRect, [Drawing.GraphicsUnit]::Pixel)
$g.Dispose()
$logoImage.Dispose()

$assetDir = Split-Path -Parent $MarkPath
if (-not (Test-Path -LiteralPath $assetDir)) { New-Item -ItemType Directory -Path $assetDir | Out-Null }

# Square 256x256 PNG used by the installer header.
$markOut = New-DrawingBitmap 256 256
$mg = [Drawing.Graphics]::FromImage($markOut)
$mg.Clear([Drawing.Color]::White)
Set-HighQuality $mg
$mg.DrawImage($square, 0, 0, 256, 256)
$mg.Dispose()
$markOut.Save($MarkPath, [Drawing.Imaging.ImageFormat]::Png)
$markOut.Dispose()
Write-Host "Wrote header mark: $MarkPath"

function Get-DibFrame([Drawing.Bitmap]$bmp) {
    # ICO frame in BITMAPINFOHEADER + bottom-up BGRA + 1bpp AND mask format.
    $w = $bmp.Width
    $h = $bmp.Height
    $rect = [Drawing.Rectangle]::new(0, 0, $w, $h)
    $data = $bmp.LockBits($rect, [Drawing.Imaging.ImageLockMode]::ReadOnly, [Drawing.Imaging.PixelFormat]::Format32bppArgb)
    $stride = $data.Stride
    $pixels = New-Object byte[] ($stride * $h)
    [Runtime.InteropServices.Marshal]::Copy($data.Scan0, $pixels, 0, $pixels.Length)
    $bmp.UnlockBits($data)

    $maskStride = [int]([Math]::Floor(($w + 31) / 32) * 4)
    $ms = New-Object System.IO.MemoryStream
    $bw = New-Object System.IO.BinaryWriter($ms)
    try {
        $bw.Write([uint32]40)              # biSize
        $bw.Write([int32]$w)               # biWidth
        $bw.Write([int32]($h * 2))         # biHeight (XOR + AND)
        $bw.Write([uint16]1)               # biPlanes
        $bw.Write([uint16]32)              # biBitCount
        $bw.Write([uint32]0)               # BI_RGB
        $bw.Write([uint32]($w * $h * 4))   # biSizeImage
        $bw.Write([int32]0); $bw.Write([int32]0)
        $bw.Write([uint32]0); $bw.Write([uint32]0)
        for ($y = $h - 1; $y -ge 0; $y--) {
            $bw.Write($pixels, ($y * $stride), ($w * 4))
        }
        $bw.Write((New-Object byte[] ($maskStride * $h)))
        $bw.Flush()
        return ,$ms.ToArray()
    }
    finally {
        $bw.Dispose()
        $ms.Dispose()
    }
}

# Build a multi-resolution .ico. Use DIB frames up to 128 px (Windows and
# System.Drawing handle these reliably) and a PNG frame for 256 px.
$sizes = @(16, 20, 24, 32, 40, 48, 64, 128, 256)
$frames = New-Object System.Collections.Generic.List[object]
foreach ($size in $sizes) {
    $bmp = New-DrawingBitmap $size $size
    $bg = [Drawing.Graphics]::FromImage($bmp)
    $bg.Clear([Drawing.Color]::White)
    Set-HighQuality $bg
    $bg.DrawImage($square, 0, 0, $size, $size)
    $bg.Dispose()

    if ($size -ge 256) {
        $ms = New-Object System.IO.MemoryStream
        $bmp.Save($ms, [Drawing.Imaging.ImageFormat]::Png)
        $bytes = $ms.ToArray()
        $ms.Dispose()
    }
    else {
        $bytes = Get-DibFrame $bmp
    }
    $bmp.Dispose()
    $frames.Add([pscustomobject]@{ Size = $size; Bytes = $bytes })
}
$square.Dispose()

$stream = [System.IO.File]::Create($IcoPath)
$writer = New-Object System.IO.BinaryWriter($stream)
try {
    $writer.Write([uint16]0)                 # reserved
    $writer.Write([uint16]1)                 # type: icon
    $writer.Write([uint16]$frames.Count)

    $offset = 6 + (16 * $frames.Count)
    foreach ($frame in $frames) {
        $dim = if ($frame.Size -ge 256) { 0 } else { $frame.Size }
        $writer.Write([byte]$dim)            # width
        $writer.Write([byte]$dim)            # height
        $writer.Write([byte]0)               # colour count
        $writer.Write([byte]0)               # reserved
        $writer.Write([uint16]1)             # planes
        $writer.Write([uint16]32)            # bits per pixel
        $writer.Write([uint32]$frame.Bytes.Length)
        $writer.Write([uint32]$offset)
        $offset += $frame.Bytes.Length
    }
    foreach ($frame in $frames) {
        $writer.Write([byte[]]$frame.Bytes)
    }
}
finally {
    $writer.Dispose()
    $stream.Dispose()
}

Write-Host ("Wrote icon: {0} ({1:N0} bytes, {2} sizes)" -f $IcoPath, (Get-Item -LiteralPath $IcoPath).Length, $frames.Count)
