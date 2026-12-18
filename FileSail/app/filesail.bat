@echo off
setlocal DisableDelayedExpansion
:: filesail.bat - Interactive Terminal File Manager
:: Launch this script's embedded PowerShell TUI engine.
set "FS_HOME=%~dp0"
set "FS_SRC=%~f0"
set "FS_PS1=%TEMP%\filesail_%RANDOM%%RANDOM%.ps1"
powershell -NoProfile -ExecutionPolicy Bypass -Command "$c=[IO.File]::ReadAllText($env:FS_SRC,[Text.Encoding]::UTF8);$m=[string][char]13+[char]10+'#POWERSHELL';$i=$c.LastIndexOf($m);if($i -lt 0){$i=$c.LastIndexOf([char]10+'#POWERSHELL')};if($i -lt 0){Write-Error 'Embedded script not found.';exit 1};$i++;[IO.File]::WriteAllText($env:FS_PS1,$c.Substring($i),[Text.Encoding]::UTF8)"
if errorlevel 1 (endlocal & exit /b 1)
powershell -NoProfile -ExecutionPolicy Bypass -STA -File "%FS_PS1%"
set "FS_EC=%ERRORLEVEL%"
del "%FS_PS1%" >nul 2>&1
endlocal & exit /b %FS_EC%

#POWERSHELL
# FileSail TUI (PowerShell + inline C#)
# Requires Windows PowerShell 5.1+ or PowerShell 7+ on Windows with console APIs.

$ErrorActionPreference = 'Stop'
[Console]::OutputEncoding = [System.Text.Encoding]::UTF8
# Current version. VERSION next to the app (or one folder up in the repository layout) takes
# precedence; the embedded fallback below keeps a standalone batch file working.
$script:appVersion = '1.1.5'
$script:versionFromFile = $false
$versionDirs = @()
if ($env:FS_HOME) {
    $versionDirs += $env:FS_HOME
    $parentDir = Split-Path -Parent ($env:FS_HOME.TrimEnd('\','/'))
    if ($parentDir) { $versionDirs += $parentDir }
}
foreach ($versionDir in $versionDirs) {
    if ($script:versionFromFile) { break }
    try {
        $versionCandidatePath = Join-Path $versionDir 'VERSION'
        if (Test-Path -LiteralPath $versionCandidatePath -PathType Leaf) {
            $versionCandidate = ([IO.File]::ReadAllText($versionCandidatePath)).Trim()
            if ($versionCandidate -match '^[0-9]+\.[0-9]+\.[0-9]+(-[0-9A-Za-z.-]+)?(\+[0-9A-Za-z.-]+)?$') {
                $script:appVersion = $versionCandidate
                $script:versionFromFile = $true
            }
        }
    } catch {}
}
try { $Host.UI.RawUI.WindowTitle = "FileSail v$($script:appVersion)" } catch {}

if (-not ('FS.ConsoleApi' -as [type])) {
Add-Type -TypeDefinition @"
using System;
using System.Runtime.InteropServices;
using System.Text;

namespace FS {
    [StructLayout(LayoutKind.Sequential)] public struct COORD { public short X; public short Y; }
    [StructLayout(LayoutKind.Sequential)] public struct SMALL_RECT { public short Left; public short Top; public short Right; public short Bottom; }

    [StructLayout(LayoutKind.Explicit, CharSet=CharSet.Unicode)]
    public struct CHAR_INFO {
        [FieldOffset(0)] public char UnicodeChar;
        [FieldOffset(2)] public short Attributes;
    }

    [StructLayout(LayoutKind.Sequential)]
    public struct CONSOLE_SCREEN_BUFFER_INFO {
        public COORD dwSize;
        public COORD dwCursorPosition;
        public short wAttributes;
        public SMALL_RECT srWindow;
        public COORD dwMaximumWindowSize;
    }

    [StructLayout(LayoutKind.Sequential)] public struct FOCUS_EVENT_RECORD { public uint bSetFocus; }
    [StructLayout(LayoutKind.Sequential)] public struct MENU_EVENT_RECORD { public uint dwCommandId; }

    [StructLayout(LayoutKind.Explicit)]
    public struct KEY_EVENT_RECORD {
        [FieldOffset(0)] public bool bKeyDown;
        [FieldOffset(4)] public ushort wRepeatCount;
        [FieldOffset(6)] public ushort wVirtualKeyCode;
        [FieldOffset(8)] public ushort wVirtualScanCode;
        [FieldOffset(10)] public char UnicodeChar;
        [FieldOffset(12)] public uint dwControlKeyState;
    }

    [StructLayout(LayoutKind.Explicit)]
    public struct MOUSE_EVENT_RECORD {
        [FieldOffset(0)] public COORD dwMousePosition;
        [FieldOffset(4)] public uint dwButtonState;
        [FieldOffset(8)] public uint dwControlKeyState;
        [FieldOffset(12)] public uint dwEventFlags;
    }

    [StructLayout(LayoutKind.Sequential)] public struct WINDOW_BUFFER_SIZE_RECORD { public COORD dwSize; }

    [StructLayout(LayoutKind.Explicit)]
    public struct INPUT_RECORD {
        [FieldOffset(0)] public ushort EventType;
        [FieldOffset(4)] public KEY_EVENT_RECORD KeyEvent;
        [FieldOffset(4)] public MOUSE_EVENT_RECORD MouseEvent;
        [FieldOffset(4)] public WINDOW_BUFFER_SIZE_RECORD WindowBufferSizeEvent;
        [FieldOffset(4)] public MENU_EVENT_RECORD MenuEvent;
        [FieldOffset(4)] public FOCUS_EVENT_RECORD FocusEvent;
    }

    public static class ConsoleApi {
        public const int STD_INPUT_HANDLE = -10;
        public const int STD_OUTPUT_HANDLE = -11;
        public const uint ENABLE_EXTENDED_FLAGS = 0x0080;
        public const uint ENABLE_WINDOW_INPUT = 0x0008;
        public const uint ENABLE_MOUSE_INPUT = 0x0010;
        public const uint ENABLE_QUICK_EDIT_MODE = 0x0040;
        public const ushort KEY_EVENT = 0x0001;
        public const ushort MOUSE_EVENT = 0x0002;
        public const ushort WINDOW_BUFFER_SIZE_EVENT = 0x0004;
        public const uint FRFS_LEFT_1ST_BUTTON_PRESSED = 0x0001;
        public const uint MOUSE_MOVED = 0x0001;
        public const uint MOUSE_WHEELED = 0x0004;
        public const uint WM_SETICON = 0x0080;
        public const uint IMAGE_ICON = 0x0001;
        public const uint LR_LOADFROMFILE = 0x0010;
        public const int ICON_SMALL = 0;
        public const int ICON_BIG = 1;

        [DllImport("kernel32.dll", SetLastError=true)] public static extern IntPtr GetStdHandle(int nStdHandle);
        [DllImport("kernel32.dll", SetLastError=true)] public static extern bool GetConsoleMode(IntPtr hConsoleHandle, out uint lpMode);
        [DllImport("kernel32.dll", SetLastError=true)] public static extern bool SetConsoleMode(IntPtr hConsoleHandle, uint dwMode);
        [DllImport("kernel32.dll", CharSet=CharSet.Unicode, SetLastError=true)] public static extern bool ReadConsoleInput(IntPtr hConsoleInput, [Out] INPUT_RECORD[] lpBuffer, uint nLength, out uint lpNumberOfEventsRead);
        [DllImport("kernel32.dll", CharSet=CharSet.Unicode, SetLastError=true)] public static extern bool WriteConsoleOutputCharacter(IntPtr hConsoleOutput, StringBuilder lpCharacter, uint nLength, COORD dwWriteCoord, out uint lpNumberOfCharsWritten);
        [DllImport("kernel32.dll", SetLastError=true)] public static extern bool WriteConsoleOutputAttribute(IntPtr hConsoleOutput, short[] lpAttribute, uint nLength, COORD dwWriteCoord, out uint lpNumberOfAttrsWritten);
        [DllImport("kernel32.dll", SetLastError=true)] public static extern bool GetConsoleScreenBufferInfo(IntPtr hConsoleOutput, out CONSOLE_SCREEN_BUFFER_INFO lpConsoleScreenBufferInfo);
        [DllImport("kernel32.dll", SetLastError=true)] public static extern bool SetConsoleCursorPosition(IntPtr hConsoleOutput, COORD dwCursorPosition);
        [DllImport("kernel32.dll", SetLastError=true)] public static extern bool FillConsoleOutputCharacter(IntPtr hConsoleOutput, char cCharacter, uint nLength, COORD dwWriteCoord, out uint lpNumberOfCharsWritten);
        [DllImport("kernel32.dll", SetLastError=true)] public static extern bool FillConsoleOutputAttribute(IntPtr hConsoleOutput, short wAttribute, uint nLength, COORD dwWriteCoord, out uint lpNumberOfAttrsWritten);
        [DllImport("kernel32.dll", CharSet=CharSet.Unicode, SetLastError=true)] public static extern bool WriteConsoleOutput(IntPtr hConsoleOutput, [In] CHAR_INFO[] lpBuffer, COORD dwBufferSize, COORD dwBufferCoord, ref SMALL_RECT lpWriteRegion);
        [DllImport("kernel32.dll")] public static extern IntPtr GetConsoleWindow();
        [DllImport("user32.dll", CharSet=CharSet.Unicode, SetLastError=true)] public static extern IntPtr LoadImage(IntPtr hInst, string lpszName, uint uType, int cxDesired, int cyDesired, uint fuLoad);
        [DllImport("user32.dll", SetLastError=true)] public static extern IntPtr SendMessage(IntPtr hWnd, uint Msg, IntPtr wParam, IntPtr lParam);
        [DllImport("user32.dll", SetLastError=true)] public static extern bool DestroyIcon(IntPtr hIcon);

        public static short MakeAttr(int fg, int bg, bool bright) {
            int f = fg & 0x7;
            int b = bg & 0x7;
            int a = f | (b << 4);
            if (bright) a |= 0x08;
            return (short)a;
        }
    }

    public sealed class ScreenBuffer {
        private int width;
        private int height;
        private CHAR_INFO[] back;
        private CHAR_INFO[] front;
        private int lastLeft = int.MinValue;
        private int lastTop = int.MinValue;
        private bool frontValid;

        public void Resize(int w, int h) {
            if (w < 1) w = 1;
            if (h < 1) h = 1;
            if (back != null && w == width && h == height) return;
            width = w;
            height = h;
            int n = w * h;
            back = new CHAR_INFO[n];
            front = new CHAR_INFO[n];
            frontValid = false;
        }

        public void Invalidate() { frontValid = false; }

        public void Clear() {
            if (back == null) return;
            for (int i = 0; i < back.Length; i++) {
                back[i].UnicodeChar = ' ';
                back[i].Attributes = 0x07;
            }
        }

        public void Write(int x, int y, string text, int attr, int maxWidth) {
            if (back == null || y < 0 || y >= height || x >= width) return;
            if (x < 0) {
                if (text != null) text = text.Substring(Math.Min(-x, text.Length));
                x = 0;
            }
            if (maxWidth < 0) maxWidth = width - x;
            int avail = width - x;
            if (maxWidth > avail) maxWidth = avail;
            if (maxWidth <= 0) return;
            int len = text == null ? 0 : Math.Min(text.Length, maxWidth);
            int row = y * width + x;
            short a = (short)attr;
            for (int i = 0; i < maxWidth; i++) {
                back[row + i].UnicodeChar = i < len ? text[i] : ' ';
                back[row + i].Attributes = a;
            }
        }

        public bool Flush(IntPtr hOut, int left, int top) {
            if (back == null) return false;
            COORD bufSize = new COORD();
            bufSize.X = (short)width;
            bufSize.Y = (short)height;
            bool full = !frontValid || left != lastLeft || top != lastTop;
            if (full) {
                SMALL_RECT rect = new SMALL_RECT();
                rect.Left = (short)left;
                rect.Top = (short)top;
                rect.Right = (short)(left + width - 1);
                rect.Bottom = (short)(top + height - 1);
                COORD origin = new COORD();
                if (!ConsoleApi.WriteConsoleOutput(hOut, back, bufSize, origin, ref rect)) return false;
                Array.Copy(back, front, back.Length);
                frontValid = true;
                lastLeft = left;
                lastTop = top;
                return true;
            }
            bool updated = false;
            for (int y = 0; y < height; y++) {
                int row = y * width;
                int first = -1;
                int last = -1;
                for (int x = 0; x < width; x++) {
                    int idx = row + x;
                    if (back[idx].UnicodeChar != front[idx].UnicodeChar || back[idx].Attributes != front[idx].Attributes) {
                        if (first < 0) first = x;
                        last = x;
                    }
                }
                if (first >= 0) {
                    SMALL_RECT rect = new SMALL_RECT();
                    rect.Left = (short)(left + first);
                    rect.Top = (short)(top + y);
                    rect.Right = (short)(left + last);
                    rect.Bottom = (short)(top + y);
                    COORD origin = new COORD();
                    origin.X = (short)first;
                    origin.Y = (short)y;
                    if (ConsoleApi.WriteConsoleOutput(hOut, back, bufSize, origin, ref rect)) {
                        Array.Copy(back, row + first, front, row + first, last - first + 1);
                        updated = true;
                    }
                }
            }
            return updated;
        }
    }
}
"@
}

# Apply the FileSail logo to this console window (title bar / taskbar icon).
$script:appIcons = @()
try {
    if ($env:FS_HOME) {
        $iconPath = Join-Path $env:FS_HOME 'assets\logo.ico'
        if (Test-Path -LiteralPath $iconPath) {
            $hWnd = [FS.ConsoleApi]::GetConsoleWindow()
            if ($hWnd -ne [IntPtr]::Zero) {
                foreach ($spec in @(@([FS.ConsoleApi]::ICON_SMALL, 16), @([FS.ConsoleApi]::ICON_BIG, 32))) {
                    $hIcon = [FS.ConsoleApi]::LoadImage([IntPtr]::Zero, $iconPath, [FS.ConsoleApi]::IMAGE_ICON, $spec[1], $spec[1], [FS.ConsoleApi]::LR_LOADFROMFILE)
                    if ($hIcon -ne [IntPtr]::Zero) {
                        [void][FS.ConsoleApi]::SendMessage($hWnd, [FS.ConsoleApi]::WM_SETICON, [IntPtr]$spec[0], $hIcon)
                        $script:appIcons += $hIcon
                    }
                }
            }
        }
    }
}
catch {}

$script:hIn  = [FS.ConsoleApi]::GetStdHandle([FS.ConsoleApi]::STD_INPUT_HANDLE)
$script:hOut = [FS.ConsoleApi]::GetStdHandle([FS.ConsoleApi]::STD_OUTPUT_HANDLE)
$script:origInMode = 0
$script:origOutMode = 0
if (-not [FS.ConsoleApi]::GetConsoleMode($script:hIn, [ref]$script:origInMode)) {
    [Console]::Error.WriteLine('FileSail must be run in an interactive Windows console.')
    exit 1
}
try { [void][FS.ConsoleApi]::GetConsoleMode($script:hOut, [ref]$script:origOutMode) } catch {}
$newMode = ([FS.ConsoleApi]::ENABLE_EXTENDED_FLAGS -bor [FS.ConsoleApi]::ENABLE_WINDOW_INPUT -bor [FS.ConsoleApi]::ENABLE_MOUSE_INPUT)
# Clear quick-edit flag explicitly
$newMode = $newMode -band (-bnot [FS.ConsoleApi]::ENABLE_QUICK_EDIT_MODE)
[void][FS.ConsoleApi]::SetConsoleMode($script:hIn, $newMode)

function Get-BufferSize {
    $info = New-Object FS.CONSOLE_SCREEN_BUFFER_INFO
    [void][FS.ConsoleApi]::GetConsoleScreenBufferInfo($script:hOut, [ref]$info)
    $left = [int]$info.srWindow.Left
    $top = [int]$info.srWindow.Top
    return @{
        Width = [Math]::Max(1, ([int]$info.srWindow.Right - $left + 1))
        Height = [Math]::Max(1, ([int]$info.srWindow.Bottom - $top + 1))
        Left = $left
        Top = $top
    }
}

function Clear-ScreenBuffer {
    $sz = Get-BufferSize
    $coord = New-Object FS.COORD
    $coord.X = [int16]$sz.Left; $coord.Y = [int16]$sz.Top
    $cells = [System.UInt32]($sz.Width * $sz.Height)
    $w = 0
    [void][FS.ConsoleApi]::FillConsoleOutputCharacter($script:hOut, [char]' ', $cells, $coord, [ref]$w)
    [void][FS.ConsoleApi]::FillConsoleOutputAttribute($script:hOut, [int16]0x07, $cells, $coord, [ref]$w)
    [void][FS.ConsoleApi]::SetConsoleCursorPosition($script:hOut, $coord)
}

function Format-Size([long]$bytes) {
    if ($bytes -ge 1GB) { return '{0:N1} GB' -f ($bytes/1GB) }
    if ($bytes -ge 1MB) { return '{0:N1} MB' -f ($bytes/1MB) }
    if ($bytes -ge 1KB) { return '{0:N1} KB' -f ($bytes/1KB) }
    return "$bytes B"
}

function Get-ParentPath([string]$path) {
    $root = [IO.Path]::GetPathRoot($path)
    $parent = $null
    try { $di = [IO.Directory]::GetParent($path); if ($di) { $parent = $di.FullName } } catch {}
    if (-not $parent -or $parent -eq $path) {
        if ($root -and $path -ne $root) { return $root }
        return $null
    }
    return $parent
}

function Get-DirectoryItems([string]$path) {
    $items = New-Object System.Collections.ArrayList
    $parent = Get-ParentPath $path
    if ($parent) {
        [void]$items.Add([pscustomobject]@{ Name='..'; FullName=$parent; IsDir=$true; IsUp=$true; Size=''; Modified=$null })
    }
    try {
        $dirs = New-Object System.Collections.ArrayList
        $files = New-Object System.Collections.ArrayList
        foreach ($entry in (Get-ChildItem -LiteralPath $path -Force -ErrorAction Stop)) {
            if ($entry.PSIsContainer) {
                [void]$dirs.Add([pscustomobject]@{ Name=$entry.Name; FullName=$entry.FullName; IsDir=$true; IsUp=$false; Size='<DIR>'; Modified=$entry.LastWriteTime })
            } else {
                [void]$files.Add([pscustomobject]@{ Name=$entry.Name; FullName=$entry.FullName; IsDir=$false; IsUp=$false; Size=(Format-Size $entry.Length); Modified=$entry.LastWriteTime; Length=$entry.Length })
            }
        }
        foreach ($d in ($dirs | Sort-Object Name)) { [void]$items.Add($d) }
        foreach ($f in ($files | Sort-Object Name)) { [void]$items.Add($f) }
    } catch {
        $script:statusMsg = "Error reading directory: $($_.Exception.Message)"
    }
    return ,$items.ToArray()
}

$script:currentPath = (Get-Location).ProviderPath
$script:items = @()
$script:selected = 0
$script:scroll = 0
$script:statusMsg = 'Ready. Arrows/Mouse navigate, Enter=open folder / file menu, M=actions, Backspace=up, N=new, C=command, Esc=exit.'
$script:mode = 'browse' # browse | menu | input | confirm | info | dest
$script:menuIndex = 0
$script:menuButtons = @()
$script:menuItem = $null
$script:inputPrompt = ''
$script:inputText = ''
$script:inputCursor = 0
$script:inputAction = $null
$script:inputCancelMode = 'browse'
$script:inputCancelStatus = 'Input cancelled.'
$script:confirmPrompt = ''
$script:confirmButtons = @('Yes','No')
$script:confirmIndex = 1
$script:confirmAction = $null
$script:infoLines = @()
$script:actionItem = $null
$script:destAction = 'copy' # copy | move
$script:destItem = $null
$script:destPath = ''
$script:destPreviousPath = $null
$script:destDrives = $false
$script:destItems = @()
$script:destSelected = 0
$script:destScroll = 0
$script:destHoverIndex = -1
$script:destLastInput = ''

function Refresh-Items {
    $script:items = Get-DirectoryItems $script:currentPath
    if ($script:selected -ge $script:items.Count) { $script:selected = [Math]::Max(0, $script:items.Count - 1) }
    if ($script:selected -lt 0) { $script:selected = 0 }
    $script:hoverIndex = -1
    $script:hoverMenuIndex = -1
}

function Clamp-Scroll([int]$listHeight) {
    if ($script:selected -lt $script:scroll) { $script:scroll = $script:selected }
    if ($script:selected -ge ($script:scroll + $listHeight)) { $script:scroll = $script:selected - $listHeight + 1 }
    if ($script:scroll -lt 0) { $script:scroll = 0 }
    $maxScroll = [Math]::Max(0, $script:items.Count - $listHeight)
    if ($script:scroll -gt $maxScroll) { $script:scroll = $maxScroll }
}

function Open-SelectedItem {
    if ($script:items.Count -eq 0) { return }
    $it = $script:items[$script:selected]
    if ($it.IsDir) {
        try {
            $script:currentPath = (Resolve-Path -LiteralPath $it.FullName).ProviderPath
            $script:selected = 0; $script:scroll = 0
            $script:statusMsg = 'Opened folder.'
            Refresh-Items
        } catch { $script:statusMsg = "Cannot open folder: $($_.Exception.Message)" }
    } else {
        try { Start-Process -FilePath $it.FullName; $script:statusMsg = "Launched: $($it.Name)" }
        catch { $script:statusMsg = "Cannot open file: $($_.Exception.Message)" }
    }
}

function Show-ActionMenu($item) {
    $script:mode = 'menu'
    $script:menuItem = $item
    $script:menuIndex = 0
    $script:hoverIndex = -1
    $script:hoverMenuIndex = -1
    if ($item.IsUp) { $script:menuButtons = @('Open') }
    elseif ($item.IsDir) { $script:menuButtons = @('Open','Copy to...','Move to...','Rename','Delete','Properties / Info','Create New File / Folder','Cancel') }
    else { $script:menuButtons = @('Open / Run','Copy to...','Move to...','Rename','Delete','Properties / Info','Create New File / Folder','Cancel') }
}

function Begin-Input([string]$prompt, [string]$default, [scriptblock]$action, [string]$cancelMode = 'browse', [string]$cancelStatus = 'Input cancelled.') {
    $script:mode = 'input'
    $script:inputPrompt = $prompt
    $script:inputText = $default
    $script:inputCursor = $default.Length
    $script:inputAction = $action
    $script:inputCancelMode = $cancelMode
    $script:inputCancelStatus = $cancelStatus
    $script:hoverIndex = -1
    $script:hoverMenuIndex = -1
}

function Begin-Confirm([string]$prompt, [scriptblock]$action) {
    $script:mode = 'confirm'
    $script:confirmPrompt = $prompt
    $script:confirmIndex = 1
    $script:confirmAction = $action
    $script:hoverIndex = -1
    $script:hoverMenuIndex = -1
}

function Clear-OverwriteAttributes([string]$path) {
    $attr = [IO.File]::GetAttributes($path)
    $mask = [int][IO.FileAttributes]::ReadOnly -bor [int][IO.FileAttributes]::Hidden -bor [int][IO.FileAttributes]::System
    if (([int]$attr -band $mask) -ne 0) {
        $newAttr = [IO.FileAttributes](([int]$attr) -band (-bnot $mask))
        [IO.File]::SetAttributes($path, $newAttr)
    }
}

function Copy-FileForce([string]$sourceFile, [string]$targetFile) {
    if ([IO.Directory]::Exists($targetFile)) { throw "Cannot replace existing folder '$targetFile' with a file." }
    $srcAttrs = [IO.File]::GetAttributes($sourceFile)
    if (($srcAttrs -band [IO.FileAttributes]::ReparsePoint) -ne 0) { throw "Cannot copy symbolic link or reparse point: $sourceFile" }
    if ([IO.File]::Exists($targetFile)) { Clear-OverwriteAttributes $targetFile }
    [IO.File]::Copy($sourceFile, $targetFile, $true)
    try { [IO.File]::SetAttributes($targetFile, $srcAttrs) } catch {}
    try { [IO.File]::SetLastWriteTimeUtc($targetFile, [IO.File]::GetLastWriteTimeUtc($sourceFile)) } catch {}
}

function Copy-DirectoryForce([string]$sourceDir, [string]$targetDir) {
    if ([IO.File]::Exists($targetDir)) { throw "Cannot replace existing file '$targetDir' with a folder." }
    $rootAttrs = [IO.File]::GetAttributes($sourceDir)
    if (($rootAttrs -band [IO.FileAttributes]::ReparsePoint) -ne 0) { throw "Cannot copy symbolic link or junction: $sourceDir" }
    $created = -not [IO.Directory]::Exists($targetDir)
    if ($created) {
        [void][IO.Directory]::CreateDirectory($targetDir)
    }
    $srcInfo = New-Object System.IO.DirectoryInfo -ArgumentList $sourceDir
    foreach ($entry in $srcInfo.GetFileSystemInfos()) {
        $entryAttrs = [IO.File]::GetAttributes($entry.FullName)
        if (($entryAttrs -band [IO.FileAttributes]::ReparsePoint) -ne 0) {
            throw "Cannot copy symbolic link or junction: $($entry.FullName)"
        }
        $dest = Join-Path $targetDir $entry.Name
        if ($entry -is [System.IO.DirectoryInfo]) {
            Copy-DirectoryForce $entry.FullName $dest
        } else {
            Copy-FileForce $entry.FullName $dest
        }
    }
    if ($created) {
        try {
            $srcDirAttrs = [IO.File]::GetAttributes($sourceDir)
            $destDirAttrs = [IO.FileAttributes]([int]$srcDirAttrs -band (-bnot [int][IO.FileAttributes]::ReparsePoint))
            [IO.File]::SetAttributes($targetDir, $destDirAttrs)
        } catch {}
    }
}

function Move-FileForce([string]$sourceFile, [string]$targetFile) {
    if ([IO.Directory]::Exists($targetFile)) { throw "Cannot replace existing folder '$targetFile' with a file." }
    $srcAttrs = [IO.File]::GetAttributes($sourceFile)
    if (($srcAttrs -band [IO.FileAttributes]::ReparsePoint) -ne 0) { throw "Cannot move symbolic link or reparse point: $sourceFile" }
    if ([IO.File]::Exists($targetFile)) { Clear-OverwriteAttributes $targetFile }
    $sameVolume = ([IO.Path]::GetPathRoot($sourceFile) -ieq [IO.Path]::GetPathRoot($targetFile))
    if ($sameVolume) {
        Move-Item -LiteralPath $sourceFile -Destination $targetFile -Force -ErrorAction Stop
    } else {
        Copy-FileForce $sourceFile $targetFile
        try { Remove-Item -LiteralPath $sourceFile -Force -ErrorAction Stop }
        catch { throw "Copied to '$targetFile' but could not remove the source file '$sourceFile': $($_.Exception.Message)" }
    }
}

function Move-DirectoryForce([string]$sourceDir, [string]$targetDir) {
    if ([IO.File]::Exists($targetDir)) { throw "Cannot replace existing file '$targetDir' with a folder." }
    $rootAttrs = [IO.File]::GetAttributes($sourceDir)
    if (($rootAttrs -band [IO.FileAttributes]::ReparsePoint) -ne 0) { throw "Cannot move symbolic link or junction: $sourceDir" }
    $sameVolume = ([IO.Path]::GetPathRoot($sourceDir) -ieq [IO.Path]::GetPathRoot($targetDir))
    if ($sameVolume -and -not [IO.Directory]::Exists($targetDir)) {
        Move-Item -LiteralPath $sourceDir -Destination $targetDir -Force -ErrorAction Stop
        return
    }
    Copy-DirectoryForce $sourceDir $targetDir
    try { Remove-Item -LiteralPath $sourceDir -Recurse -Force -ErrorAction Stop }
    catch { throw "Copied to '$targetDir' but could not remove the source folder '$sourceDir': $($_.Exception.Message)" }
}

function Resolve-CopyMovePaths([string]$srcPath, [string]$destInput, [bool]$destIsFolder) {
    if ([string]::IsNullOrWhiteSpace($destInput)) { throw 'Destination path is empty.' }
    $text = $destInput.Trim()
    if ($text.Length -ge 2 -and (($text[0] -eq [char]34 -and $text[$text.Length-1] -eq [char]34) -or ($text[0] -eq [char]39 -and $text[$text.Length-1] -eq [char]39))) {
        $text = $text.Substring(1, $text.Length - 2).Trim()
    }
    if (-not $text) { throw 'Destination path is empty.' }
    $text = [Environment]::ExpandEnvironmentVariables($text)
    if ($text -eq '~') { $text = $env:USERPROFILE }
    elseif ($text -match '^~[\\/](.+)$' -and $env:USERPROFILE) { $text = Join-Path $env:USERPROFILE $matches[1] }
    $endsWithSeparator = $text.EndsWith('\') -or $text.EndsWith('/')
    if (-not [IO.Path]::IsPathRooted($text)) {
        if ($destIsFolder) { $text = Join-Path $script:destPath $text }
        else { $text = Join-Path $script:currentPath $text }
    }
    $full = [IO.Path]::GetFullPath($text)
    $srcFull = [IO.Path]::GetFullPath($srcPath)
    $isExistingDir = [IO.Directory]::Exists($full)
    if ($destIsFolder -and -not $isExistingDir) {
        throw "Destination folder does not exist: $full"
    }
    if ($isExistingDir) {
        $leaf = [IO.Path]::GetFileName($srcFull.TrimEnd('\','/'))
        $full = [IO.Path]::GetFullPath((Join-Path $full $leaf))
    } elseif ($endsWithSeparator) {
        throw "Destination folder does not exist: $full"
    }
    $srcNorm = $srcFull.TrimEnd('\','/')
    $dstNorm = $full.TrimEnd('\','/')
    if ($dstNorm -ieq $srcNorm) {
        throw 'Source and destination are the same. Choose another folder, or press T to enter a new name.'
    }
    if ([IO.Directory]::Exists($srcFull)) {
        $prefix = $srcNorm + '\'
        if ($full.Length -gt $srcNorm.Length -and $full.StartsWith($prefix, [StringComparison]::OrdinalIgnoreCase)) {
            throw 'Cannot copy or move a folder into itself.'
        }
    }
    $parent = [IO.Path]::GetDirectoryName($full)
    if (-not $parent -or -not [IO.Directory]::Exists($parent)) {
        throw "Destination folder does not exist: $parent"
    }
    return $full
}

function Invoke-CopyMoveOperation([string]$src, [string]$target, [bool]$move) {
    $srcIsDir = [IO.Directory]::Exists($src)
    $srcIsFile = [IO.File]::Exists($src)
    if (-not $srcIsDir -and -not $srcIsFile) { throw "Source item no longer exists: $src" }
    if ($srcIsFile -and [IO.Directory]::Exists($target)) { throw "Cannot replace existing folder '$target' with a file." }
    if ($srcIsDir -and [IO.File]::Exists($target)) { throw "Cannot replace existing file '$target' with a folder." }
    if ($move) {
        if ($srcIsDir) { Move-DirectoryForce $src $target } else { Move-FileForce $src $target }
    } else {
        if ($srcIsDir) { Copy-DirectoryForce $src $target } else { Copy-FileForce $src $target }
    }
}

function Get-DestinationItems {
    $items = New-Object System.Collections.ArrayList
    if ($script:destDrives) {
        if ($script:destPreviousPath) {
            [void]$items.Add([pscustomobject]@{ Name='..'; FullName=$script:destPreviousPath; IsDir=$true; IsUp=$true; Kind='parent'; Size=''; Modified=$null })
        }
        try {
            foreach ($drv in ([IO.DriveInfo]::GetDrives() | Sort-Object Name)) {
                if (-not $drv.IsReady) { continue }
                $label = ''
                try { if ($drv.VolumeLabel) { $label = '  (' + $drv.VolumeLabel + ')' } } catch {}
                [void]$items.Add([pscustomobject]@{ Name=($drv.Name + $label); FullName=$drv.RootDirectory.FullName; IsDir=$true; IsUp=$false; Kind='drive'; Size=''; Modified=$null })
            }
        } catch { $script:statusMsg = "Cannot list drives: $($_.Exception.Message)" }
        return ,$items.ToArray()
    }
    [void]$items.Add([pscustomobject]@{ Name='[ Use this folder ]'; FullName=$script:destPath; IsDir=$true; IsUp=$false; Kind='use'; Size=''; Modified=$null })
    [void]$items.Add([pscustomobject]@{ Name='[ Type a path... ]'; FullName=''; IsDir=$false; IsUp=$false; Kind='type'; Size=''; Modified=$null })
    $parent = Get-ParentPath $script:destPath
    if ($parent) {
        [void]$items.Add([pscustomobject]@{ Name='..'; FullName=$parent; IsDir=$true; IsUp=$true; Kind='parent'; Size=''; Modified=$null })
    }
    [void]$items.Add([pscustomobject]@{ Name='[ Drives ]'; FullName=''; IsDir=$true; IsUp=$false; Kind='drives'; Size=''; Modified=$null })
    try {
        $dirs = New-Object System.Collections.ArrayList
        foreach ($entry in (Get-ChildItem -LiteralPath $script:destPath -Force -ErrorAction Stop)) {
            if ($entry.PSIsContainer) {
                [void]$dirs.Add([pscustomobject]@{ Name=$entry.Name; FullName=$entry.FullName; IsDir=$true; IsUp=$false; Kind='dir'; Size='<DIR>'; Modified=$entry.LastWriteTime })
            }
        }
        foreach ($d in ($dirs | Sort-Object Name)) { [void]$items.Add($d) }
    } catch {
        $script:statusMsg = "Cannot read destination folder: $($_.Exception.Message)"
    }
    return ,$items.ToArray()
}

function Refresh-DestItems {
    $script:destItems = Get-DestinationItems
    if ($script:destSelected -ge $script:destItems.Count) { $script:destSelected = [Math]::Max(0, $script:destItems.Count - 1) }
    if ($script:destSelected -lt 0) { $script:destSelected = 0 }
    $script:destScroll = 0
    $script:destHoverIndex = -1
}

function Clamp-DestScroll([int]$listHeight) {
    if ($script:destSelected -lt $script:destScroll) { $script:destScroll = $script:destSelected }
    if ($script:destSelected -ge ($script:destScroll + $listHeight)) { $script:destScroll = $script:destSelected - $listHeight + 1 }
    if ($script:destScroll -lt 0) { $script:destScroll = 0 }
    $maxScroll = [Math]::Max(0, $script:destItems.Count - $listHeight)
    if ($script:destScroll -gt $maxScroll) { $script:destScroll = $maxScroll }
}

function Set-DestinationFolder([string]$path) {
    try {
        $resolved = (Resolve-Path -LiteralPath $path -ErrorAction Stop).ProviderPath
        if (-not [IO.Directory]::Exists($resolved)) { throw 'Not a folder.' }
        $script:destPath = $resolved
        $script:destDrives = $false
        $script:destPreviousPath = $null
        $script:destSelected = 0
        $script:destScroll = 0
        $script:statusMsg = 'Choose a destination folder, then select [ Use this folder ].'
        Refresh-DestItems
    } catch {
        $script:statusMsg = "Cannot open folder: $($_.Exception.Message)"
    }
}

function Start-DestinationPicker($item, [bool]$move) {
    $script:destAction = if ($move) { 'move' } else { 'copy' }
    $script:destItem = $item
    $script:destPath = $script:currentPath
    $script:destPreviousPath = $null
    $script:destDrives = $false
    $script:destSelected = 0
    $script:destScroll = 0
    $script:destHoverIndex = -1
    $script:destLastInput = ''
    $script:mode = 'dest'
    $script:hoverIndex = -1
    $script:hoverMenuIndex = -1
    $script:statusMsg = 'Choose a destination folder, then select [ Use this folder ].'
    Refresh-DestItems
}

function Use-DestinationFolder {
    if ($script:destDrives) { $script:statusMsg = 'Open a drive or go back before choosing a folder.'; return }
    $it = $script:destItem
    $move = ($script:destAction -eq 'move')
    $verb = if ($move) { 'Move' } else { 'Copy' }
    try {
        $src = [IO.Path]::GetFullPath($it.FullName)
        $target = Resolve-CopyMovePaths $src $script:destPath $true
        Invoke-CopyMoveOperation $src $target $move
        $script:mode = 'browse'
        if ($move) { $script:statusMsg = "Moved '$($it.Name)' to $target" } else { $script:statusMsg = "Copied '$($it.Name)' to $target" }
        Refresh-Items
    } catch {
        $script:mode = 'dest'
        $script:statusMsg = "$verb failed: $($_.Exception.Message)"
        Refresh-DestItems
    }
}

function Start-DestinationPathInput {
    $verbLower = if ($script:destAction -eq 'move') { 'move' } else { 'copy' }
    Begin-Input "Destination path for $verbLower" $script:destLastInput {
        param($destText)
        $text = [string]$destText
        $script:destLastInput = $text
        if ([string]::IsNullOrWhiteSpace($text)) {
            $script:mode = 'dest'
            $script:statusMsg = 'Destination entry cancelled.'
            return
        }
        $it = $script:destItem
        $move = ($script:destAction -eq 'move')
        $verb = if ($move) { 'Move' } else { 'Copy' }
        try {
            $src = [IO.Path]::GetFullPath($it.FullName)
            $target = Resolve-CopyMovePaths $src $text $false
            Invoke-CopyMoveOperation $src $target $move
            $script:mode = 'browse'
            if ($move) { $script:statusMsg = "Moved '$($it.Name)' to $target" } else { $script:statusMsg = "Copied '$($it.Name)' to $target" }
            Refresh-Items
        } catch {
            $script:mode = 'dest'
            $script:statusMsg = "$verb failed: $($_.Exception.Message)"
            Refresh-DestItems
        }
    } 'dest' 'Destination entry cancelled.'
}

function Open-DestinationItem {
    if ($script:destItems.Count -eq 0) { return }
    if ($script:destSelected -lt 0 -or $script:destSelected -ge $script:destItems.Count) { return }
    $it = $script:destItems[$script:destSelected]
    switch ($it.Kind) {
        'use' { Use-DestinationFolder; return }
        'type' { Start-DestinationPathInput; return }
        'drives' {
            $script:destPreviousPath = $script:destPath
            $script:destDrives = $true
            $script:destSelected = 0
            $script:destScroll = 0
            $script:statusMsg = 'Select a drive.'
            Refresh-DestItems
            return
        }
        'parent' { Set-DestinationFolder $it.FullName; return }
        'drive' { Set-DestinationFolder $it.FullName; return }
        'dir' { Set-DestinationFolder $it.FullName; return }
    }
}

function Go-Up-Destination {
    if ($script:destDrives) {
        $returnPath = $script:destPreviousPath
        $script:destPreviousPath = $null
        if ($returnPath) {
            Set-DestinationFolder $returnPath
        } else {
            $script:destDrives = $false
            Refresh-DestItems
        }
        return
    }
    $parent = Get-ParentPath $script:destPath
    if ($parent) {
        Set-DestinationFolder $parent
    } else {
        $script:statusMsg = 'Already at drive root. Choose [ Drives ] or [ Type a path... ].'
    }
}

function Show-Info($item) {
    $lines = @()
    $lines += "Name: $($item.Name)"
    $lines += "Path: $($item.FullName)"
    try {
        $fi = Get-Item -LiteralPath $item.FullName -Force -ErrorAction Stop
        $type = if ($fi.PSIsContainer) { 'Directory' } else { 'File' }
        $lines += "Type: $type"
        if (-not $fi.PSIsContainer) { $lines += "Size: $(Format-Size $fi.Length) ($($fi.Length) bytes)" }
        $lines += "Created: $($fi.CreationTime)"
        $lines += "Modified: $($fi.LastWriteTime)"
        $lines += "Attributes: $($fi.Attributes)"
        try { $acl = Get-Acl -LiteralPath $item.FullName; $lines += "Owner: $($acl.Owner)" } catch {}
    } catch { $lines += "Error: $($_.Exception.Message)" }
    $script:infoLines = $lines
    $script:mode = 'info'
    $script:hoverIndex = -1
    $script:hoverMenuIndex = -1
}

function Do-CreateNew {
    Begin-Input 'Create: f=name (file) or d=name (folder), Enter to confirm' '' {
        param($txt)
        $txt = [string]$txt
        $txt = $txt.Trim()
        if (-not $txt) { $script:statusMsg = 'Create cancelled.'; $script:mode='browse'; return }
        $kind = 'f'; $name = $txt
        if ($txt -match '^(?i)([fd])\s*[:=]\s*(.+)$') { $kind = $matches[1].ToLower(); $name = $matches[2].Trim() }
        elseif ($txt -match '^(?i)(file|folder|dir)\s+(.+)$') { $kind = if ($matches[1].ToLower() -eq 'file'){'f'}else{'d'}; $name=$matches[2].Trim() }
        if (-not $name) { $script:statusMsg = 'Create cancelled (no name).'; $script:mode='browse'; return }
        if ($name -eq '.' -or $name -eq '..' -or $name -match '[\\/:*?"<>|]') {
            $script:statusMsg = 'Create failed: invalid name.'
            $script:mode = 'browse'
            return
        }
        $target = Join-Path $script:currentPath $name
        try {
            if ($kind -eq 'd') {
                if ([System.IO.Directory]::Exists($target) -or [System.IO.File]::Exists($target)) { $script:statusMsg = "Already exists: $name" }
                else { [void][System.IO.Directory]::CreateDirectory($target); $script:statusMsg = "Folder created: $name" }
            } else {
                if ([System.IO.File]::Exists($target) -or [System.IO.Directory]::Exists($target)) { $script:statusMsg = "Already exists: $name" }
                else {
                    $fs = [System.IO.File]::Create($target)
                    $fs.Close()
                    $fs.Dispose()
                    $script:statusMsg = "File created: $name"
                }
            }
            Refresh-Items
        } catch { $script:statusMsg = "Create failed: $($_.Exception.Message)" }
        $script:mode = 'browse'
    }
}

function Do-CustomCommand {
    Begin-Input 'Command (runs in cmd here, empty opens shell): ' '' {
        param($cmdText)
        $script:mode = 'browse'
        try {
            if ($cmdText -and $cmdText.Trim().Length -gt 0) {
                Start-Process -FilePath 'cmd.exe' -ArgumentList @('/k', $cmdText) -WorkingDirectory $script:currentPath
                $script:statusMsg = 'Launched command in new cmd window.'
            } else {
                Start-Process -FilePath 'cmd.exe' -WorkingDirectory $script:currentPath
                $script:statusMsg = 'Opened cmd in current directory.'
            }
        } catch {
            $script:statusMsg = "Command launch failed: $($_.Exception.Message)"
        }
    }
}

function Invoke-MenuAction([string]$action) {
    $item = $script:menuItem
    switch -Regex ($action) {
        '^(Open|Open / Run)$' { $script:mode='browse'; $script:selected = [Array]::IndexOf($script:items, $item); if ($script:selected -lt 0){$script:selected=0}; Open-SelectedItem; return }
        '^Copy to\.\.\.$' {
            Start-DestinationPicker $item $false
            return
        }
        '^Move to\.\.\.$' {
            Start-DestinationPicker $item $true
            return
        }
        '^Rename$' {
            $script:actionItem = $item
            Begin-Input "New name for '$($item.Name)': " $item.Name {
                param($newName)
                $it = $script:actionItem
                $script:mode='browse'
                $newName = ([string]$newName).Trim()
                if (-not $newName -or $newName -eq $it.Name) { $script:statusMsg='Rename cancelled.'; return }
                if ($newName -eq '.' -or $newName -eq '..' -or $newName -match '[\\/:*?"<>|]') { $script:statusMsg='Rename failed: invalid name.'; return }
                try { Rename-Item -LiteralPath $it.FullName -NewName $newName -ErrorAction Stop; $script:statusMsg="Renamed to $newName"; Refresh-Items }
                catch { $script:statusMsg = "Rename failed: $($_.Exception.Message)" }
            }; return
        }
        '^Delete$' {
            $script:actionItem = $item
            Begin-Confirm "Delete '$($script:actionItem.Name)'?" {
                param($yes)
                $it = $script:actionItem
                $script:mode='browse'
                if (-not $yes) { $script:statusMsg='Delete cancelled.'; return }
                try { Remove-Item -LiteralPath $it.FullName -Recurse -Force -ErrorAction Stop; $script:statusMsg="Deleted: $($it.Name)"; Refresh-Items }
                catch { $script:statusMsg = "Delete failed: $($_.Exception.Message)" }
            }; return
        }
        '^Properties / Info$' { Show-Info $item; return }
        '^Create New File / Folder$' { $script:mode='browse'; Do-CreateNew; return }
        '^Cancel$' { $script:mode='browse'; $script:statusMsg='Menu closed.'; return }
    }
}

function Draw-UI {
    $sz = Get-BufferSize
    $w = $sz.Width; $h = $sz.Height
    $screen = $script:screen
    $screen.Clear()
    $attrHeader = 0x1F  # white on blue
    $attrBar    = 0x70  # black on gray
    $attrNormal = 0x07
    $attrDir    = 0x0B  # bright cyan
    $attrSel    = 0xE0  # black on yellow
    $attrHover  = 0x2F  # white on green
    $attrStatus = 0x30  # black on cyan-ish
    $attrMenu   = 0x17  # white on blue
    $attrMenuSel= 0xE0

    # Header
    $isDest = ($script:mode -eq 'dest') -or (($script:mode -eq 'input') -and ($script:inputCancelMode -eq 'dest'))
    if ($isDest) {
        $verb = if ($script:destAction -eq 'move') { 'Move' } else { 'Copy' }
        $where = if ($script:destDrives) { 'Drives' } else { $script:destPath }
        $targetName = if ($script:destItem) { [string]$script:destItem.Name } else { '' }
        $hdr = " FileSail v$($script:appVersion)  |  ${verb}: '$targetName'  ->  $where"
        $hint = " Arrows/Mouse: select  Enter: open / choose  U: use this folder  Backspace: up  T: type path  Esc: cancel "
        if ($script:mode -eq 'input') { $hint = " Type a destination path  Enter: confirm  Esc: cancel  Ctrl+V: paste " }
    } else {
        $hdr = " FileSail v$($script:appVersion)  |  $($script:currentPath)"
        $hint = " Arrows/Mouse: navigate  Enter: open folder / file menu  M: actions  Backspace: up  N: new  C: cmd  Esc: exit "
    }
    $screen.Write(0, 0, $hdr, $attrHeader, $w)
    if ($h -gt 1) { $screen.Write(0, 1, $hint, $attrBar, $w) }

    # File list area
    $listTop = 2
    $footerH = 2
    $menuPaneW = 0
    if ($script:mode -in @('menu','confirm','input','info')) { $menuPaneW = [Math]::Min(44, [Math]::Max(28, [int]($w * 0.38))) }
    $listW = [Math]::Max(1, $w - $menuPaneW)
    $listH = [Math]::Max(1, $h - $listTop - $footerH)
    if ($isDest) {
        Clamp-DestScroll $listH
        $listItems = $script:destItems
        $listSelected = $script:destSelected
        $listScroll = $script:destScroll
        $listHover = $script:destHoverIndex
    } else {
        Clamp-Scroll $listH
        $listItems = $script:items
        $listSelected = $script:selected
        $listScroll = $script:scroll
        $listHover = $script:hoverIndex
    }

    # Column header
    $col = ' {0,-4} {1,-40} {2,12}' -f 'TYPE','NAME','SIZE'
    $screen.Write(0, $listTop, $col, $attrBar, $listW)

    $rowStart = $listTop + 1
    $visible = $listH - 1
    for ($i=0; $i -lt $visible; $i++) {
        $idx = $listScroll + $i
        $y = $rowStart + $i
        if ($idx -lt $listItems.Count) {
            $it = $listItems[$idx]
            if ($isDest) {
                switch ($it.Kind) {
                    'use' { $type = '[USE]' }
                    'type' { $type = '[TXT]' }
                    'parent' { $type = '[UP ]' }
                    'drives' { $type = '[DRV]' }
                    'drive' { $type = '[DRV]' }
                    default { $type = if ($it.IsDir) { '[DIR]' } else { '     ' } }
                }
            } else {
                $type = if ($it.IsDir) { '[DIR]' } else { '     ' }
            }
            $name = [string]$it.Name
            $maxName = [Math]::Max(10, $listW - 22)
            if ($name.Length -gt $maxName) { $name = $name.Substring(0, [Math]::Max(1,$maxName-1)) + '~' }
            $sizeStr = [string]$it.Size
            $line = ' ' + $type.PadRight(5) + $name.PadRight($maxName) + ' ' + $sizeStr.PadLeft(12)
            $a = $attrNormal
            if ($it.IsDir -or ($isDest -and $it.Kind -in @('use','type','drives'))) { $a = $attrDir }
            if ($idx -eq $listHover -and $idx -ne $listSelected) { $a = $attrHover }
            if ($idx -eq $listSelected) { $a = $attrSel }
            $screen.Write(0, $y, $line, $a, $listW)
        } else {
            $screen.Write(0, $y, '', $attrNormal, $listW)
        }
    }

    # Right/bottom pane for menu/info/input/confirm
    $script:uiHitRegions = @()
    if ($menuPaneW -gt 0) {
        $px = $listW
        $innerW = [Math]::Max(1, $menuPaneW - 2)
        $panelBlank = '|' + (' ' * [Math]::Max(0, $menuPaneW - 1))
        for ($yy = $listTop; $yy -lt ($h-$footerH); $yy++) {
            $screen.Write($px, $yy, $panelBlank, $attrMenu, $menuPaneW)
        }
        $title = ' Actions '
        if ($script:mode -eq 'info') { $title = ' Properties / Info ' }
        elseif ($script:mode -eq 'confirm') { $title = ' Confirm ' }
        elseif ($script:mode -eq 'input') { $title = ' Input ' }
        $title = $title.Substring(0, [Math]::Min($title.Length, [Math]::Max(0, $menuPaneW - 1)))
        $screen.Write($px, $listTop, ("|" + $title.PadRight([Math]::Max(0, $menuPaneW - 1))), $attrMenuSel, $menuPaneW)
        $py = $listTop + 2
        $wrapW = [Math]::Max(4, $menuPaneW - 4)
        if ($script:mode -eq 'menu') {
            $targetName = if ($script:menuItem) { [string]$script:menuItem.Name } else { '' }
            if ($targetName.Length -gt ($menuPaneW-4)) { $targetName = $targetName.Substring(0,[Math]::Max(1,$menuPaneW-7))+'...' }
            $screen.Write(($px+2), $py, $targetName, $attrMenu, $innerW); $py += 2
            for ($bi=0; $bi -lt $script:menuButtons.Count; $bi++) {
                $label = "[ $($script:menuButtons[$bi]) ]"
                $a = if ($bi -eq $script:menuIndex -or $bi -eq $script:hoverMenuIndex) { $attrMenuSel } else { $attrMenu }
                $screen.Write(($px+2), $py, $label, $a, $innerW)
                $script:uiHitRegions += [pscustomobject]@{ Kind='menu'; Index=$bi; X1=($px+2); X2=($px+2+$label.Length); Y=$py }
                $py += 2
            }
        } elseif ($script:mode -eq 'confirm') {
            $msg = $script:confirmPrompt
            $bottomPane = $h - $footerH - 1
            while ($msg.Length -gt 0 -and $py -lt $bottomPane) {
                $chunk = if ($msg.Length -gt $wrapW) { $msg.Substring(0,$wrapW) } else { $msg }
                $screen.Write(($px+2), $py, $chunk, $attrMenu, $innerW)
                $msg = if ($msg.Length -gt $wrapW) { $msg.Substring($wrapW) } else { '' }
                $py++
            }
            $py++
            if ($py -ge $bottomPane) { $py = [Math]::Max($listTop+2, $bottomPane - 1) }
            for ($bi=0; $bi -lt $script:confirmButtons.Count; $bi++) {
                $label = "[ $($script:confirmButtons[$bi]) ]"
                $a = if ($bi -eq $script:confirmIndex) { $attrMenuSel } else { $attrMenu }
                $bx = $px+2 + ($bi*10)
                $screen.Write($bx, $py, $label, $a, [Math]::Max(1, $w - $bx))
                $script:uiHitRegions += [pscustomobject]@{ Kind='confirm'; Index=$bi; X1=$bx; X2=($bx+$label.Length); Y=$py }
            }
        } elseif ($script:mode -eq 'input') {
            $msg = $script:inputPrompt
            $bottomPane = $h - $footerH - 1
            foreach ($chunk in ($msg -split "(.{1,$wrapW})" | Where-Object {$_})) {
                if ($py -lt $bottomPane) { $screen.Write(($px+2), $py, $chunk, $attrMenu, $innerW); $py++ }
            }
            $py++
            if ($py -ge $bottomPane) { $py = [Math]::Max($listTop+2, $bottomPane - 3) }
            $text = [string]$script:inputText
            $cur = [Math]::Max(0, [Math]::Min([int]$script:inputCursor, $text.Length))
            $withCaret = $text.Substring(0, $cur) + '|' + $text.Substring($cur)
            $avail = [Math]::Max(1, $wrapW - 2)
            if ($withCaret.Length -le $avail) {
                $shown = $withCaret
            } else {
                $start = [Math]::Max(0, $cur - [int]($avail / 2))
                $maxStart = [Math]::Max(0, $withCaret.Length - $avail)
                if ($start -gt $maxStart) { $start = $maxStart }
                $shown = $withCaret.Substring($start, $avail)
            }
            $box = '> ' + $shown
            $screen.Write(($px+2), $py, $box.PadRight($wrapW), $attrSel, $innerW)
            $py += 2
            if ($py -lt $bottomPane) { $screen.Write(($px+2), $py, 'Enter=OK  Esc=Cancel', $attrMenu, $innerW) }
        } elseif ($script:mode -eq 'info') {
            $bottomPane = $h - $footerH - 1
            $infoBottom = $bottomPane - 1
            foreach ($ln in $script:infoLines) {
                if ($py -ge $infoBottom) { break }
                $chunk = [string]$ln
                if ($chunk.Length -gt $wrapW) { $chunk = $chunk.Substring(0, [Math]::Max(1,$wrapW-1)) + '~' }
                $screen.Write(($px+2), $py, $chunk, $attrMenu, $innerW)
                $py++
            }
            $py = [Math]::Max($listTop+2, $infoBottom)
            $label = '[ Close ]'
            $screen.Write(($px+2), $py, $label, $attrMenuSel, $innerW)
            $script:uiHitRegions += [pscustomobject]@{ Kind='info'; Index=0; X1=($px+2); X2=($px+2+$label.Length); Y=$py }
        }
    }

    # Status/footer
    $status = " $($script:statusMsg)"
    if ($isDest) {
        if ($script:destItems.Count -gt 0 -and $script:destSelected -ge 0 -and $script:destSelected -lt $script:destItems.Count) {
            $sel = $script:destItems[$script:destSelected]
            $status = (' ' + $sel.Name + '  |  ' + $script:statusMsg)
        }
    } elseif ($script:items.Count -gt 0 -and $script:selected -ge 0 -and $script:selected -lt $script:items.Count) {
        $sel = $script:items[$script:selected]
        $status = (' ' + $sel.Name + '  |  ' + $script:statusMsg)
    }
    $screen.Write(0, ($h-1), $status, $attrStatus, $w)
}

$script:hoverIndex = -1
$script:hoverMenuIndex = -1
$script:uiHitRegions = @()

function Get-ListHit([int]$mx, [int]$my, [int]$w, [int]$h) {
    $listTop = 2; $footerH = 2
    $menuPaneW = 0
    if ($script:mode -in @('menu','confirm','input','info')) { $menuPaneW = [Math]::Min(44, [Math]::Max(28, [int]($w * 0.38))) }
    $listW = $w - $menuPaneW
    $listH = [Math]::Max(1, $h - $listTop - $footerH)
    $rowStart = $listTop + 1
    $visible = $listH - 1
    if ($mx -lt 0 -or $mx -ge $listW) { return -1 }
    if ($my -lt $rowStart -or $my -ge ($rowStart + $visible)) { return -1 }
    $idx = $script:scroll + ($my - $rowStart)
    if ($idx -ge 0 -and $idx -lt $script:items.Count) { return $idx }
    return -1
}

function Get-DestListHit([int]$mx, [int]$my, [int]$w, [int]$h) {
    $listTop = 2; $footerH = 2
    $listH = [Math]::Max(1, $h - $listTop - $footerH)
    $rowStart = $listTop + 1
    $visible = $listH - 1
    if ($mx -lt 0 -or $mx -ge $w) { return -1 }
    if ($my -lt $rowStart -or $my -ge ($rowStart + $visible)) { return -1 }
    $idx = $script:destScroll + ($my - $rowStart)
    if ($idx -ge 0 -and $idx -lt $script:destItems.Count) { return $idx }
    return -1
}

function Handle-ActivateSelection {
    if ($script:items.Count -eq 0) { return }
    if ($script:selected -lt 0 -or $script:selected -ge $script:items.Count) { return }
    $it = $script:items[$script:selected]
    if ($it.IsDir) { Open-SelectedItem } else { Show-ActionMenu $it }
}

function Go-UpFolder {
    $target = Get-ParentPath $script:currentPath
    if ($target) {
        try { $script:currentPath = (Resolve-Path -LiteralPath $target).ProviderPath; $script:selected=0; $script:scroll=0; Refresh-Items; $script:statusMsg='Up one folder.' }
        catch { $script:statusMsg = "Cannot go up: $($_.Exception.Message)" }
    } else { $script:statusMsg = 'Already at root.' }
}

# Main loop
Refresh-Items
$running = $true
$buf = New-Object FS.INPUT_RECORD[] 64
$script:screen = New-Object FS.ScreenBuffer
$lastW = -1; $lastH = -1; $lastLeft = -1; $lastTop = -1
$dirty = $true
try {
    try { [Console]::CursorVisible = $false } catch {}
    while ($running) {
        $sz = Get-BufferSize
        if ($sz.Width -ne $lastW -or $sz.Height -ne $lastH -or $sz.Left -ne $lastLeft -or $sz.Top -ne $lastTop) {
            $lastW = $sz.Width; $lastH = $sz.Height; $lastLeft = $sz.Left; $lastTop = $sz.Top
            $script:screen.Resize($lastW, $lastH)
            $script:screen.Invalidate()
            $dirty = $true
        }
        if ($dirty) {
            Draw-UI
            [void]$script:screen.Flush($script:hOut, $lastLeft, $lastTop)
            $dirty = $false
        }
        $read = 0
        $ok = [FS.ConsoleApi]::ReadConsoleInput($script:hIn, $buf, [System.UInt32]$buf.Length, [ref]$read)
        if (-not $ok -or $read -le 0) { Start-Sleep -Milliseconds 10; continue }
        for ($e=0; $e -lt $read; $e++) {
            $rec = $buf[$e]
            if ($rec.EventType -eq [FS.ConsoleApi]::WINDOW_BUFFER_SIZE_EVENT) { $dirty = $true; continue }
            if ($rec.EventType -eq [FS.ConsoleApi]::KEY_EVENT) {
                $k = $rec.KeyEvent
                if (-not $k.bKeyDown) { continue }
                $dirty = $true
                $vk = [int]$k.wVirtualKeyCode
                $ch = $k.UnicodeChar
                $ctrl = ((([int]$k.dwControlKeyState) -band 0x000C) -ne 0)
                # Ctrl+C behaves like Esc: cancel a prompt or exit from browse mode.
                if ($ctrl -and ($vk -eq 67 -or [int]$ch -eq 3)) { $vk = 27; $ch = [char]0 }
                if ($script:mode -eq 'input') {
                    $text = [string]$script:inputText
                    $cur = [Math]::Max(0, [Math]::Min([int]$script:inputCursor, $text.Length))
                    if ($vk -eq 27) {
                        $script:inputAction=$null
                        $script:mode = if ($script:inputCancelMode) { $script:inputCancelMode } else { 'browse' }
                        $script:statusMsg = if ($script:inputCancelStatus) { $script:inputCancelStatus } else { 'Input cancelled.' }
                    }
                    elseif ($vk -eq 13) {
                        $action=$script:inputAction; $txt=$script:inputText
                        $script:inputAction=$null
                        try { if ($action) { & $action $txt } } catch { $script:mode='browse'; $script:statusMsg = "Action failed: $($_.Exception.Message)" }
                    }
                    elseif ($ctrl -and $vk -eq 86) {
                        try {
                            $pasted = [string](Get-Clipboard -Raw -ErrorAction Stop)
                            $pasted = ($pasted -replace "[\r\n\t]+", ' ')
                            $pasted = $pasted -replace '[\x00-\x1f]', ''
                            if ($pasted) {
                                $script:inputText = $text.Substring(0,$cur) + $pasted + $text.Substring($cur)
                                $script:inputCursor = $cur + $pasted.Length
                            }
                        } catch { $script:statusMsg = "Cannot paste from clipboard: $($_.Exception.Message)" }
                    }
                    elseif ($vk -eq 8) {
                        if ($cur -gt 0) {
                            $script:inputText = $text.Remove($cur - 1, 1)
                            $script:inputCursor = $cur - 1
                        }
                    }
                    elseif ($vk -eq 46) {
                        if ($cur -lt $text.Length) {
                            $script:inputText = $text.Remove($cur, 1)
                            $script:inputCursor = $cur
                        }
                    }
                    elseif ($vk -eq 37) { if ($cur -gt 0) { $script:inputCursor = $cur - 1 } }
                    elseif ($vk -eq 39) { if ($cur -lt $text.Length) { $script:inputCursor = $cur + 1 } }
                    elseif ($vk -eq 36) { $script:inputCursor = 0 }
                    elseif ($vk -eq 35) { $script:inputCursor = $text.Length }
                    elseif ($ch -and [int][char]$ch -ge 32) {
                        $chStr = [string]$ch
                        $script:inputText = $text.Substring(0,$cur) + $chStr + $text.Substring($cur)
                        $script:inputCursor = $cur + 1
                    }
                    continue
                }
                if ($script:mode -eq 'info') {
                    if ($vk -in @(13,27,32)) { $script:mode='browse'; $script:statusMsg='Closed info.' }
                    continue
                }
                if ($script:mode -eq 'confirm') {
                    if ($vk -eq 37 -or $vk -eq 38) { $script:confirmIndex = 0 }
                    elseif ($vk -eq 39 -or $vk -eq 40) { $script:confirmIndex = 1 }
                    elseif ($vk -eq 27) { $act=$script:confirmAction; try { if($act){ & $act $false } } catch { $script:mode='browse'; $script:statusMsg = "Action failed: $($_.Exception.Message)" } }
                    elseif ($vk -eq 13) { $ans = ($script:confirmIndex -eq 0); $act=$script:confirmAction; try { if($act){ & $act $ans } } catch { $script:mode='browse'; $script:statusMsg = "Action failed: $($_.Exception.Message)" } }
                    elseif ($ch -eq 'y' -or $ch -eq 'Y') { $act=$script:confirmAction; try { if($act){ & $act $true } } catch { $script:mode='browse'; $script:statusMsg = "Action failed: $($_.Exception.Message)" } }
                    elseif ($ch -eq 'n' -or $ch -eq 'N') { $act=$script:confirmAction; try { if($act){ & $act $false } } catch { $script:mode='browse'; $script:statusMsg = "Action failed: $($_.Exception.Message)" } }
                    continue
                }
                if ($script:mode -eq 'menu') {
                    if ($vk -eq 38) { if ($script:menuIndex -gt 0) { $script:menuIndex-- } }
                    elseif ($vk -eq 40) { if ($script:menuIndex -lt ($script:menuButtons.Count-1)) { $script:menuIndex++ } }
                    elseif ($vk -eq 27) { $script:mode='browse'; $script:statusMsg='Menu closed.' }
                    elseif ($vk -eq 13) { Invoke-MenuAction $script:menuButtons[$script:menuIndex] }
                    continue
                }
                if ($script:mode -eq 'dest') {
                    if ($vk -eq 38) { if ($script:destSelected -gt 0) { $script:destSelected-- } }
                    elseif ($vk -eq 40) { if ($script:destSelected -lt ($script:destItems.Count-1)) { $script:destSelected++ } }
                    elseif ($vk -eq 33) { $script:destSelected = [Math]::Max(0, $script:destSelected - 10) }
                    elseif ($vk -eq 34) { $script:destSelected = [Math]::Min([Math]::Max(0,$script:destItems.Count-1), $script:destSelected + 10) }
                    elseif ($vk -eq 36) { $script:destSelected = 0 }
                    elseif ($vk -eq 35) { $script:destSelected = [Math]::Max(0,$script:destItems.Count-1) }
                    elseif ($vk -eq 27) {
                        $act = if ($script:destAction -eq 'move') { 'Move' } else { 'Copy' }
                        $script:mode = 'browse'
                        $script:statusMsg = "$act cancelled."
                    }
                    elseif ($vk -eq 13 -or $vk -eq 39) { Open-DestinationItem }
                    elseif ($vk -eq 8 -or $vk -eq 37) { Go-Up-Destination }
                    elseif ($ch -eq 'u' -or $ch -eq 'U') { Use-DestinationFolder }
                    elseif ($ch -eq 't' -or $ch -eq 'T') { Start-DestinationPathInput }
                    continue
                }
                # browse mode
                if ($vk -eq 27) { $running = $false }
                elseif ($vk -eq 38) { if ($script:selected -gt 0) { $script:selected-- } }
                elseif ($vk -eq 40) { if ($script:selected -lt ($script:items.Count-1)) { $script:selected++ } }
                elseif ($vk -eq 13) { Handle-ActivateSelection }
                elseif ($vk -eq 8) { Go-UpFolder }
                elseif ($ch -eq 'n' -or $ch -eq 'N') { Do-CreateNew }
                elseif ($ch -eq 'm' -or $ch -eq 'M') {
                    if ($script:items.Count -gt 0 -and $script:selected -ge 0 -and $script:selected -lt $script:items.Count) { Show-ActionMenu $script:items[$script:selected] }
                }
                elseif ($ch -eq 'c' -or $ch -eq 'C') { Do-CustomCommand }
                elseif ($vk -eq 33) { $script:selected = [Math]::Max(0, $script:selected - 10) } # PgUp
                elseif ($vk -eq 34) { $script:selected = [Math]::Min([Math]::Max(0,$script:items.Count-1), $script:selected + 10) } # PgDn
                elseif ($vk -eq 36) { $script:selected = 0 } # Home
                elseif ($vk -eq 35) { $script:selected = [Math]::Max(0,$script:items.Count-1) } # End
            }
            elseif ($rec.EventType -eq [FS.ConsoleApi]::MOUSE_EVENT) {
                $m = $rec.MouseEvent
                $mx = [int]$m.dwMousePosition.X - $lastLeft
                $my = [int]$m.dwMousePosition.Y - $lastTop
                $flags = $m.dwEventFlags
                $btn = $m.dwButtonState
                # Hover tracking
                $newHoverIndex = -1
                $newHoverDest = -1
                if ($script:mode -eq 'browse') { $newHoverIndex = Get-ListHit $mx $my $lastW $lastH }
                elseif ($script:mode -eq 'dest') { $newHoverDest = Get-DestListHit $mx $my $lastW $lastH }
                $newHoverMenu = -1
                if ($script:mode -eq 'menu') {
                    foreach ($hr in $script:uiHitRegions) {
                        if ($hr.Kind -eq 'menu' -and $my -eq $hr.Y -and $mx -ge $hr.X1 -and $mx -lt $hr.X2) { $newHoverMenu = $hr.Index }
                    }
                }
                if ($newHoverIndex -ne $script:hoverIndex -or $newHoverMenu -ne $script:hoverMenuIndex -or $newHoverDest -ne $script:destHoverIndex) {
                    $script:hoverIndex = $newHoverIndex
                    $script:hoverMenuIndex = $newHoverMenu
                    $script:destHoverIndex = $newHoverDest
                    $dirty = $true
                }
                # Wheel
                if (($flags -band [FS.ConsoleApi]::MOUSE_WHEELED) -ne 0) {
                    $delta = [int]($btn -shr 16)
                    if ($delta -gt 32767) { $delta = $delta - 65536 } # signed high word
                    if ($script:mode -eq 'browse') {
                        if ($delta -gt 0) { $script:selected = [Math]::Max(0, $script:selected - 3) }
                        else { $script:selected = [Math]::Min([Math]::Max(0,$script:items.Count-1), $script:selected + 3) }
                    } elseif ($script:mode -eq 'dest') {
                        if ($delta -gt 0) { $script:destSelected = [Math]::Max(0, $script:destSelected - 3) }
                        else { $script:destSelected = [Math]::Min([Math]::Max(0,$script:destItems.Count-1), $script:destSelected + 3) }
                    } elseif ($script:mode -eq 'menu') {
                        if ($delta -gt 0) { $script:menuIndex = [Math]::Max(0, $script:menuIndex - 1) }
                        else { $script:menuIndex = [Math]::Min($script:menuButtons.Count-1, $script:menuIndex + 1) }
                    }
                    $dirty = $true
                }
                # Click
                $isClick = (($flags -eq 0) -and (($btn -band [FS.ConsoleApi]::FRFS_LEFT_1ST_BUTTON_PRESSED) -ne 0))
                if ($isClick) {
                    $dirty = $true
                    # Check UI regions first
                    $handled = $false
                    foreach ($hr in $script:uiHitRegions) {
                        if ($my -eq $hr.Y -and $mx -ge $hr.X1 -and $mx -lt $hr.X2) {
                            if ($hr.Kind -eq 'menu' -and $script:mode -eq 'menu') {
                                if ($hr.Index -ge 0 -and $hr.Index -lt $script:menuButtons.Count) {
                                    $script:menuIndex = $hr.Index
                                    try { Invoke-MenuAction $script:menuButtons[$hr.Index] } catch { $script:mode='browse'; $script:statusMsg = "Action failed: $($_.Exception.Message)" }
                                }
                                $handled=$true; break
                            }
                            if ($hr.Kind -eq 'confirm' -and $script:mode -eq 'confirm') {
                                $ans = ($hr.Index -eq 0); $act=$script:confirmAction
                                try { if($act){ & $act $ans } } catch { $script:mode='browse'; $script:statusMsg = "Action failed: $($_.Exception.Message)" }
                                $handled=$true; break
                            }
                            if ($hr.Kind -eq 'info' -and $script:mode -eq 'info') { $script:mode='browse'; $script:statusMsg='Closed info.'; $handled=$true; break }
                        }
                    }
                    if (-not $handled -and $script:mode -eq 'browse') {
                        $hit = Get-ListHit $mx $my $lastW $lastH
                        if ($hit -ge 0) {
                            $script:selected = $hit
                            $it = $script:items[$hit]
                            if ($it.IsDir) { Open-SelectedItem } else { Show-ActionMenu $it }
                        }
                    }
                    if (-not $handled -and $script:mode -eq 'dest') {
                        $hit = Get-DestListHit $mx $my $lastW $lastH
                        if ($hit -ge 0) {
                            $script:destSelected = $hit
                            Open-DestinationItem
                        }
                    }
                }
            }
        }
    }
}
finally {
    foreach ($hIcon in $script:appIcons) { try { [void][FS.ConsoleApi]::DestroyIcon($hIcon) } catch {} }
    try { [Console]::CursorVisible = $true } catch {}
    try { [FS.ConsoleApi]::SetConsoleMode($script:hIn, $script:origInMode) } catch {}
    Clear-ScreenBuffer
    Write-Host "FileSail exited." -ForegroundColor Cyan
    try { [Console]::ResetColor() } catch {}
}
