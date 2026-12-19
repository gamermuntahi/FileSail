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
$script:appVersion = '1.2.0'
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
using System.Collections.Concurrent;
using System.Collections.Generic;
using System.Globalization;
using System.IO;
using System.Runtime.InteropServices;
using System.Text;
using System.Threading;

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

    public sealed class SearchEntry {
        public string Name;
        public string FullName;
        public string RelativePath;
        public string Extension;
        public bool IsDirectory;
        public long Length;
        public DateTime Modified;
    }

    public sealed class SearchIndex {
        public string Root;
        public SearchEntry[] Entries;
        public bool Truncated;
        public int DirectoryErrors;
        public long BuildMilliseconds;
    }

    public sealed class SearchResult {
        public SearchEntry[] Entries;
        public int TotalMatches;
        public bool ResultTruncated;
        public long QueryMilliseconds;
    }

    public static class SmartSearch {
        private sealed class SizeCond { public string Op; public long Value; }
        private sealed class DateCond { public int Kind; public DateTime Value; }
        private sealed class QSpec {
            public List<string> Include = new List<string>();
            public List<string> Exclude = new List<string>();
            public List<string> Extensions = new List<string>();
            public List<SizeCond> Sizes = new List<SizeCond>();
            public List<DateCond> Dates = new List<DateCond>();
            public string Kind = "";
        }
        private sealed class Match { public SearchEntry Entry; public int Score; }

        private static readonly string[] ImageExt = { "jpg","jpeg","png","gif","bmp","webp","svg","ico","tif","tiff","heic","raw" };
        private static readonly string[] VideoExt = { "mp4","mkv","avi","mov","wmv","flv","webm","m4v","mpg","mpeg","3gp","ts" };
        private static readonly string[] AudioExt = { "mp3","wav","flac","aac","ogg","m4a","wma","opus","mid","midi" };
        private static readonly string[] DocExt = { "pdf","doc","docx","xls","xlsx","ppt","pptx","txt","rtf","odt","ods","odp","csv","md","epub","log" };
        private static readonly string[] ArchiveExt = { "zip","rar","7z","tar","gz","bz2","xz","iso","cab","tgz","zst" };
        private static readonly string[] CodeExt = { "ps1","psm1","bat","cmd","cs","js","ts","html","htm","css","json","xml","yml","yaml","py","java","c","cpp","h","hpp","go","rs","sh","sql","ini","cfg","conf","toml","vue","jsx","tsx" };

        public static SearchIndex BuildIndex(string root, int maxEntries) {
            DateTime started = DateTime.UtcNow;
            if (maxEntries <= 0) maxEntries = 250000;
            string rootFull = Path.GetFullPath(root);
            ConcurrentQueue<string> queue = new ConcurrentQueue<string>();
            ConcurrentBag<SearchEntry> bag = new ConcurrentBag<SearchEntry>();
            int entryCount = 0;
            int pending = 1;
            int stopped = 0;
            int truncated = 0;
            int dirErrors = 0;
            int workerCount = Environment.ProcessorCount;
            if (workerCount < 2) workerCount = 2;
            if (workerCount > 8) workerCount = 8;
            queue.Enqueue(rootFull);
            Thread[] workers = new Thread[workerCount];
            for (int w = 0; w < workerCount; w++) {
                Thread t = new Thread(delegate() {
                    while (true) {
                        if (Thread.VolatileRead(ref stopped) != 0) break;
                        string dir;
                        if (!queue.TryDequeue(out dir)) {
                            if (Thread.VolatileRead(ref pending) == 0) break;
                            Thread.Sleep(1);
                            continue;
                        }
                        try {
                            DirectoryInfo di = new DirectoryInfo(dir);
                            FileSystemInfo[] infos = di.GetFileSystemInfos();
                            for (int i = 0; i < infos.Length; i++) {
                                if (Thread.VolatileRead(ref stopped) != 0) break;
                                FileSystemInfo info = infos[i];
                                try {
                                    FileAttributes attrs = info.Attributes;
                                    if ((attrs & FileAttributes.ReparsePoint) != 0) continue;
                                    bool isDir = (attrs & FileAttributes.Directory) != 0;
                                    int c = Interlocked.Increment(ref entryCount);
                                    if (c > maxEntries) {
                                        Interlocked.Exchange(ref stopped, 1);
                                        Interlocked.Exchange(ref truncated, 1);
                                        break;
                                    }
                                    SearchEntry e = new SearchEntry();
                                    e.Name = info.Name;
                                    e.FullName = info.FullName;
                                    e.RelativePath = info.FullName.Substring(rootFull.Length).TrimStart(Path.DirectorySeparatorChar, Path.AltDirectorySeparatorChar);
                                    e.IsDirectory = isDir;
                                    e.Modified = info.LastWriteTime;
                                    if (isDir) {
                                        e.Extension = "";
                                        e.Length = -1;
                                        queue.Enqueue(info.FullName);
                                        Interlocked.Increment(ref pending);
                                    } else {
                                        FileInfo fi = info as FileInfo;
                                        e.Length = fi != null ? fi.Length : 0;
                                        string ext = info.Extension;
                                        e.Extension = ext == null ? "" : ext.TrimStart('.').ToLowerInvariant();
                                    }
                                    bag.Add(e);
                                } catch (Exception) { }
                            }
                        } catch (Exception) {
                            Interlocked.Increment(ref dirErrors);
                        }
                        Interlocked.Decrement(ref pending);
                    }
                });
                t.IsBackground = true;
                t.Start();
                workers[w] = t;
            }
            for (int i = 0; i < workers.Length; i++) workers[i].Join();
            SearchEntry[] entries = new SearchEntry[bag.Count];
            bag.CopyTo(entries, 0);
            SearchIndex index = new SearchIndex();
            index.Root = rootFull;
            index.Entries = entries;
            index.Truncated = Thread.VolatileRead(ref truncated) != 0;
            index.DirectoryErrors = Thread.VolatileRead(ref dirErrors);
            index.BuildMilliseconds = (long)(DateTime.UtcNow - started).TotalMilliseconds;
            return index;
        }

        private static List<string> Tokenize(string query) {
            List<string> tokens = new List<string>();
            if (query == null) return tokens;
            StringBuilder sb = new StringBuilder();
            bool quoted = false;
            for (int i = 0; i < query.Length; i++) {
                char c = query[i];
                if (c == '"') { quoted = !quoted; continue; }
                if (char.IsWhiteSpace(c) && !quoted) {
                    if (sb.Length > 0) { tokens.Add(sb.ToString()); sb.Length = 0; }
                } else sb.Append(c);
            }
            if (sb.Length > 0) tokens.Add(sb.ToString());
            return tokens;
        }

        private static void AddAll(List<string> target, string[] values) {
            for (int i = 0; i < values.Length; i++) target.Add(values[i]);
        }

        private static bool TryParseSizeValue(string text, out long value) {
            value = 0;
            string s = (text ?? "").Trim().ToLowerInvariant().Replace(" ", "");
            if (s.Length == 0) return false;
            int i = 0;
            bool dot = false;
            while (i < s.Length) {
                char c = s[i];
                if (c >= '0' && c <= '9') { i++; continue; }
                if (c == '.' && !dot) { dot = true; i++; continue; }
                break;
            }
            if (i == 0) return false;
            double num;
            if (!Double.TryParse(s.Substring(0, i), NumberStyles.AllowDecimalPoint, CultureInfo.InvariantCulture, out num)) return false;
            string suffix = s.Substring(i);
            long mult = 1;
            if (suffix == "" || suffix == "b") mult = 1;
            else if (suffix == "k" || suffix == "kb") mult = 1024L;
            else if (suffix == "m" || suffix == "mb") mult = 1024L * 1024L;
            else if (suffix == "g" || suffix == "gb") mult = 1024L * 1024L * 1024L;
            else if (suffix == "t" || suffix == "tb") mult = 1024L * 1024L * 1024L * 1024L;
            else return false;
            double product = num * mult;
            if (product < 0 || product > 9.0e18) return false;
            value = (long)Math.Round(product);
            return true;
        }

        private static bool TryParseDatePoint(string text, out DateTime value) {
            value = DateTime.MinValue;
            string s = (text ?? "").Trim();
            if (DateTime.TryParseExact(s, "yyyy-MM-dd", CultureInfo.InvariantCulture, DateTimeStyles.None, out value)) return true;
            if (DateTime.TryParseExact(s, "yyyy-MM", CultureInfo.InvariantCulture, DateTimeStyles.None, out value)) return true;
            if (DateTime.TryParseExact(s, "yyyy", CultureInfo.InvariantCulture, DateTimeStyles.None, out value)) return true;
            if (DateTime.TryParse(s, CultureInfo.InvariantCulture, DateTimeStyles.None, out value)) { value = value.Date; return true; }
            return false;
        }

        private static void ParseClause(QSpec spec, string term, bool negative) {
            string lower = term.ToLowerInvariant();
            if (negative) { spec.Exclude.Add(lower); return; }
            if (lower.StartsWith("ext:")) {
                string val = term.Substring(4);
                bool any = false;
                string[] parts = val.Split(new char[] { ',', ';', '|' }, StringSplitOptions.RemoveEmptyEntries);
                for (int i = 0; i < parts.Length; i++) {
                    string p = parts[i].Trim().ToLowerInvariant();
                    if (p.StartsWith("*.")) p = p.Substring(2);
                    else if (p.StartsWith(".") || p.StartsWith("*")) p = p.TrimStart('.', '*');
                    if (p.Length > 0) { spec.Extensions.Add(p); any = true; }
                }
                if (any) return;
            } else if (lower.StartsWith("type:")) {
                string t = term.Substring(5).Trim().ToLowerInvariant();
                if (t == "image" || t == "images" || t == "picture" || t == "pictures") { AddAll(spec.Extensions, ImageExt); return; }
                if (t == "video" || t == "videos" || t == "movie" || t == "movies") { AddAll(spec.Extensions, VideoExt); return; }
                if (t == "audio" || t == "music" || t == "sound") { AddAll(spec.Extensions, AudioExt); return; }
                if (t == "document" || t == "documents" || t == "doc" || t == "docs") { AddAll(spec.Extensions, DocExt); return; }
                if (t == "archive" || t == "archives" || t == "compressed") { AddAll(spec.Extensions, ArchiveExt); return; }
                if (t == "code" || t == "script" || t == "scripts" || t == "source") { AddAll(spec.Extensions, CodeExt); return; }
                if (t == "folder" || t == "folders" || t == "dir" || t == "directory" || t == "directories") { spec.Kind = "dir"; return; }
                if (t == "file" || t == "files") { spec.Kind = "file"; return; }
                if (t.Length > 0) { spec.Extensions.Add(t.TrimStart('.', '*')); return; }
            } else if (lower.StartsWith("kind:")) {
                string k = term.Substring(5).Trim().ToLowerInvariant();
                if (k == "file" || k == "files") { spec.Kind = "file"; return; }
                if (k == "folder" || k == "dir" || k == "directory") { spec.Kind = "dir"; return; }
            } else if (lower.StartsWith("size:")) {
                string val = term.Substring(5).Trim().ToLowerInvariant().Replace(" ", "");
                int rangeIdx = val.IndexOf("..");
                if (rangeIdx > 0) {
                    long lo, hi;
                    if (TryParseSizeValue(val.Substring(0, rangeIdx), out lo) && TryParseSizeValue(val.Substring(rangeIdx + 2), out hi)) {
                        spec.Sizes.Add(new SizeCond { Op = ">=", Value = lo });
                        spec.Sizes.Add(new SizeCond { Op = "<=", Value = hi });
                        return;
                    }
                } else {
                    string op = "=";
                    string num = val;
                    if (val.StartsWith(">=") || val.StartsWith("<=") || val.StartsWith("==")) { op = val.Substring(0, 2); num = val.Substring(2); }
                    else if (val.StartsWith(">") || val.StartsWith("<")) { op = val.Substring(0, 1); num = val.Substring(1); }
                    long sz;
                    if (TryParseSizeValue(num, out sz)) { spec.Sizes.Add(new SizeCond { Op = op, Value = sz }); return; }
                }
            } else if (lower.StartsWith("date:")) {
                string d = term.Substring(5).Trim().ToLowerInvariant();
                DateTime now = DateTime.Now;
                if (d == "today") {
                    spec.Dates.Add(new DateCond { Kind = 0, Value = now.Date });
                    spec.Dates.Add(new DateCond { Kind = 1, Value = now.Date.AddDays(1) });
                    return;
                }
                if (d == "yesterday") {
                    spec.Dates.Add(new DateCond { Kind = 0, Value = now.Date.AddDays(-1) });
                    spec.Dates.Add(new DateCond { Kind = 1, Value = now.Date });
                    return;
                }
                if (d == "week" || d == "7d" || d == "7days" || d == "last7") {
                    spec.Dates.Add(new DateCond { Kind = 0, Value = now.AddDays(-7) });
                    return;
                }
                if (d == "month" || d == "30d" || d == "30days" || d == "last30") {
                    spec.Dates.Add(new DateCond { Kind = 0, Value = now.AddDays(-30) });
                    return;
                }
                if (d == "thismonth") {
                    DateTime first = new DateTime(now.Year, now.Month, 1);
                    spec.Dates.Add(new DateCond { Kind = 0, Value = first });
                    spec.Dates.Add(new DateCond { Kind = 1, Value = first.AddMonths(1) });
                    return;
                }
                if (d == "thisyear") {
                    DateTime first = new DateTime(now.Year, 1, 1);
                    spec.Dates.Add(new DateCond { Kind = 0, Value = first });
                    spec.Dates.Add(new DateCond { Kind = 1, Value = first.AddYears(1) });
                    return;
                }
                DateTime point;
                if (TryParseDatePoint(d, out point)) {
                    if (d.Length == 4) {
                        spec.Dates.Add(new DateCond { Kind = 0, Value = new DateTime(point.Year, 1, 1) });
                        spec.Dates.Add(new DateCond { Kind = 1, Value = new DateTime(point.Year + 1, 1, 1) });
                    } else if (d.Length == 7) {
                        DateTime first = new DateTime(point.Year, point.Month, 1);
                        spec.Dates.Add(new DateCond { Kind = 0, Value = first });
                        spec.Dates.Add(new DateCond { Kind = 1, Value = first.AddMonths(1) });
                    } else {
                        spec.Dates.Add(new DateCond { Kind = 0, Value = point.Date });
                        spec.Dates.Add(new DateCond { Kind = 1, Value = point.Date.AddDays(1) });
                    }
                    return;
                }
            } else if (lower.StartsWith("after:")) {
                DateTime point;
                if (TryParseDatePoint(term.Substring(6), out point)) {
                    spec.Dates.Add(new DateCond { Kind = 0, Value = point });
                    return;
                }
            } else if (lower.StartsWith("before:")) {
                DateTime point;
                if (TryParseDatePoint(term.Substring(7), out point)) {
                    spec.Dates.Add(new DateCond { Kind = 1, Value = point });
                    return;
                }
            }
            spec.Include.Add(lower);
        }

        private static bool EvalSize(SizeCond c, long len) {
            if (c.Op == ">") return len > c.Value;
            if (c.Op == ">=") return len >= c.Value;
            if (c.Op == "<") return len < c.Value;
            if (c.Op == "<=") return len <= c.Value;
            return len == c.Value;
        }

        private static bool EvalDate(DateCond c, DateTime modified, DateTime now) {
            if (c.Kind == 0) return modified >= c.Value;
            if (c.Kind == 1) return modified < c.Value;
            if (c.Kind == 2) return modified.Date == c.Value.Date;
            return true;
        }

        public static SearchResult Query(SearchIndex index, string query, int maxResults) {
            DateTime started = DateTime.UtcNow;
            if (maxResults <= 0) maxResults = 2000;
            QSpec spec = new QSpec();
            List<string> tokens = Tokenize(query);
            for (int i = 0; i < tokens.Count; i++) {
                string t = tokens[i];
                if (t.Length == 0) continue;
                if (t.StartsWith("-") && t.Length > 1) ParseClause(spec, t.Substring(1), true);
                else ParseClause(spec, t, false);
            }
            List<Match> matches = new List<Match>();
            SearchEntry[] entries = index.Entries;
            DateTime now = DateTime.Now;
            for (int i = 0; i < entries.Length; i++) {
                SearchEntry e = entries[i];
                if (spec.Kind == "file" && e.IsDirectory) continue;
                if (spec.Kind == "dir" && !e.IsDirectory) continue;
                if (spec.Extensions.Count > 0) {
                    if (e.IsDirectory) continue;
                    bool extOk = false;
                    for (int x = 0; x < spec.Extensions.Count; x++) {
                        string ex = spec.Extensions[x];
                        if (e.Extension == ex || e.Name.EndsWith("." + ex, StringComparison.OrdinalIgnoreCase)) { extOk = true; break; }
                    }
                    if (!extOk) continue;
                }
                if (spec.Sizes.Count > 0) {
                    if (e.IsDirectory) continue;
                    bool sizeOk = true;
                    for (int s = 0; s < spec.Sizes.Count; s++) { if (!EvalSize(spec.Sizes[s], e.Length)) { sizeOk = false; break; } }
                    if (!sizeOk) continue;
                }
                bool dateOk = true;
                for (int d = 0; d < spec.Dates.Count; d++) { if (!EvalDate(spec.Dates[d], e.Modified, now)) { dateOk = false; break; } }
                if (!dateOk) continue;
                bool ok = true;
                int score = 0;
                for (int t = 0; t < spec.Include.Count; t++) {
                    string term = spec.Include[t];
                    bool inName = e.Name.IndexOf(term, StringComparison.OrdinalIgnoreCase) >= 0;
                    bool inPath = inName || e.RelativePath.IndexOf(term, StringComparison.OrdinalIgnoreCase) >= 0;
                    if (!inName && !inPath) { ok = false; break; }
                    if (inName) {
                        if (e.Name.Equals(term, StringComparison.OrdinalIgnoreCase)) score += 1000;
                        else if (e.Name.StartsWith(term, StringComparison.OrdinalIgnoreCase)) score += 400;
                        else score += 200;
                    } else score += 50;
                }
                if (!ok) continue;
                for (int x = 0; x < spec.Exclude.Count; x++) {
                    string ex = spec.Exclude[x];
                    if (e.Name.IndexOf(ex, StringComparison.OrdinalIgnoreCase) >= 0 || e.RelativePath.IndexOf(ex, StringComparison.OrdinalIgnoreCase) >= 0) { ok = false; break; }
                }
                if (!ok) continue;
                matches.Add(new Match { Entry = e, Score = score });
            }
            matches.Sort(delegate(Match a, Match b) {
                int c = b.Score.CompareTo(a.Score);
                if (c != 0) return c;
                int d = b.Entry.IsDirectory.CompareTo(a.Entry.IsDirectory);
                if (d != 0) return d;
                c = String.Compare(a.Entry.RelativePath, b.Entry.RelativePath, StringComparison.OrdinalIgnoreCase);
                if (c != 0) return c;
                return String.Compare(a.Entry.Name, b.Entry.Name, StringComparison.OrdinalIgnoreCase);
            });
            SearchResult result = new SearchResult();
            result.TotalMatches = matches.Count;
            int count = matches.Count > maxResults ? maxResults : matches.Count;
            result.ResultTruncated = matches.Count > maxResults;
            SearchEntry[] outEntries = new SearchEntry[count];
            for (int i = 0; i < count; i++) outEntries[i] = matches[i].Entry;
            result.Entries = outEntries;
            result.QueryMilliseconds = (long)(DateTime.UtcNow - started).TotalMilliseconds;
            return result;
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

function Get-FileTypeTag([string]$name, [bool]$isDir) {
    if ($isDir) { return '[DIR]' }
    $ext = [IO.Path]::GetExtension([string]$name).TrimStart('.').ToLowerInvariant()
    if (-not $ext) { return '[FIL]' }
    if ($ext.Length -gt 3) { $ext = $ext.Substring(0, 3) }
    return ('[' + $ext.ToUpperInvariant().PadRight(3) + ']')
}

function Get-DirectoryItems([string]$path) {
    $items = New-Object System.Collections.ArrayList
    $parent = Get-ParentPath $path
    if ($parent) {
        [void]$items.Add([pscustomobject]@{ Name='..'; Display='..'; FullName=$parent; IsDir=$true; IsUp=$true; Size=''; Modified=$null; Length=[long]0; Extension=''; TypeTag='[UP ]'; RelativePath=''; Location='' })
    }
    try {
        foreach ($entry in (Get-ChildItem -LiteralPath $path -Force -ErrorAction Stop)) {
            if ($entry.PSIsContainer) {
                [void]$items.Add([pscustomobject]@{ Name=$entry.Name; Display=$entry.Name; FullName=$entry.FullName; IsDir=$true; IsUp=$false; Size='<DIR>'; Modified=$entry.LastWriteTime; Length=[long]0; Extension=''; TypeTag='[DIR]'; RelativePath=$entry.Name; Location='' })
            } else {
                $ext = [IO.Path]::GetExtension($entry.Name).TrimStart('.').ToLowerInvariant()
                [void]$items.Add([pscustomobject]@{ Name=$entry.Name; Display=$entry.Name; FullName=$entry.FullName; IsDir=$false; IsUp=$false; Size=(Format-Size $entry.Length); Modified=$entry.LastWriteTime; Length=[long]$entry.Length; Extension=$ext; TypeTag=(Get-FileTypeTag $entry.Name $false); RelativePath=$entry.Name; Location='' })
            }
        }
    } catch {
        $script:statusMsg = "Error reading directory: $($_.Exception.Message)"
    }
    return ,$items.ToArray()
}

$script:currentPath = (Get-Location).ProviderPath
$script:items = @()
$script:selected = 0
$script:scroll = 0
$script:statusMsg = 'Ready. Enter=open, M=actions, V=Sort & Filter, B=Breadcrumbs, /=Smart Search, Esc=exit.'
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
$script:sourceItems = @()
$script:sortKey = 'name'
$script:sortDir = 'asc'
$script:filterKey = 'all'
$script:customExtFilter = ''
$script:filterExtList = @()
$script:searchActive = $false
$script:searchRoot = ''
$script:searchQuery = ''
$script:lastSearchQuery = ''
$script:searchRawItems = @()
$script:searchIndexCache = @{}
$script:searchResultsTotal = 0
$script:searchIndexTotal = 0
$script:searchIndexMs = 0
$script:searchQueryMs = 0
$script:searchIndexNew = $false
$script:searchIndexTruncated = $false
$script:searchResultTruncated = $false
$script:searchDirErrors = 0
$script:crumbCrumbs = @()
$script:crumbIndex = 0
$script:crumbHoverIndex = -1
$script:viewHoverIndex = -1
$script:viewReturnMode = 'browse'
$script:viewReturnStatus = ''
$script:viewIndex = 0
$script:menuReturnMode = 'browse'
$script:confirmReturnMode = 'browse'
$script:docExtensions = @('pdf','doc','docx','xls','xlsx','ppt','pptx','txt','rtf','odt','ods','odp','csv','md','epub','log')
$script:imageExtensions = @('jpg','jpeg','png','gif','bmp','webp','svg','ico','tif','tiff','heic','raw')
$script:videoExtensions = @('mp4','mkv','avi','mov','wmv','flv','webm','m4v','mpg','mpeg','3gp','ts')
$script:audioExtensions = @('mp3','wav','flac','aac','ogg','m4a','wma','opus','mid','midi')
$script:archiveExtensions = @('zip','rar','7z','tar','gz','bz2','xz','iso','cab','tgz','zst')
$script:codeExtensions = @('ps1','psm1','bat','cmd','cs','js','ts','html','htm','css','json','xml','yml','yaml','py','java','c','cpp','h','hpp','go','rs','sh','sql','ini','cfg','conf','toml','vue','jsx','tsx')

function Get-SortLabel([string]$key) {
    switch ($key) {
        'size' { return 'Size' }
        'type' { return 'Type' }
        'modified' { return 'Date modified' }
        'relevance' { return 'Relevance' }
        default { return 'Name' }
    }
}

function Get-SortShortLabel([string]$key) {
    switch ($key) {
        'size' { return 'Size' }
        'type' { return 'Type' }
        'modified' { return 'Date' }
        'relevance' { return 'Relevance' }
        default { return 'Name' }
    }
}

function Get-FilterLabel([string]$key) {
    switch ($key) {
        'files' { return 'Files only' }
        'large' { return 'Large (>= 100 MB)' }
        'small' { return 'Small (< 1 MB)' }
        'documents' { return 'Documents' }
        'images' { return 'Images' }
        'video' { return 'Video' }
        'audio' { return 'Audio' }
        'archives' { return 'Archives' }
        'code' { return 'Code / scripts' }
        'today' { return 'Modified today' }
        'week' { return 'Modified last 7 days' }
        'month' { return 'Modified last 30 days' }
        'extension' {
            $shown = if ($script:customExtFilter) { $script:customExtFilter } else { 'none' }
            return "Extension ($shown)"
        }
        default { return 'All items' }
    }
}

function Get-FilterShortLabel([string]$key) {
    switch ($key) {
        'files' { return 'Files only' }
        'large' { return 'Large 100MB+' }
        'small' { return 'Small <1MB' }
        'documents' { return 'Docs' }
        'images' { return 'Images' }
        'video' { return 'Video' }
        'audio' { return 'Audio' }
        'archives' { return 'Archives' }
        'code' { return 'Code' }
        'today' { return 'Today' }
        'week' { return '7 days' }
        'month' { return '30 days' }
        'extension' {
            if ($script:customExtFilter) { return "Ext $($script:customExtFilter)" }
            return 'Extension'
        }
        default { return 'All' }
    }
}

function Get-FilterCycleKeys {
    $keys = @('all','files','large','small','documents','images','video','audio','archives','code','today','week','month')
    if ($script:filterKey -eq 'extension' -or $script:filterExtList.Count -gt 0) { $keys += 'extension' }
    return ,$keys
}

function Test-ItemMatchesFilter($item) {
    if ($script:filterKey -eq 'all') { return $true }
    if ($item.IsUp) { return $true }
    if ($script:searchActive -and $item.IsDir) { return $false }
    if ($script:filterKey -eq 'files') { return (-not $item.IsDir) }
    if ($item.IsDir) { return $true }
    switch ($script:filterKey) {
        'large' { return ([long]$item.Length -ge 104857600) }
        'small' { return ([long]$item.Length -lt 1048576) }
        'documents' { return ($script:docExtensions -contains $item.Extension) }
        'images' { return ($script:imageExtensions -contains $item.Extension) }
        'video' { return ($script:videoExtensions -contains $item.Extension) }
        'audio' { return ($script:audioExtensions -contains $item.Extension) }
        'archives' { return ($script:archiveExtensions -contains $item.Extension) }
        'code' { return ($script:codeExtensions -contains $item.Extension) }
        'today' {
            if (-not $item.Modified) { return $false }
            return ($item.Modified.Date -eq (Get-Date).Date)
        }
        'week' {
            if (-not $item.Modified) { return $false }
            return ($item.Modified -ge (Get-Date).AddDays(-7))
        }
        'month' {
            if (-not $item.Modified) { return $false }
            return ($item.Modified -ge (Get-Date).AddDays(-30))
        }
        'extension' {
            $nameLower = ([string]$item.Name).ToLowerInvariant()
            foreach ($ext in $script:filterExtList) {
                if ($item.Extension -eq $ext -or $nameLower.EndsWith('.' + $ext)) { return $true }
            }
            return $false
        }
    }
    return $true
}

function Sort-ItemGroup($list, [string]$key, [bool]$descending) {
    if ($list.Count -le 1) { return @($list) }
    if ($key -eq 'name') {
        $nameExpr = { if ($_.Display) { $_.Display } else { $_.Name } }
        if ($descending) { return @($list | Sort-Object -Property @{ Expression = $nameExpr; Descending = $true }) }
        return @($list | Sort-Object -Property @{ Expression = $nameExpr; Ascending = $true })
    }
    if ($key -eq 'modified') {
        if ($descending) {
            return @($list | Sort-Object -Property @{ Expression = { if ($_.Modified) { $_.Modified } else { [DateTime]::MinValue } }; Descending = $true }, @{ Expression = { $_.Name }; Ascending = $true })
        }
        return @($list | Sort-Object -Property @{ Expression = { if ($_.Modified) { $_.Modified } else { [DateTime]::MinValue } }; Ascending = $true }, @{ Expression = { $_.Name }; Ascending = $true })
    }
    if ($key -eq 'size') {
        if ($descending) {
            return @($list | Sort-Object -Property @{ Expression = { [long]$_.Length }; Descending = $true }, @{ Expression = { $_.Name }; Ascending = $true })
        }
        return @($list | Sort-Object -Property @{ Expression = { [long]$_.Length }; Ascending = $true }, @{ Expression = { $_.Name }; Ascending = $true })
    }
    if ($key -eq 'type') {
        if ($descending) {
            return @($list | Sort-Object -Property @{ Expression = { $_.Extension }; Descending = $true }, @{ Expression = { $_.Name }; Ascending = $true })
        }
        return @($list | Sort-Object -Property @{ Expression = { $_.Extension }; Ascending = $true }, @{ Expression = { $_.Name }; Ascending = $true })
    }
    return @($list | Sort-Object Name)
}

function Rebuild-DisplayedItems {
    $keepFullName = $null
    if ($script:selected -ge 0 -and $script:selected -lt $script:items.Count) {
        $keepFullName = $script:items[$script:selected].FullName
    }
    $base = if ($script:searchActive) { $script:searchRawItems } else { $script:sourceItems }
    $result = New-Object System.Collections.ArrayList
    $desc = ($script:sortDir -eq 'desc')
    if ($script:searchActive -and $script:sortKey -eq 'relevance') {
        foreach ($it in $base) {
            if (-not (Test-ItemMatchesFilter $it)) { continue }
            [void]$result.Add($it)
        }
        $script:items = $result.ToArray()
        if ($desc -and $script:items.Count -gt 1) { [Array]::Reverse($script:items) }
    } else {
        $upItems = New-Object System.Collections.ArrayList
        $dirItems = New-Object System.Collections.ArrayList
        $fileItems = New-Object System.Collections.ArrayList
        foreach ($it in $base) {
            if (-not (Test-ItemMatchesFilter $it)) { continue }
            if ($it.IsUp) { [void]$upItems.Add($it) }
            elseif ($it.IsDir) { [void]$dirItems.Add($it) }
            else { [void]$fileItems.Add($it) }
        }
        $dirKey = if ($script:sortKey -eq 'modified') { 'modified' } else { 'name' }
        $sortedDirs = Sort-ItemGroup $dirItems $dirKey $desc
        $sortedFiles = Sort-ItemGroup $fileItems $script:sortKey $desc
        foreach ($it in $upItems) { [void]$result.Add($it) }
        foreach ($it in $sortedDirs) { if ($it) { [void]$result.Add($it) } }
        foreach ($it in $sortedFiles) { if ($it) { [void]$result.Add($it) } }
        $script:items = $result.ToArray()
    }
    $newSelected = -1
    if ($keepFullName) {
        for ($i = 0; $i -lt $script:items.Count; $i++) {
            if ($script:items[$i].FullName -ieq $keepFullName) { $newSelected = $i; break }
        }
    }
    if ($newSelected -ge 0) { $script:selected = $newSelected }
    elseif ($script:selected -ge $script:items.Count) { $script:selected = [Math]::Max(0, $script:items.Count - 1) }
    if ($script:selected -lt 0) { $script:selected = 0 }
    if ($script:scroll -lt 0) { $script:scroll = 0 }
    $script:hoverIndex = -1
}

function Refresh-Items {
    if ($script:searchActive -and $script:searchQuery) {
        [void](Invoke-SmartSearch $script:searchQuery $true $true)
        $script:hoverIndex = -1
        $script:hoverMenuIndex = -1
        return
    }
    $script:sourceItems = Get-DirectoryItems $script:currentPath
    $script:searchActive = $false
    Rebuild-DisplayedItems
    $script:hoverIndex = -1
    $script:hoverMenuIndex = -1
}

function Navigate-ToPath([string]$path, [string]$status = 'Opened folder.') {
    try {
        $resolved = (Resolve-Path -LiteralPath $path -ErrorAction Stop).ProviderPath
        if (-not [IO.Directory]::Exists($resolved)) { throw 'Not a folder.' }
        $script:currentPath = $resolved
        $script:selected = 0
        $script:scroll = 0
        $script:mode = 'browse'
        $script:searchActive = $false
        $script:searchQuery = ''
        if ($script:sortKey -eq 'relevance') { $script:sortKey = 'name' }
        $script:searchRoot = ''
        $script:searchRawItems = @()
        $script:crumbHoverIndex = -1
        Refresh-Items
        $script:statusMsg = $status
        return $true
    } catch {
        $script:statusMsg = "Cannot open folder: $($_.Exception.Message)"
        return $false
    }
}

function Clear-SearchIndexCache {
    $script:searchIndexCache = @{}
}

function Get-BreadcrumbItems([string]$path) {
    $list = New-Object System.Collections.ArrayList
    if (-not $path) { return ,$list.ToArray() }
    try {
        $full = [IO.Path]::GetFullPath($path)
        $root = [IO.Path]::GetPathRoot($full)
        if (-not $root) {
            [void]$list.Add([pscustomobject]@{ Label=$full; FullName=$full })
            return ,$list.ToArray()
        }
        $rootLabel = $root.TrimEnd('\','/')
        if (-not $rootLabel) { $rootLabel = $root }
        [void]$list.Add([pscustomobject]@{ Label=$rootLabel; FullName=$root })
        if ($full.Length -gt $root.Length) {
            $rest = $full.Substring($root.Length)
            $current = $root
            foreach ($part in ($rest -split '[\\/]+')) {
                if (-not $part) { continue }
                $current = [IO.Path]::Combine($current, $part)
                [void]$list.Add([pscustomobject]@{ Label=$part; FullName=$current })
            }
        }
    } catch {
        [void]$list.Add([pscustomobject]@{ Label=$path; FullName=$path })
    }
    return ,$list.ToArray()
}

function Get-BreadcrumbIndexForPath([object[]]$crumbs, [string]$path) {
    if (-not $crumbs -or $crumbs.Count -eq 0) { return 0 }
    $want = ([string]$path).TrimEnd('\','/')
    for ($i = $crumbs.Count - 1; $i -ge 0; $i--) {
        $have = ([string]$crumbs[$i].FullName).TrimEnd('\','/')
        if ($have -ieq $want) { return $i }
    }
    return ($crumbs.Count - 1)
}

function Enter-CrumbMode {
    $script:crumbCrumbs = Get-BreadcrumbItems $script:currentPath
    $script:crumbIndex = Get-BreadcrumbIndexForPath $script:crumbCrumbs $script:currentPath
    $script:crumbHoverIndex = -1
    $script:mode = 'crumb'
    $script:hoverIndex = -1
    $script:hoverMenuIndex = -1
    $script:statusMsg = 'Breadcrumb: Left/Right select a segment, Enter opens it, Esc returns.'
}

function Exit-Search([string]$status = 'Search cleared.') {
    $script:searchActive = $false
    $script:searchQuery = ''
    if ($script:sortKey -eq 'relevance') { $script:sortKey = 'name' }
    $script:searchRoot = ''
    $script:searchRawItems = @()
    $script:searchResultsTotal = 0
    $script:selected = 0
    $script:scroll = 0
    $script:sourceItems = Get-DirectoryItems $script:currentPath
    Rebuild-DisplayedItems
    $script:statusMsg = $status
}

function Get-SmartSearchIndex([string]$root, [bool]$force) {
    $key = $root.ToLowerInvariant()
    $staleKeys = @()
    foreach ($cacheKey in @($script:searchIndexCache.Keys)) {
        $entry = $script:searchIndexCache[$cacheKey]
        if ((([DateTime]::UtcNow) - [DateTime]$entry['BuiltAt']).TotalSeconds -ge 300) { $staleKeys += $cacheKey }
    }
    foreach ($staleKey in $staleKeys) { [void]$script:searchIndexCache.Remove($staleKey) }
    if (-not $force -and $script:searchIndexCache.ContainsKey($key)) {
        return @{ Index = $script:searchIndexCache[$key]['Index']; IsNew = $false }
    }
    $idx = [FS.SmartSearch]::BuildIndex($root, 250000)
    $script:searchIndexCache[$key] = @{ Index = $idx; BuiltAt = [DateTime]::UtcNow }
    return @{ Index = $idx; IsNew = $true }
}

function Invoke-SmartSearch([string]$query, [bool]$forceReindex = $false, [bool]$preserveStatus = $false) {
    $q = ([string]$query).Trim()
    if (-not $q) {
        if ($script:searchActive) { Exit-Search 'Search cleared.' }
        else { $script:statusMsg = 'Search cancelled.' }
        return $false
    }
    $root = $script:currentPath
    $wasSearchActive = $script:searchActive
    try {
        $cacheInfo = Get-SmartSearchIndex $root $forceReindex
        $idx = $cacheInfo['Index']
        $res = [FS.SmartSearch]::Query($idx, $q, 5000)
    } catch {
        $script:statusMsg = "Search failed: $($_.Exception.Message)"
        return $false
    }
    $mapped = New-Object System.Collections.ArrayList
    foreach ($e in $res.Entries) {
        if ($e.IsDirectory) {
            $sizeStr = '<DIR>'
            $lengthVal = [long]0
            $extVal = ''
        } else {
            $sizeStr = Format-Size ([long]$e.Length)
            $lengthVal = [long]$e.Length
            $extVal = [string]$e.Extension
        }
        $rel = [string]$e.RelativePath
        [void]$mapped.Add([pscustomobject]@{
            Name = [string]$e.Name
            Display = $(if ($rel) { $rel } else { [string]$e.Name })
            FullName = [string]$e.FullName
            IsDir = [bool]$e.IsDirectory
            IsUp = $false
            Size = $sizeStr
            Modified = $e.Modified
            Length = $lengthVal
            Extension = $extVal
            TypeTag = (Get-FileTypeTag ([string]$e.Name) ([bool]$e.IsDirectory))
            RelativePath = $rel
            Location = ''
        })
    }
    $script:searchActive = $true
    $script:searchRoot = $root
    $script:searchQuery = $q
    $script:lastSearchQuery = $q
    $script:searchRawItems = $mapped.ToArray()
    $script:searchResultsTotal = [int]$res.TotalMatches
    $script:searchIndexTotal = $idx.Entries.Length
    $script:searchIndexMs = [long]$idx.BuildMilliseconds
    $script:searchQueryMs = [long]$res.QueryMilliseconds
    $script:searchIndexNew = [bool]$cacheInfo['IsNew']
    $script:searchIndexTruncated = [bool]$idx.Truncated
    $script:searchResultTruncated = [bool]$res.ResultTruncated
    $script:searchDirErrors = [int]$idx.DirectoryErrors
    if (-not $wasSearchActive -and $script:sortKey -eq 'name' -and $script:sortDir -eq 'asc') { $script:sortKey = 'relevance' }
    $script:selected = 0
    $script:scroll = 0
    Rebuild-DisplayedItems
    $idxLabel = if ($script:searchIndexNew) { 'new' } else { 'cached' }
    $msg = "Search '$q': $($res.TotalMatches) match(es) in $($res.QueryMilliseconds) ms (index: $($script:searchIndexTotal) items, $($script:searchIndexMs) ms, $idxLabel)"
    if ($script:searchResultTruncated) { $msg += ' | showing first 5000 matches' }
    if ($script:searchIndexTruncated) { $msg += ' | index capped at 250000 items' }
    if ($script:searchDirErrors -gt 0) { $msg += " | skipped $($script:searchDirErrors) unreadable folder(s)" }
    if ($script:filterKey -ne 'all') { $shortFilter = Get-FilterShortLabel $script:filterKey; $msg += " | filter '$shortFilter' applied" }
    if (-not $preserveStatus) { $script:statusMsg = $msg }
    return $true
}

function Start-SmartSearch([string]$defaultQuery = '') {
    Begin-Input 'Smart Search in this folder (terms, ext:pdf, type:image, size:>10mb, date:today, -exclude)' $defaultQuery {
        param($text)
        $q = ([string]$text).Trim()
        if (-not $q) {
            if ($script:searchActive) { Exit-Search 'Search cleared.' }
            else { $script:mode = 'browse'; $script:statusMsg = 'Search cancelled.' }
            return
        }
        $script:mode = 'browse'
        [void](Invoke-SmartSearch $q $false)
    } 'browse' 'Search cancelled.'
}

function Get-ViewOptions {
    $dirLabel = if ($script:sortDir -eq 'desc') { 'Descending' } else { 'Ascending' }
    $extLabel = if ($script:customExtFilter) { $script:customExtFilter } else { 'not set' }
    return @(
        [pscustomobject]@{ Kind='sort'; Label=("Sort by: " + (Get-SortLabel $script:sortKey)) }
        [pscustomobject]@{ Kind='direction'; Label=("Direction: " + $dirLabel) }
        [pscustomobject]@{ Kind='filter'; Label=("Filter: " + (Get-FilterLabel $script:filterKey)) }
        [pscustomobject]@{ Kind='extension'; Label=("Custom extension filter: " + $extLabel) }
        [pscustomobject]@{ Kind='reset'; Label='Reset sort & filter' }
        [pscustomobject]@{ Kind='close'; Label='Close' }
    )
}

function Start-ViewOptions([int]$initialIndex = 0) {
    $script:mode = 'view'
    $script:viewIndex = [Math]::Max(0, [Math]::Min(5, $initialIndex))
    $script:viewHoverIndex = -1
    $script:hoverIndex = -1
    $script:hoverMenuIndex = -1
    $script:statusMsg = 'Sort & Filter: Up/Down select, Enter/Left/Right change, Esc closes.'
}

function Invoke-ViewOption([string]$kind, [int]$step = 1, [bool]$activate = $true) {
    switch ($kind) {
        'sort' {
            $keys = if ($script:searchActive) { @('relevance','name','size','type','modified') } else { @('name','size','type','modified') }
            $i = [Array]::IndexOf($keys, $script:sortKey)
            if ($i -lt 0) { $i = 0 }
            $i = (($i + $step) % $keys.Count + $keys.Count) % $keys.Count
            $script:sortKey = $keys[$i]
            Rebuild-DisplayedItems
            $script:statusMsg = "Sorted by $(Get-SortLabel $script:sortKey) ($($script:sortDir))."
        }
        'direction' {
            if ($activate) { if ($script:sortDir -eq 'asc') { $script:sortDir = 'desc' } else { $script:sortDir = 'asc' } }
            elseif ($step -lt 0) { $script:sortDir = 'asc' }
            elseif ($step -gt 0) { $script:sortDir = 'desc' }
            Rebuild-DisplayedItems
            $script:statusMsg = "Sort direction: $($script:sortDir)."
        }
        'filter' {
            $keys = Get-FilterCycleKeys
            $i = [Array]::IndexOf($keys, $script:filterKey)
            if ($i -lt 0) { $i = 0 }
            $i = (($i + $step) % $keys.Count + $keys.Count) % $keys.Count
            $script:filterKey = $keys[$i]
            $script:selected = 0
            $script:scroll = 0
            Rebuild-DisplayedItems
            $script:statusMsg = "Filter: $(Get-FilterLabel $script:filterKey)."
        }
        'extension' {
            if (-not $activate) { $script:statusMsg = 'Press Enter to set a custom extension filter.'; return }
            Begin-Input 'Extensions to show (comma/space separated, e.g. pdf, docx, txt): ' $script:customExtFilter {
                param($text)
                $parsed = New-Object System.Collections.ArrayList
                foreach ($rawPart in (([string]$text) -split '[,;\s]+')) {
                    $ext = ([string]$rawPart).Trim().TrimStart('.','*').ToLowerInvariant()
                    if ($ext -and -not $parsed.Contains($ext)) { [void]$parsed.Add($ext) }
                }
                $script:mode = 'view'
                if ($parsed.Count -eq 0) {
                    $script:statusMsg = 'Extension filter unchanged.'
                    return
                }
                $script:filterExtList = $parsed.ToArray()
                $script:customExtFilter = ($parsed -join ', ')
                $script:filterKey = 'extension'
                $script:selected = 0
                $script:scroll = 0
                Rebuild-DisplayedItems
                $script:statusMsg = "Filter: extensions $($script:customExtFilter)."
            } 'view' 'Extension filter unchanged.'
        }
        'reset' {
            if (-not $activate) { return }
            $script:sortKey = if ($script:searchActive) { 'relevance' } else { 'name' }
            $script:sortDir = 'asc'
            $script:filterKey = 'all'
            $script:customExtFilter = ''
            $script:filterExtList = @()
            $script:selected = 0
            $script:scroll = 0
            Rebuild-DisplayedItems
            $script:statusMsg = 'Sort and filter reset to defaults.'
        }
        'close' {
            if (-not $activate) { return }
            $script:mode = 'browse'
            $script:viewHoverIndex = -1
            $script:statusMsg = 'Closed sort & filter.'
        }
    }
}

function Clamp-Scroll([int]$listHeight) {
    $rows = [Math]::Max(1, $listHeight - 1)
    if ($script:selected -lt $script:scroll) { $script:scroll = $script:selected }
    if ($script:selected -ge ($script:scroll + $rows)) { $script:scroll = $script:selected - $rows + 1 }
    if ($script:scroll -lt 0) { $script:scroll = 0 }
    $maxScroll = [Math]::Max(0, $script:items.Count - $rows)
    if ($script:scroll -gt $maxScroll) { $script:scroll = $maxScroll }
}

function Open-SelectedItem {
    if ($script:items.Count -eq 0) { return }
    $it = $script:items[$script:selected]
    if ($it.IsDir) {
        [void](Navigate-ToPath $it.FullName 'Opened folder.')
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
    $rows = [Math]::Max(1, $listHeight - 1)
    if ($script:destSelected -lt $script:destScroll) { $script:destScroll = $script:destSelected }
    if ($script:destSelected -ge ($script:destScroll + $rows)) { $script:destScroll = $script:destSelected - $rows + 1 }
    if ($script:destScroll -lt 0) { $script:destScroll = 0 }
    $maxScroll = [Math]::Max(0, $script:destItems.Count - $rows)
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
    $attrCrumb  = 0x17
    $script:uiHitRegions = @()

    $isDest = ($script:mode -eq 'dest') -or (($script:mode -eq 'input') -and ($script:inputCancelMode -eq 'dest'))

    # Header
    if ($isDest) {
        $verb = if ($script:destAction -eq 'move') { 'Move' } else { 'Copy' }
        $where = if ($script:destDrives) { 'Drives' } else { $script:destPath }
        $targetName = if ($script:destItem) { [string]$script:destItem.Name } else { '' }
        $hdr = " FileSail v$($script:appVersion)  |  ${verb}: '$targetName'  ->  $where"
    } elseif ($script:searchActive) {
        $hdr = " FileSail v$($script:appVersion)  |  Search '$($script:searchQuery)' in $($script:searchRoot)"
    } else {
        $hdr = " FileSail v$($script:appVersion)  |  $($script:currentPath)"
    }
    $screen.Write(0, 0, $hdr, $attrHeader, $w)

    # Clickable/keyboard breadcrumb row (row 1)
    $screen.Write(0, 1, '', $attrBar, $w)
    if ($isDest) {
        $destCrumbText = if ($script:destDrives) { ' Destination: Drives' } else { " Destination: $($script:destPath)" }
        $screen.Write(0, 1, $destCrumbText, $attrBar, $w)
    } else {
        $bread = Get-BreadcrumbItems $script:currentPath
        $script:crumbCrumbs = $bread
        $prefix = ' Path: '
        $sep = ' > '
        $ellipsis = '...'
        $labels = @()
        foreach ($b in $bread) {
            $lb = [string]$b.Label
            if ($lb.Length -gt 36) { $lb = $lb.Substring(0, 35) + '~' }
            $labels += $lb
        }
        $startIdx = 0
        while ($startIdx -lt ($bread.Count - 1)) {
            $total = $prefix.Length
            if ($startIdx -gt 0) { $total += $ellipsis.Length + $sep.Length }
            for ($bi = $startIdx; $bi -lt $bread.Count; $bi++) {
                $total += $labels[$bi].Length
                if ($bi -lt ($bread.Count - 1)) { $total += $sep.Length }
            }
            if ($total -le $w) { break }
            $startIdx++
        }
        $x = 0
        if ($w -gt 0) { $screen.Write($x, 1, $prefix, $attrBar, $w); $x += $prefix.Length }
        if ($startIdx -gt 0 -and $x -lt $w) {
            $screen.Write($x, 1, ($ellipsis + $sep), $attrBar, [Math]::Max(0, $w - $x))
            $x += $ellipsis.Length + $sep.Length
        }
        for ($bi = $startIdx; $bi -lt $bread.Count; $bi++) {
            if ($x -ge $w) { break }
            $label = $labels[$bi]
            $a = $attrCrumb
            if ($script:mode -eq 'crumb' -and $bi -eq $script:crumbIndex) { $a = $attrSel }
            elseif ($script:crumbHoverIndex -eq $bi) { $a = $attrHover }
            $remaining = [Math]::Max(0, $w - $x)
            if ($remaining -le 0) { break }
            $shownLen = [Math]::Min($label.Length, $remaining)
            if ($label.Length -gt $shownLen) {
                $shownLabel = $label.Substring(0, [Math]::Max(1, $shownLen - 1)) + '~'
            } else {
                $shownLabel = $label
            }
            $screen.Write($x, 1, $shownLabel, $a, [Math]::Max(1, $shownLen))
            if ($shownLen -ge $label.Length) {
                $script:uiHitRegions += [pscustomobject]@{ Kind='crumb'; Index=$bi; X1=$x; X2=($x+$label.Length); Y=1 }
            }
            $x += $label.Length
            if ($bi -lt ($bread.Count - 1)) {
                if (($x + $sep.Length) -le $w) { $screen.Write($x, 1, $sep, $attrBar, ($w - $x)); $x += $sep.Length }
                else { break }
            }
        }
    }

    # File list area
    $listTop = 3
    $footerH = 2
    $menuPaneW = 0
    if ($script:mode -in @('menu','confirm','input','info','view')) { $menuPaneW = [Math]::Min(44, [Math]::Max(28, [int]($w * 0.38))) }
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

    # Column header with active sort indicator
    $sortArrow = if ($script:sortDir -eq 'desc') { 'v' } else { '^' }
    $typeW = 5; $dateW = 16; $sizeW = 12
    $nameW = [Math]::Max(10, $listW - ($typeW + $dateW + $sizeW + 4))
    $typeHdr = 'TYPE'; $nameHdr = 'NAME'; $dateHdr = 'MODIFIED'; $sizeHdr = 'SIZE'
    if (-not $isDest -and $script:sortKey -ne 'relevance') {
        if ($script:sortKey -eq 'type') { $typeHdr += $sortArrow }
        if ($script:sortKey -eq 'name') { $nameHdr += ' ' + $sortArrow }
        if ($script:sortKey -eq 'modified') { $dateHdr += ' ' + $sortArrow }
        if ($script:sortKey -eq 'size') { $sizeHdr = $sortArrow + ' ' + $sizeHdr }
    }
    $typeHdr = $typeHdr.PadRight($typeW)
    if ($typeHdr.Length -gt $typeW) { $typeHdr = $typeHdr.Substring(0, $typeW) }
    if ($nameHdr.Length -gt $nameW) { $nameHdr = $nameHdr.Substring(0, [Math]::Max(1, $nameW - 1)) + '~' }
    $nameHdr = $nameHdr.PadRight($nameW)
    if ($dateHdr.Length -gt $dateW) { $dateHdr = $dateHdr.Substring(0, $dateW) }
    $dateHdr = $dateHdr.PadRight($dateW)
    $sizeHdr = $sizeHdr.PadLeft($sizeW)
    $col = ' ' + $typeHdr + ' ' + $nameHdr + ' ' + $dateHdr + ' ' + $sizeHdr
    $screen.Write(0, $listTop, $col, $attrBar, $listW)

    $rowStart = $listTop + 1
    $visible = [Math]::Max(0, $listH - 1)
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
                    default { $type = if ($it.IsDir) { '[DIR]' } else { '[FIL]' } }
                }
                $name = [string]$it.Name
                $dateStr = if ($it.Modified) { ([DateTime]$it.Modified).ToString('yyyy-MM-dd HH:mm') } else { '' }
            } else {
                if ($it.TypeTag) { $type = [string]$it.TypeTag }
                elseif ($it.IsDir) { $type = '[DIR]' }
                else { $type = '[FIL]' }
                $name = if ($it.Display) { [string]$it.Display } else { [string]$it.Name }
                $dateStr = if ($it.Modified) { ([DateTime]$it.Modified).ToString('yyyy-MM-dd HH:mm') } else { '' }
            }
            if ($name.Length -gt $nameW) { $name = $name.Substring(0, [Math]::Max(1, $nameW - 1)) + '~' }
            $name = $name.PadRight($nameW)
            $sizeStr = [string]$it.Size
            if ($dateStr.Length -gt $dateW) { $dateStr = $dateStr.Substring(0, $dateW) }
            $dateStr = $dateStr.PadRight($dateW)
            if ($sizeStr.Length -gt $sizeW) { $sizeStr = $sizeStr.Substring(0, $sizeW) }
            $sizeStr = $sizeStr.PadLeft($sizeW)
            $line = ' ' + $type.PadRight($typeW) + ' ' + $name + ' ' + $dateStr + ' ' + $sizeStr
            $a = $attrNormal
            if ($it.IsDir -or ($isDest -and $it.Kind -in @('use','type','drives'))) { $a = $attrDir }
            if ($idx -eq $listHover -and $idx -ne $listSelected) { $a = $attrHover }
            if ($idx -eq $listSelected) { $a = $attrSel }
            $screen.Write(0, $y, $line, $a, $listW)
        } else {
            $screen.Write(0, $y, '', $attrNormal, $listW)
        }
    }
    if ($listItems.Count -eq 0 -and $visible -gt 0) {
        if ($isDest) {
            $emptyMsg = ' No folders here.'
        } elseif ($script:searchActive) {
            if ($script:searchRawItems.Count -gt 0) {
                $emptyMsg = ' No results match the current filter. Press V to adjust filters or Esc to clear search.'
            } else {
                $emptyMsg = ' No matches. Press / for a new search, Ctrl+F to edit, Esc to clear search.'
            }
        } elseif ($script:sourceItems.Count -eq 0) {
            $emptyMsg = ' This folder is empty. Press N to create a file or folder.'
        } else {
            $emptyMsg = ' No items match the current filter. Press V to adjust or clear filters.'
        }
        $screen.Write(1, $rowStart, $emptyMsg, $attrNormal, [Math]::Max(0, $listW - 1))
    }

    # Right/bottom pane for menu/info/input/confirm/view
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
        elseif ($script:mode -eq 'view') { $title = ' Sort & Filter ' }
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
        } elseif ($script:mode -eq 'view') {
            $viewOpts = @(Get-ViewOptions)
            if ($script:viewIndex -ge $viewOpts.Count) { $script:viewIndex = $viewOpts.Count - 1 }
            if ($script:viewIndex -lt 0) { $script:viewIndex = 0 }
            $bottomPane = $h - $footerH - 1
            $availRows = [Math]::Max(1, $bottomPane - $py)
            $rowStep = if ($availRows -ge ($viewOpts.Count * 2)) { 2 } else { 1 }
            $maxVisible = if ($rowStep -eq 2) { [Math]::Max(1, [int][Math]::Floor(($availRows + 1) / 2)) } else { $availRows }
            $startView = 0
            if ($script:viewIndex -ge $maxVisible) { $startView = $script:viewIndex - $maxVisible + 1 }
            $endView = [Math]::Min($viewOpts.Count - 1, $startView + $maxVisible - 1)
            for ($vi = $startView; $vi -le $endView; $vi++) {
                if ($py -ge $bottomPane) { break }
                $label = [string]$viewOpts[$vi].Label
                $labelW = [Math]::Max(1, $innerW - 1)
                if ($label.Length -gt $labelW) { $label = $label.Substring(0, [Math]::Max(1, $labelW - 1)) + '~' }
                $a = if ($vi -eq $script:viewIndex -or $vi -eq $script:viewHoverIndex) { $attrMenuSel } else { $attrMenu }
                $screen.Write(($px+2), $py, $label, $a, $innerW)
                $script:uiHitRegions += [pscustomobject]@{ Kind='view'; Index=$vi; X1=($px+2); X2=($px+2+$label.Length); Y=$py }
                $py += $rowStep
            }
        }
    }

    # Context/shortcut bar and status line
    $barY = $h - 2
    $screen.Write(0, $barY, '', $attrBar, $w)
    if ($isDest) {
        if ($script:mode -eq 'input') { $hintText = ' Type a destination path  Enter: confirm  Esc: cancel  Ctrl+V: paste ' }
        else { $hintText = ' Arrows/Mouse: select  Enter: open / choose  U: use this folder  Backspace: up  T: type path  Esc: cancel ' }
        $screen.Write(0, $barY, $hintText, $attrBar, $w)
    } elseif ($script:mode -eq 'crumb') {
        $screen.Write(0, $barY, ' Breadcrumb: Left/Right select segment  Enter: open  Home/End  Esc/B: back ', $attrBar, $w)
    } elseif ($script:mode -eq 'view') {
        $screen.Write(0, $barY, ' Sort & Filter: Up/Down select  Enter/Left/Right change  Esc: close ', $attrBar, $w)
    } elseif ($script:mode -eq 'menu') {
        $screen.Write(0, $barY, ' Actions: Up/Down select  Enter: run  Esc: close ', $attrBar, $w)
    } elseif ($script:mode -eq 'confirm') {
        $screen.Write(0, $barY, ' Confirm: Left/Right select  Enter: OK  Y: yes  N/Esc: no ', $attrBar, $w)
    } elseif ($script:mode -eq 'input') {
        $screen.Write(0, $barY, ' Input: type text  Enter: confirm  Esc: cancel  Ctrl+V: paste  Left/Right/Home/End edit ', $attrBar, $w)
    } elseif ($script:mode -eq 'info') {
        $screen.Write(0, $barY, ' Properties / Info: Enter/Esc/Space: close ', $attrBar, $w)
    } else {
        $bx = 1
        if ($script:sortKey -eq 'relevance') { $sortText = ' Sort: Relevance ' }
        else { $sortText = " Sort: $(Get-SortShortLabel $script:sortKey) $sortArrow " }
        $screen.Write($bx, $barY, $sortText, $attrHeader, [Math]::Max(0, $w - $bx))
        $script:uiHitRegions += [pscustomobject]@{ Kind='viewopen'; Index=0; X1=$bx; X2=($bx+$sortText.Length); Y=$barY }
        $bx += $sortText.Length + 1
        $filterText = " Filter: $(Get-FilterShortLabel $script:filterKey) "
        $screen.Write($bx, $barY, $filterText, $attrHeader, [Math]::Max(0, $w - $bx))
        $script:uiHitRegions += [pscustomobject]@{ Kind='viewopen'; Index=1; X1=$bx; X2=($bx+$filterText.Length); Y=$barY }
        $bx += $filterText.Length + 1
        if ($script:searchActive) {
            $hintText = "| /: New search  Ctrl+F: Edit  Ctrl+R: Rebuild index  B: Path  Esc: Clear search"
        } else {
            $hintText = "| V: Sort/Filter  B: Path  /: Search  M: Menu  Esc: Exit"
        }
        if ($bx -lt $w) { $screen.Write($bx, $barY, $hintText, $attrBar, [Math]::Max(0, $w - $bx)) }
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
        $selName = if ($sel.Display) { [string]$sel.Display } else { [string]$sel.Name }
        $status = (' ' + $selName + '  |  ' + $script:statusMsg)
    }
    $screen.Write(0, ($h-1), $status, $attrStatus, $w)
}

$script:hoverIndex = -1
$script:hoverMenuIndex = -1
$script:uiHitRegions = @()

function Get-ListHit([int]$mx, [int]$my, [int]$w, [int]$h) {
    $listTop = 3; $footerH = 2
    $menuPaneW = 0
    if ($script:mode -in @('menu','confirm','input','info','view')) { $menuPaneW = [Math]::Min(44, [Math]::Max(28, [int]($w * 0.38))) }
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
    $listTop = 3; $footerH = 2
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
        if (-not (Navigate-ToPath $target 'Up one folder.')) { return }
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
                if ($script:mode -eq 'view') {
                    $viewOpts = @(Get-ViewOptions)
                    if ($vk -eq 38) { if ($script:viewIndex -gt 0) { $script:viewIndex-- } }
                    elseif ($vk -eq 40) { if ($script:viewIndex -lt ($viewOpts.Count - 1)) { $script:viewIndex++ } }
                    elseif ($vk -eq 36) { $script:viewIndex = 0 }
                    elseif ($vk -eq 35) { $script:viewIndex = [Math]::Max(0, $viewOpts.Count - 1) }
                    elseif ($vk -eq 27) { $script:mode = 'browse'; $script:viewHoverIndex = -1; $script:statusMsg = 'Closed sort & filter.' }
                    elseif ($vk -eq 13 -or $vk -eq 32) {
                        if ($script:viewIndex -ge 0 -and $script:viewIndex -lt $viewOpts.Count) { Invoke-ViewOption $viewOpts[$script:viewIndex].Kind 1 $true }
                    }
                    elseif ($vk -eq 37) {
                        if ($script:viewIndex -ge 0 -and $script:viewIndex -lt $viewOpts.Count) { Invoke-ViewOption $viewOpts[$script:viewIndex].Kind -1 $false }
                    }
                    elseif ($vk -eq 39) {
                        if ($script:viewIndex -ge 0 -and $script:viewIndex -lt $viewOpts.Count) { Invoke-ViewOption $viewOpts[$script:viewIndex].Kind 1 $false }
                    }
                    continue
                }
                if ($script:mode -eq 'crumb') {
                    $script:crumbCrumbs = Get-BreadcrumbItems $script:currentPath
                    if ($script:crumbIndex -ge $script:crumbCrumbs.Count) { $script:crumbIndex = [Math]::Max(0, $script:crumbCrumbs.Count - 1) }
                    if ($vk -eq 37) { if ($script:crumbIndex -gt 0) { $script:crumbIndex-- } }
                    elseif ($vk -eq 39) { if ($script:crumbIndex -lt ($script:crumbCrumbs.Count - 1)) { $script:crumbIndex++ } }
                    elseif ($vk -eq 36) { $script:crumbIndex = 0 }
                    elseif ($vk -eq 35) { $script:crumbIndex = [Math]::Max(0, $script:crumbCrumbs.Count - 1) }
                    elseif ($vk -eq 27 -or $ch -eq 'b' -or $ch -eq 'B') {
                        $script:mode = 'browse'; $script:crumbHoverIndex = -1; $script:statusMsg = 'Breadcrumb closed.'
                    }
                    elseif (($vk -eq 13 -or $vk -eq 32) -and $script:crumbIndex -ge 0 -and $script:crumbIndex -lt $script:crumbCrumbs.Count) {
                        $targetPath = [string]$script:crumbCrumbs[$script:crumbIndex].FullName
                        [void](Navigate-ToPath $targetPath 'Opened folder.')
                    }
                    elseif ($vk -eq 8) { Go-UpFolder }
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
                # browse / search results mode
                if ($vk -eq 27) {
                    if ($script:searchActive) { Exit-Search 'Search cleared.' } else { $running = $false }
                }
                elseif ($ctrl -and $vk -eq 70) { # Ctrl+F
                    if ($script:searchActive) { Start-SmartSearch $script:lastSearchQuery } else { Start-SmartSearch '' }
                }
                elseif ($ctrl -and $vk -eq 82) { # Ctrl+R
                    if ($script:searchActive) {
                        $refreshQ = if ($script:searchQuery) { $script:searchQuery } else { $script:lastSearchQuery }
                        [void](Invoke-SmartSearch $refreshQ $true)
                    } else { Refresh-Items; $script:statusMsg = 'Folder refreshed.' }
                }
                elseif ($vk -eq 38) { if ($script:selected -gt 0) { $script:selected-- } }
                elseif ($vk -eq 40) { if ($script:selected -lt ($script:items.Count-1)) { $script:selected++ } }
                elseif ($vk -eq 13) { Handle-ActivateSelection }
                elseif ($vk -eq 8) {
                    if ($script:searchActive) { Exit-Search 'Search cleared.' } else { Go-UpFolder }
                }
                elseif ($ch -eq 'n' -or $ch -eq 'N') { Do-CreateNew }
                elseif ($ch -eq 'm' -or $ch -eq 'M') {
                    if ($script:items.Count -gt 0 -and $script:selected -ge 0 -and $script:selected -lt $script:items.Count) { Show-ActionMenu $script:items[$script:selected] }
                }
                elseif ($ch -eq 'c' -or $ch -eq 'C') { Do-CustomCommand }
                elseif ($ch -eq 'v' -or $ch -eq 'V') { Start-ViewOptions }
                elseif ($ch -eq 'b' -or $ch -eq 'B') { Enter-CrumbMode }
                elseif ($ch -eq '/' -or $ch -eq '?') { Start-SmartSearch '' }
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
                $newHoverCrumb = -1
                $newHoverView = -1
                foreach ($hr in $script:uiHitRegions) {
                    if ($hr.Kind -eq 'crumb' -and ($script:mode -eq 'browse' -or $script:mode -eq 'crumb')) {
                        if ($my -eq $hr.Y -and $mx -ge $hr.X1 -and $mx -lt $hr.X2) { $newHoverCrumb = $hr.Index }
                    } elseif ($hr.Kind -eq 'menu' -and $script:mode -eq 'menu') {
                        if ($my -eq $hr.Y -and $mx -ge $hr.X1 -and $mx -lt $hr.X2) { $newHoverMenu = $hr.Index }
                    } elseif ($hr.Kind -eq 'view' -and $script:mode -eq 'view') {
                        if ($my -eq $hr.Y -and $mx -ge $hr.X1 -and $mx -lt $hr.X2) { $newHoverView = $hr.Index }
                    }
                }
                if ($newHoverIndex -ne $script:hoverIndex -or $newHoverMenu -ne $script:hoverMenuIndex -or $newHoverDest -ne $script:destHoverIndex -or $newHoverCrumb -ne $script:crumbHoverIndex -or $newHoverView -ne $script:viewHoverIndex) {
                    $script:hoverIndex = $newHoverIndex
                    $script:hoverMenuIndex = $newHoverMenu
                    $script:destHoverIndex = $newHoverDest
                    $script:crumbHoverIndex = $newHoverCrumb
                    $script:viewHoverIndex = $newHoverView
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
                    } elseif ($script:mode -eq 'view') {
                        $opts = @(Get-ViewOptions)
                        if ($delta -gt 0) { $script:viewIndex = [Math]::Max(0, $script:viewIndex - 1) }
                        else { $script:viewIndex = [Math]::Min([Math]::Max(0, $opts.Count - 1), $script:viewIndex + 1) }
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
                            if ($hr.Kind -eq 'crumb' -and ($script:mode -eq 'browse' -or $script:mode -eq 'crumb')) {
                                if ($hr.Index -ge 0 -and $hr.Index -lt $script:crumbCrumbs.Count) {
                                    $crumbTarget = [string]$script:crumbCrumbs[$hr.Index].FullName
                                    [void](Navigate-ToPath $crumbTarget 'Opened folder.')
                                }
                                $handled=$true; break
                            }
                            if ($hr.Kind -eq 'viewopen' -and $script:mode -eq 'browse') {
                                $startViewIndex = if ($hr.Index -eq 1) { 2 } else { 0 }
                                Start-ViewOptions $startViewIndex
                                $handled=$true; break
                            }
                            if ($hr.Kind -eq 'view' -and $script:mode -eq 'view') {
                                $opts = @(Get-ViewOptions)
                                if ($hr.Index -ge 0 -and $hr.Index -lt $opts.Count) {
                                    $script:viewIndex = $hr.Index
                                    Invoke-ViewOption $opts[$hr.Index].Kind 1 $true
                                }
                                $handled=$true; break
                            }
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
