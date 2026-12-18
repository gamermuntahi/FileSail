using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.IO;
using System.Net;
using System.Net.Cache;
using System.Runtime.InteropServices;
using System.Security.Cryptography;
using System.Security.Principal;
using System.Text;
using System.Text.RegularExpressions;
using System.Threading;
using FileSailBuild;
using Microsoft.Win32;

namespace FileSailInstaller
{
    internal sealed class RemotePackage
    {
        public string Version;
        public byte[] VersionBytes;
        public byte[] BatchBytes;
        public byte[] IconBytes;
        public string VersionSha256;
        public string BatchSha256;
        public string IconSha256;
    }

    internal static class OnlinePackage
    {
        public const string RepositoryUrl = "https://github.com/gamermuntahi/FileSail";
        // Always fetch the assets of the latest published GitHub release. Release
        // assets are immutable per tag and are served over HTTPS; every downloaded
        // file is additionally verified against the release SHA256SUMS.txt file.
        public const string ReleasesLatestBaseUrl = RepositoryUrl + "/releases/latest/download/";
        public const string ChecksumsUrl = ReleasesLatestBaseUrl + "SHA256SUMS.txt";
        public const string VersionUrl = ReleasesLatestBaseUrl + "VERSION";
        public const string BatchUrl = ReleasesLatestBaseUrl + "filesail.bat";
        public const string IconUrl = ReleasesLatestBaseUrl + "logo.ico";

        private const int MaxBatchBytes = 5 * 1024 * 1024;
        private const int MaxIconBytes = 5 * 1024 * 1024;
        private const int MaxVersionBytes = 4096;
        private const int MaxChecksumBytes = 64 * 1024;
        private const int RequestTimeoutMs = 20000;

        private static readonly Regex VersionPattern = new Regex(
            @"^[0-9]+\.[0-9]+\.[0-9]+(?:-[0-9A-Za-z.-]+)?(?:\+[0-9A-Za-z.-]+)?$",
            RegexOptions.CultureInvariant);

        private static readonly Regex ChecksumLinePattern = new Regex(
            @"^([0-9a-fA-F]{64}) [ *]([A-Za-z0-9][A-Za-z0-9._-]{0,127})$",
            RegexOptions.CultureInvariant);

        public static bool IsValidVersion(string version)
        {
            return !string.IsNullOrEmpty(version) && VersionPattern.IsMatch(version);
        }

        public static RemotePackage DownloadLatest(Action<string> log)
        {
            ConfigureTls();

            Log(log, "An internet connection is required. Downloading the latest verified FileSail release from GitHub...");

            byte[] checksumBytes = DownloadBytes(ChecksumsUrl, "SHA256SUMS.txt", MaxChecksumBytes, log);
            string checksumText = DecodeUtf8(checksumBytes, "SHA256SUMS.txt");
            if (checksumText.Length > 0 && checksumText[0] == '\uFEFF')
                checksumText = checksumText.Substring(1);
            Dictionary<string, string> checksums = ParseChecksums(checksumText);

            string expectedVersionHash = RequireChecksum(checksums, "VERSION");
            string expectedBatchHash = RequireChecksum(checksums, "filesail.bat");
            string expectedIconHash = RequireChecksum(checksums, "logo.ico");

            byte[] versionBytes = DownloadBytes(VersionUrl, "VERSION", MaxVersionBytes, log);
            VerifySha256(versionBytes, expectedVersionHash, "VERSION");
            string version = DecodeUtf8(versionBytes, "VERSION").Trim();
            if (version.Length > 0 && version[0] == '\uFEFF')
                version = version.Substring(1).Trim();
            if (!IsValidVersion(version))
            {
                throw new InvalidOperationException(
                    "The VERSION file in the latest GitHub release is not a valid semantic version number (MAJOR.MINOR.PATCH).");
            }

            byte[] batchBytes = DownloadBytes(BatchUrl, "filesail.bat", MaxBatchBytes, log);
            VerifySha256(batchBytes, expectedBatchHash, "filesail.bat");
            string batchText = DecodeUtf8(batchBytes, "filesail.bat");
            if (batchText.IndexOf("@echo off", StringComparison.Ordinal) < 0 ||
                batchText.IndexOf("#POWERSHELL", StringComparison.Ordinal) < 0)
            {
                throw new InvalidOperationException(
                    "The filesail.bat file in the latest GitHub release does not look like a valid FileSail launcher.");
            }
            string embeddedVersion;
            if (!TryGetEmbeddedBatchVersion(batchText, out embeddedVersion))
            {
                throw new InvalidOperationException(
                    "The filesail.bat file in the latest GitHub release has no embedded FileSail version.");
            }
            if (!string.Equals(embeddedVersion, version, StringComparison.Ordinal))
            {
                throw new InvalidOperationException(
                    "The release files are inconsistent: VERSION is '" + version +
                    "' but filesail.bat reports '" + embeddedVersion + "'. Installation cancelled.");
            }

            byte[] iconBytes = DownloadBytes(IconUrl, "logo.ico", MaxIconBytes, log);
            VerifySha256(iconBytes, expectedIconHash, "logo.ico");
            ValidateIcon(iconBytes, "logo.ico");

            RemotePackage package = new RemotePackage();
            package.Version = version;
            package.VersionBytes = versionBytes;
            package.BatchBytes = batchBytes;
            package.IconBytes = iconBytes;
            package.VersionSha256 = expectedVersionHash;
            package.BatchSha256 = expectedBatchHash;
            package.IconSha256 = expectedIconHash;

            Log(log, "SHA-256 checksums verified for VERSION, filesail.bat, and logo.ico.");
            Log(log, "Downloaded verified FileSail " + version + " release files from GitHub.");
            return package;
        }

        internal static Dictionary<string, string> ParseChecksums(string text)
        {
            string normalized = text.Replace("\r\n", "\n").Replace("\r", "\n");
            string[] lines = normalized.Split('\n');
            Dictionary<string, string> checksums = new Dictionary<string, string>(StringComparer.OrdinalIgnoreCase);
            for (int i = 0; i < lines.Length; i++)
            {
                string line = lines[i];
                if (line.Length == 0) continue;
                Match match = ChecksumLinePattern.Match(line);
                if (!match.Success)
                {
                    throw new InvalidOperationException(
                        "The SHA-256 checksum manifest (SHA256SUMS.txt) is malformed at line " + (i + 1) + ".");
                }
                string name = match.Groups[2].Value;
                if (checksums.ContainsKey(name))
                {
                    throw new InvalidOperationException(
                        "The SHA-256 checksum manifest contains duplicate entries for '" + name + "'.");
                }
                checksums.Add(name, match.Groups[1].Value.ToLowerInvariant());
            }
            return checksums;
        }

        internal static string RequireChecksum(Dictionary<string, string> checksums, string name)
        {
            string value;
            if (!checksums.TryGetValue(name, out value))
            {
                throw new InvalidOperationException(
                    "The SHA-256 checksum manifest is missing the required entry for '" + name + "'.");
            }
            return value;
        }

        internal static void VerifySha256(byte[] data, string expectedHex, string label)
        {
            if (data == null) throw new ArgumentNullException("data");
            string actual = ComputeSha256Hex(data);
            if (!string.Equals(actual, expectedHex, StringComparison.OrdinalIgnoreCase))
            {
                throw new InvalidOperationException(
                    "SHA-256 verification failed for " + label + ". Expected " + expectedHex +
                    ", got " + actual + ". Installation cancelled; no files were written.");
            }
        }

        internal static string ComputeSha256Hex(byte[] data)
        {
            using (SHA256 sha = SHA256.Create())
            {
                return BytesToHex(sha.ComputeHash(data));
            }
        }

        internal static string ComputeFileSha256(string path)
        {
            using (SHA256 sha = SHA256.Create())
            using (FileStream stream = new FileStream(path, FileMode.Open, FileAccess.Read, FileShare.Read))
            {
                return BytesToHex(sha.ComputeHash(stream));
            }
        }

        private static string BytesToHex(byte[] bytes)
        {
            StringBuilder builder = new StringBuilder(bytes.Length * 2);
            for (int i = 0; i < bytes.Length; i++)
                builder.Append(bytes[i].ToString("x2"));
            return builder.ToString();
        }

        internal static bool TryGetEmbeddedBatchVersion(string batchText, out string version)
        {
            version = null;
            const string marker = "$script:appVersion = '";
            int markerIndex = batchText.IndexOf(marker, StringComparison.Ordinal);
            if (markerIndex < 0) return false;
            int start = markerIndex + marker.Length;
            int end = batchText.IndexOf('\'', start);
            if (end < 0) return false;
            version = batchText.Substring(start, end - start);
            return version.Length > 0;
        }

        internal static void ValidateIcon(byte[] bytes, string label)
        {
            if (bytes == null || bytes.Length < 6 ||
                bytes[0] != 0 || bytes[1] != 0 || bytes[2] != 1 || bytes[3] != 0)
            {
                throw new InvalidOperationException("The " + label + " file is not a valid Windows icon.");
            }
            int count = bytes[4] | (bytes[5] << 8);
            if (count < 1)
                throw new InvalidOperationException("The " + label + " file contains no icon images.");
            long directoryEnd = 6L + (16L * count);
            if (directoryEnd > bytes.Length)
                throw new InvalidOperationException("The " + label + " icon directory is truncated.");
            for (int i = 0; i < count; i++)
            {
                int entry = 6 + (i * 16);
                long size = ReadUInt32LE(bytes, entry + 8);
                long offset = ReadUInt32LE(bytes, entry + 12);
                if (size <= 0 || offset < directoryEnd || offset + size > bytes.Length)
                {
                    throw new InvalidOperationException(
                        "The " + label + " icon contains an invalid image entry.");
                }
            }
        }

        private static long ReadUInt32LE(byte[] bytes, int offset)
        {
            return (long)bytes[offset] |
                ((long)bytes[offset + 1] << 8) |
                ((long)bytes[offset + 2] << 16) |
                ((long)bytes[offset + 3] << 24);
        }

        private static string DecodeUtf8(byte[] bytes, string label)
        {
            try
            {
                return new UTF8Encoding(false, true).GetString(bytes);
            }
            catch (Exception ex)
            {
                throw new InvalidOperationException("The " + label + " file from GitHub is not valid UTF-8 text.", ex);
            }
        }

        private static void ConfigureTls()
        {
            // GitHub requires TLS 1.2 or newer. .NET Framework 4.0 does not enable it by default.
            try { ServicePointManager.SecurityProtocol = (SecurityProtocolType)3072; }
            catch { }
            try { ServicePointManager.Expect100Continue = false; }
            catch { }
            try { ServicePointManager.CheckCertificateRevocationList = true; }
            catch { }
        }

        private static bool IsAllowedGitHubUri(Uri uri)
        {
            if (uri == null || !uri.IsAbsoluteUri) return false;
            if (!string.Equals(uri.Scheme, Uri.UriSchemeHttps, StringComparison.OrdinalIgnoreCase)) return false;
            if (string.Equals(uri.Host, "github.com", StringComparison.OrdinalIgnoreCase)) return true;
            return uri.Host.EndsWith(".githubusercontent.com", StringComparison.OrdinalIgnoreCase) &&
                   uri.Host.Length > ".githubusercontent.com".Length;
        }

        private static byte[] DownloadBytes(string url, string label, int maxBytes, Action<string> log)
        {
            Uri requestUri = new Uri(url, UriKind.Absolute);
            if (!IsAllowedGitHubUri(requestUri))
                throw new InvalidOperationException("Refusing to download from an untrusted URL: " + url);

            Exception lastError = null;
            bool notFound = false;
            for (int attempt = 1; attempt <= 2; attempt++)
            {
                try
                {
                    Log(log, "Downloading " + label + " from the latest GitHub release...");
                    HttpWebRequest request = (HttpWebRequest)WebRequest.Create(requestUri);
                    request.Method = "GET";
                    request.Timeout = RequestTimeoutMs;
                    request.ReadWriteTimeout = RequestTimeoutMs;
                    request.UserAgent = "FileSailInstaller/" + BuildInfo.Version + " (+" + RepositoryUrl + ")";
                    request.Accept = "*/*";
                    request.AllowAutoRedirect = true;
                    request.MaximumAutomaticRedirections = 5;
                    request.UseDefaultCredentials = false;
                    request.PreAuthenticate = false;
                    request.CookieContainer = null;
                    request.CachePolicy = new RequestCachePolicy(RequestCacheLevel.NoCacheNoStore);

                    using (HttpWebResponse response = (HttpWebResponse)request.GetResponse())
                    {
                        if (!IsAllowedGitHubUri(response.ResponseUri))
                        {
                            throw new InvalidOperationException(
                                "Download of " + label + " was redirected to an untrusted host: " +
                                (response.ResponseUri != null ? response.ResponseUri.AbsoluteUri : "(unknown)"));
                        }
                        if (response.StatusCode != HttpStatusCode.OK)
                        {
                            throw new WebException("GitHub returned HTTP " + (int)response.StatusCode +
                                " (" + response.StatusDescription + ").");
                        }
                        if (response.ContentLength > maxBytes)
                        {
                            throw new InvalidOperationException(label + " is larger than the expected size limit.");
                        }

                        using (Stream stream = response.GetResponseStream())
                        using (MemoryStream memory = new MemoryStream())
                        {
                            if (stream == null)
                                throw new InvalidOperationException("GitHub returned an empty response for " + label + ".");
                            byte[] buffer = new byte[8192];
                            int total = 0;
                            int read;
                            while ((read = stream.Read(buffer, 0, buffer.Length)) > 0)
                            {
                                total += read;
                                if (total > maxBytes)
                                    throw new InvalidOperationException(label + " is larger than the expected size limit.");
                                memory.Write(buffer, 0, read);
                            }
                            byte[] data = memory.ToArray();
                            if (data.Length == 0)
                                throw new InvalidOperationException("GitHub returned an empty file for " + label + ".");
                            return data;
                        }
                    }
                }
                catch (Exception ex)
                {
                    lastError = ex;
                    WebException webError = ex as WebException;
                    HttpWebResponse errorResponse = webError != null ? webError.Response as HttpWebResponse : null;
                    if (errorResponse != null && errorResponse.StatusCode == HttpStatusCode.NotFound)
                    {
                        notFound = true;
                        break;
                    }
                    if (attempt < 2)
                    {
                        Log(log, "Download failed for " + label + "; retrying...");
                        Thread.Sleep(750);
                    }
                }
            }

            string detail = lastError != null ? lastError.Message : "Unknown network error.";
            string hint = notFound
                ? " The latest GitHub release does not contain this asset yet; verify that all release assets were published."
                : "";
            throw new InvalidOperationException(
                "An internet connection is required to install FileSail. Could not download " +
                label + " from " + url + ". Check your connection, proxy, or firewall and try again." +
                hint + " Details: " + detail,
                lastError);
        }

        private static void Log(Action<string> log, string message)
        {
            if (log != null) log(message);
        }
    }

    internal static class Engine
    {
        private const string Product = "FileSail";
        private const string ShortName = "FileSail";
        private const string BatName = "filesail.bat";
        private const string IconName = "logo.ico";
        private const string AssetsFolderName = "assets";
        private const string VersionFileName = "VERSION";
        private const string ShortcutName = "FileSail.lnk";
        private const string RegPath = @"Software\FileSail";
        private const int MaxBackupFileBytes = 5 * 1024 * 1024;

        private static readonly Regex VersionPattern = new Regex(
            @"^[0-9]+\.[0-9]+\.[0-9]+(?:-[0-9A-Za-z.-]+)?(?:\+[0-9A-Za-z.-]+)?$",
            RegexOptions.CultureInvariant);

        public static bool IsAdmin()
        {
            WindowsIdentity id = WindowsIdentity.GetCurrent();
            WindowsPrincipal principal = new WindowsPrincipal(id);
            return principal.IsInRole(WindowsBuiltInRole.Administrator);
        }

        public static string DefaultDir(EnvironmentVariableTarget scope)
        {
            if (scope == EnvironmentVariableTarget.Machine)
                return Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.ProgramFiles), ShortName);
            return Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), ShortName);
        }

        public static string Install(string dir, EnvironmentVariableTarget scope, bool addPath, bool shortcut, Action<string> log)
        {
            if (scope != EnvironmentVariableTarget.User && scope != EnvironmentVariableTarget.Machine)
                throw new ArgumentException("Unsupported installation scope.");
            bool machine = (scope == EnvironmentVariableTarget.Machine);
            if (machine && !IsAdmin())
            {
                throw new InvalidOperationException(
                    "All-users installation requires administrator rights. Right-click the EXE and choose 'Run as administrator', or use the current-user option.");
            }

            string fullDir = NormalizeDir(dir, "installation folder");
            if (IsCriticalRoot(fullDir))
                throw new InvalidOperationException("Refusing to install into a protected system or profile root folder: " + fullDir);
            if (File.Exists(fullDir))
                throw new InvalidOperationException("The installation path is a file, not a folder: " + fullDir);

            Log(log, "FileSail Installer " + BuildInfo.Version);
            Log(log, "Official repository: " + OnlinePackage.RepositoryUrl);

            // Download and verify everything before touching the installation folder.
            RemotePackage package = OnlinePackage.DownloadLatest(log);
            return InstallVerifiedPackage(fullDir, scope, addPath, shortcut, package, log);
        }

        internal static string InstallVerifiedPackage(string fullDir, EnvironmentVariableTarget scope,
            bool addPath, bool shortcut, RemotePackage package, Action<string> log)
        {
            bool machine = (scope == EnvironmentVariableTarget.Machine);
            Log(log, "Installing FileSail " + package.Version + " to: " + fullDir);
            string batPath = Path.Combine(fullDir, BatName);
            string assetsDir = Path.Combine(fullDir, AssetsFolderName);
            string iconPath = Path.Combine(assetsDir, IconName);
            string versionPath = Path.Combine(fullDir, VersionFileName);

            if (Directory.Exists(batPath) || Directory.Exists(versionPath))
                throw new InvalidOperationException("A target installation file path is a folder: " + fullDir);
            if (File.Exists(assetsDir) || Directory.Exists(iconPath))
                throw new InvalidOperationException("The assets path in the installation folder is not usable: " + assetsDir);

            Dictionary<string, byte[]> backups = new Dictionary<string, byte[]>(StringComparer.OrdinalIgnoreCase);
            if (File.Exists(batPath)) backups[batPath] = ReadAllBytesLimited(batPath, "existing filesail.bat");
            if (File.Exists(iconPath)) backups[iconPath] = ReadAllBytesLimited(iconPath, "existing assets\\logo.ico");
            if (File.Exists(versionPath)) backups[versionPath] = ReadAllBytesLimited(versionPath, "existing VERSION");

            bool createdRoot = false;
            bool createdAssets = false;
            string linkPath = null;
            bool linkCreated = false;
            string oldPath = null;
            bool pathChanged = false;
            string[] targets = new string[] { batPath, iconPath, versionPath };
            byte[] shortcutBackup = null;
            bool shortcutExisted = false;
            RegistrationSnapshot registrationBackup = CaptureRegistration(machine);
            bool registrationWritten = false;

            try
            {
                if (!Directory.Exists(fullDir))
                {
                    Directory.CreateDirectory(fullDir);
                    createdRoot = true;
                }
                if (!Directory.Exists(assetsDir))
                {
                    Directory.CreateDirectory(assetsDir);
                    createdAssets = true;
                }

                WriteFileVerified(batPath, package.BatchBytes, package.BatchSha256, "filesail.bat");
                Log(log, "Installed: " + batPath);
                WriteFileVerified(iconPath, package.IconBytes, package.IconSha256, "assets\\logo.ico");
                Log(log, "Installed: " + iconPath);
                WriteFileVerified(versionPath, package.VersionBytes, package.VersionSha256, "VERSION");
                Log(log, "Installed: " + versionPath);
                Log(log, "Installed files match the published SHA-256 checksums.");

                if (shortcut)
                {
                    try
                    {
                        linkPath = ShortcutPath(machine);
                        if (File.Exists(linkPath))
                        {
                            shortcutBackup = ReadAllBytesLimited(linkPath, "existing Desktop shortcut");
                            shortcutExisted = true;
                        }
                        CreateShortcut(batPath, fullDir, linkPath, iconPath);
                        linkCreated = true;
                        Log(log, "Desktop shortcut created: " + linkPath);
                    }
                    catch (Exception ex)
                    {
                        Log(log, "Warning: could not create Desktop shortcut: " + ex.Message);
                        if (shortcutBackup != null && !string.IsNullOrEmpty(linkPath))
                        {
                            try { WriteFileAtomic(linkPath, shortcutBackup); }
                            catch { }
                        }
                        linkPath = null;
                        linkCreated = false;
                    }
                }
                else Log(log, "Desktop shortcut skipped.");

                if (addPath)
                {
                    oldPath = AddToPath(fullDir, scope);
                    pathChanged = oldPath != null;
                    if (pathChanged) Log(log, "Added to PATH (" + scope + ").");
                    else Log(log, "PATH already contains the installation folder.");
                }
                else Log(log, "PATH update skipped.");

                registrationWritten = true;
                WriteRegistration(machine, fullDir, batPath, iconPath, package, linkPath);
                Log(log, "Installation complete (FileSail " + package.Version + ").");
                return package.Version;
            }
            catch (Exception ex)
            {
                bool rollbackOk = true;
                Log(log, "Installation failed. Rolling back changes...");

                if (registrationWritten)
                {
                    if (!RestoreRegistration(machine, registrationBackup)) rollbackOk = false;
                }
                if (linkCreated && !string.IsNullOrEmpty(linkPath))
                {
                    try
                    {
                        if (shortcutExisted && shortcutBackup != null)
                            WriteFileAtomic(linkPath, shortcutBackup);
                        else if (File.Exists(linkPath)) File.Delete(linkPath);
                    }
                    catch { rollbackOk = false; }
                }
                if (pathChanged)
                {
                    if (!RestorePath(oldPath, scope)) rollbackOk = false;
                }
                for (int i = targets.Length - 1; i >= 0; i--)
                {
                    string target = targets[i];
                    try
                    {
                        if (backups.ContainsKey(target)) WriteFileAtomic(target, backups[target]);
                        else if (File.Exists(target)) File.Delete(target);
                    }
                    catch { rollbackOk = false; }
                }
                try
                {
                    if (createdAssets && Directory.Exists(assetsDir) && IsDirectoryEmpty(assetsDir))
                        Directory.Delete(assetsDir, false);
                }
                catch { rollbackOk = false; }
                try
                {
                    if (createdRoot && Directory.Exists(fullDir) && IsDirectoryEmpty(fullDir))
                        Directory.Delete(fullDir, false);
                }
                catch { rollbackOk = false; }

                string suffix = rollbackOk
                    ? " All changes were rolled back."
                    : " Some changes may not have been rolled back; review the installation folder, PATH, shortcut, and registry settings.";
                throw new InvalidOperationException("Installation failed: " + ex.Message + suffix, ex);
            }
        }

        public static string Uninstall(Action<string> log)
        {
            return Uninstall(null, log);
        }

        public static string Uninstall(EnvironmentVariableTarget? requestedScope, Action<string> log)
        {
            bool machine;
            if (requestedScope.HasValue)
            {
                if (requestedScope.Value != EnvironmentVariableTarget.User &&
                    requestedScope.Value != EnvironmentVariableTarget.Machine)
                {
                    throw new ArgumentException("Unsupported uninstallation scope.");
                }
                machine = (requestedScope.Value == EnvironmentVariableTarget.Machine);
                if (!RegistrationExists(machine))
                {
                    Log(log, "No installation was found for the requested scope.");
                    return null;
                }
            }
            else if (RegistrationExists(false))
            {
                machine = false;
            }
            else if (RegistrationExists(true))
            {
                machine = true;
            }
            else
            {
                Log(log, "No installation was found on this PC.");
                return null;
            }

            if (machine && !IsAdmin())
            {
                throw new InvalidOperationException(
                    "This is an all-users installation. Uninstalling it requires administrator rights. Right-click the installer and choose 'Run as administrator'.");
            }

            RegistryKey root = machine ? Registry.LocalMachine : Registry.CurrentUser;
            string dir = null;
            string linkPath = null;
            string batHash = null;
            string iconHash = null;
            string versionHash = null;
            string installedVersion = null;
            using (RegistryKey key = root.OpenSubKey(RegPath))
            {
                if (key == null)
                {
                    Log(log, "No installation was found on this PC.");
                    return null;
                }
                dir = key.GetValue("InstallDir") as string;
                linkPath = key.GetValue("Shortcut") as string;
                batHash = key.GetValue("BatSha256") as string;
                iconHash = key.GetValue("IconSha256") as string;
                versionHash = key.GetValue("VersionSha256") as string;
                installedVersion = key.GetValue("Version") as string;
            }

            if (string.IsNullOrWhiteSpace(dir))
            {
                Log(log, "No installation was found on this PC.");
                return null;
            }

            string fullDir = NormalizeDir(dir, "recorded installation folder");
            if (IsCriticalRoot(fullDir))
                throw new InvalidOperationException("Refusing to uninstall from a protected system or profile root folder: " + fullDir);

            Log(log, "Uninstalling FileSail" +
                (string.IsNullOrEmpty(installedVersion) ? "" : " " + installedVersion) +
                " from: " + fullDir);

            if (Directory.Exists(fullDir))
            {
                string assetsDir = Path.Combine(fullDir, AssetsFolderName);
                RemoveOwnedFile(Path.Combine(fullDir, BatName), batHash, "filesail.bat", log);
                RemoveOwnedFile(Path.Combine(assetsDir, IconName), iconHash, "assets\\logo.ico", log);
                RemoveOwnedFile(Path.Combine(fullDir, VersionFileName), versionHash, "VERSION", log);

                try
                {
                    if (Directory.Exists(assetsDir) && IsDirectoryEmpty(assetsDir))
                    {
                        Directory.Delete(assetsDir, false);
                        Log(log, "Removed empty assets folder.");
                    }
                }
                catch (Exception ex) { Log(log, "Warning: could not remove assets folder: " + ex.Message); }

                try
                {
                    if (Directory.Exists(fullDir) && IsDirectoryEmpty(fullDir))
                    {
                        Directory.Delete(fullDir, false);
                        Log(log, "Install folder removed.");
                    }
                    else if (Directory.Exists(fullDir))
                    {
                        Log(log, "Installation folder kept because it is not empty: " + fullDir);
                    }
                }
                catch (Exception ex) { Log(log, "Warning: could not remove install folder: " + ex.Message); }
            }
            else
            {
                Log(log, "Installation folder was not found: " + fullDir);
            }

            EnvironmentVariableTarget removalScope = machine ? EnvironmentVariableTarget.Machine : EnvironmentVariableTarget.User;
            RemoveFromPath(fullDir, removalScope, log);
            if (machine)
                RemoveFromPath(fullDir, EnvironmentVariableTarget.User, log);
            Log(log, "PATH entries removed.");

            if (!string.IsNullOrEmpty(linkPath))
            {
                if (IsSafeShortcutPath(linkPath))
                {
                    if (File.Exists(linkPath))
                    {
                        try { File.Delete(linkPath); Log(log, "Desktop shortcut removed."); }
                        catch (Exception ex) { Log(log, "Warning: could not remove Desktop shortcut: " + ex.Message); }
                    }
                }
                else
                {
                    Log(log, "Warning: skipped shortcut path outside the Desktop folder: " + linkPath);
                }
            }

            try { root.DeleteSubKeyTree(RegPath, false); }
            catch (Exception ex) { Log(log, "Warning: could not remove registry settings: " + ex.Message); }

            Log(log, "Uninstall complete.");
            return fullDir;
        }

        public static void LaunchInstalled(string dir)
        {
            string bat = Path.Combine(dir, BatName);
            if (!File.Exists(bat)) return;
            string cmd = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.System), "cmd.exe");
            ProcessStartInfo psi = new ProcessStartInfo(cmd, "/k \"\"" + bat + "\"\"");
            psi.WorkingDirectory = dir;
            psi.UseShellExecute = false;
            Process.Start(psi);
        }

        public static string AddToPath(string dir, EnvironmentVariableTarget target)
        {
            string current = Environment.GetEnvironmentVariable("Path", target) ?? "";
            string[] parts = current.Split(';');
            foreach (string part in parts)
            {
                if (string.Equals(part.Trim(), dir, StringComparison.OrdinalIgnoreCase)) return null;
            }
            string separator = (current.Length == 0 || current.EndsWith(";")) ? "" : ";";
            Environment.SetEnvironmentVariable("Path", current + separator + dir, target);
            return current;
        }

        public static bool RestorePath(string oldPath, EnvironmentVariableTarget target)
        {
            try
            {
                Environment.SetEnvironmentVariable("Path", oldPath, target);
                return true;
            }
            catch
            {
                return false;
            }
        }

        public static void RemoveFromPath(string dir, EnvironmentVariableTarget target, Action<string> log)
        {
            try
            {
                string current = Environment.GetEnvironmentVariable("Path", target) ?? "";
                string[] parts = current.Split(';');
                List<string> kept = new List<string>();
                foreach (string part in parts)
                {
                    if (!string.Equals(part.Trim(), dir, StringComparison.OrdinalIgnoreCase)) kept.Add(part);
                }
                string updated = string.Join(";", kept.ToArray());
                if (!string.Equals(updated, current, StringComparison.Ordinal))
                    Environment.SetEnvironmentVariable("Path", updated, target);
            }
            catch (Exception ex)
            {
                Log(log, "Warning: could not update " + target + " PATH: " + ex.Message);
            }
        }

        public static string GetFileSha256(string path)
        {
            return OnlinePackage.ComputeFileSha256(path);
        }

        private sealed class RegistrationSnapshot
        {
            public bool Exists;
            public Dictionary<string, KeyValuePair<object, RegistryValueKind>> Values =
                new Dictionary<string, KeyValuePair<object, RegistryValueKind>>(StringComparer.OrdinalIgnoreCase);
        }

        private static RegistrationSnapshot CaptureRegistration(bool machine)
        {
            RegistrationSnapshot snapshot = new RegistrationSnapshot();
            RegistryKey root = machine ? Registry.LocalMachine : Registry.CurrentUser;
            using (RegistryKey key = root.OpenSubKey(RegPath))
            {
                if (key == null) return snapshot;
                snapshot.Exists = true;
                foreach (string name in key.GetValueNames())
                {
                    object value = key.GetValue(name, null, RegistryValueOptions.DoNotExpandEnvironmentNames);
                    RegistryValueKind kind = key.GetValueKind(name);
                    snapshot.Values[name] = new KeyValuePair<object, RegistryValueKind>(value, kind);
                }
            }
            return snapshot;
        }

        private static bool RestoreRegistration(bool machine, RegistrationSnapshot snapshot)
        {
            try
            {
                RegistryKey root = machine ? Registry.LocalMachine : Registry.CurrentUser;
                root.DeleteSubKeyTree(RegPath, false);
                if (snapshot != null && snapshot.Exists)
                {
                    using (RegistryKey key = root.CreateSubKey(RegPath))
                    {
                        if (key == null) return false;
                        foreach (KeyValuePair<string, KeyValuePair<object, RegistryValueKind>> item in snapshot.Values)
                        {
                            if (item.Value.Key == null)
                                key.SetValue(item.Key, "", item.Value.Value);
                            else
                                key.SetValue(item.Key, item.Value.Key, item.Value.Value);
                        }
                    }
                }
                return true;
            }
            catch
            {
                return false;
            }
        }

        private static void WriteRegistration(bool machine, string fullDir, string batPath, string iconPath,
            RemotePackage package, string linkPath)
        {
            RegistryKey root = machine ? Registry.LocalMachine : Registry.CurrentUser;
            using (RegistryKey key = root.CreateSubKey(RegPath))
            {
                if (key == null)
                    throw new InvalidOperationException("Could not create the FileSail registry settings.");
                key.SetValue("InstallDir", fullDir, RegistryValueKind.String);
                key.SetValue("Scope", machine ? "Machine" : "User", RegistryValueKind.String);
                key.SetValue("BatPath", batPath, RegistryValueKind.String);
                key.SetValue("Version", package.Version, RegistryValueKind.String);
                key.SetValue("InstallerVersion", BuildInfo.Version, RegistryValueKind.String);
                key.SetValue("DownloadSource", OnlinePackage.RepositoryUrl, RegistryValueKind.String);
                key.SetValue("ReleaseSource", OnlinePackage.ReleasesLatestBaseUrl, RegistryValueKind.String);
                key.SetValue("ChecksumSource", OnlinePackage.ChecksumsUrl, RegistryValueKind.String);
                key.SetValue("BatSha256", package.BatchSha256, RegistryValueKind.String);
                key.SetValue("IconSha256", package.IconSha256, RegistryValueKind.String);
                key.SetValue("VersionSha256", package.VersionSha256, RegistryValueKind.String);
                key.SetValue("IconPath", iconPath, RegistryValueKind.String);
                if (!string.IsNullOrEmpty(linkPath)) key.SetValue("Shortcut", linkPath, RegistryValueKind.String);
                else key.DeleteValue("Shortcut", false);
            }
        }

        private static bool RegistrationExists(bool machine)
        {
            RegistryKey root = machine ? Registry.LocalMachine : Registry.CurrentUser;
            using (RegistryKey key = root.OpenSubKey(RegPath))
                return key != null;
        }

        private static void RemoveOwnedFile(string path, string expectedHash, string label, Action<string> log)
        {
            if (!File.Exists(path)) return;
            if (string.IsNullOrEmpty(expectedHash))
            {
                if (!LooksLikeOwnedLegacyFile(path, label))
                {
                    Log(log, "Skipped modified or unrelated file: " + path);
                    return;
                }
            }
            else
            {
                string actual;
                try { actual = GetFileSha256(path); }
                catch (Exception ex)
                {
                    Log(log, "Warning: could not verify " + label + " before removal: " + ex.Message);
                    return;
                }
                if (!string.Equals(actual, expectedHash, StringComparison.OrdinalIgnoreCase))
                {
                    Log(log, "Skipped modified file (SHA-256 mismatch): " + path);
                    return;
                }
            }

            try
            {
                File.Delete(path);
                Log(log, "Removed: " + path);
            }
            catch (Exception ex)
            {
                Log(log, "Warning: could not remove " + path + ": " + ex.Message);
            }
        }

        private static bool LooksLikeOwnedLegacyFile(string path, string label)
        {
            try
            {
                if (string.Equals(label, "filesail.bat", StringComparison.OrdinalIgnoreCase))
                {
                    if (new FileInfo(path).Length > MaxBackupFileBytes) return false;
                    string text = File.ReadAllText(path, Encoding.UTF8);
                    string embedded;
                    return text.IndexOf("@echo off", StringComparison.Ordinal) >= 0 &&
                           text.IndexOf("#POWERSHELL", StringComparison.Ordinal) >= 0 &&
                           OnlinePackage.TryGetEmbeddedBatchVersion(text, out embedded);
                }
                if (string.Equals(label, "VERSION", StringComparison.OrdinalIgnoreCase))
                {
                    if (new FileInfo(path).Length > 4096) return false;
                    string text = File.ReadAllText(path, Encoding.UTF8).Trim();
                    return VersionPattern.IsMatch(text);
                }
                if (string.Equals(label, "assets\\logo.ico", StringComparison.OrdinalIgnoreCase))
                {
                    if (new FileInfo(path).Length > MaxBackupFileBytes) return false;
                    OnlinePackage.ValidateIcon(File.ReadAllBytes(path), "logo.ico");
                    return true;
                }
            }
            catch { }
            return false;
        }

        private static string NormalizeDir(string dir, string description)
        {
            if (string.IsNullOrWhiteSpace(dir)) throw new ArgumentException("The " + description + " is empty.");
            string full;
            try { full = Path.GetFullPath(dir.Trim().Trim('"')); }
            catch (Exception ex) { throw new ArgumentException("The " + description + " is not a valid path: " + dir, ex); }
            string root = Path.GetPathRoot(full);
            string trimmedRoot = root != null ? root.TrimEnd(Path.DirectorySeparatorChar, Path.AltDirectorySeparatorChar) : "";
            string trimmedFull = full.TrimEnd(Path.DirectorySeparatorChar, Path.AltDirectorySeparatorChar);
            if (trimmedFull.Length == 0 || string.Equals(trimmedFull, trimmedRoot, StringComparison.OrdinalIgnoreCase))
                throw new ArgumentException("Drive or share roots cannot be used as the FileSail installation folder.");
            return trimmedFull;
        }

        private static bool IsCriticalRoot(string fullDir)
        {
            List<string> critical = new List<string>();
            AddCritical(critical, Environment.GetFolderPath(Environment.SpecialFolder.Windows));
            AddCritical(critical, Environment.GetFolderPath(Environment.SpecialFolder.System));
            AddCritical(critical, Environment.GetFolderPath(Environment.SpecialFolder.SystemX86));
            AddCritical(critical, Environment.GetFolderPath(Environment.SpecialFolder.ProgramFiles));
            AddCritical(critical, Environment.GetFolderPath(Environment.SpecialFolder.ProgramFilesX86));
            AddCritical(critical, Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData));
            AddCritical(critical, Environment.GetFolderPath(Environment.SpecialFolder.ApplicationData));
            AddCritical(critical, Environment.GetFolderPath(Environment.SpecialFolder.UserProfile));
            AddCritical(critical, Environment.GetFolderPath(Environment.SpecialFolder.DesktopDirectory));
            AddCritical(critical, Environment.GetFolderPath(Environment.SpecialFolder.CommonDesktopDirectory));
            foreach (string path in critical)
            {
                if (string.Equals(fullDir.TrimEnd(Path.DirectorySeparatorChar), path, StringComparison.OrdinalIgnoreCase))
                    return true;
            }
            return false;
        }

        private static void AddCritical(List<string> list, string path)
        {
            if (string.IsNullOrEmpty(path)) return;
            try
            {
                string full = Path.GetFullPath(path).TrimEnd(Path.DirectorySeparatorChar, Path.AltDirectorySeparatorChar);
                if (full.Length > 0 && !list.Contains(full)) list.Add(full);
            }
            catch { }
        }

        private static byte[] ReadAllBytesLimited(string path, string label)
        {
            FileInfo info = new FileInfo(path);
            if (info.Length > MaxBackupFileBytes)
                throw new IOException("Existing file is too large to back up: " + label);
            return File.ReadAllBytes(path);
        }

        private static void WriteFileVerified(string path, byte[] bytes, string expectedSha256, string label)
        {
            WriteFileAtomic(path, bytes);
            string actual = GetFileSha256(path);
            if (!string.Equals(actual, expectedSha256, StringComparison.OrdinalIgnoreCase))
                throw new IOException("SHA-256 verification failed after writing " + label + ".");
        }

        private static void WriteFileAtomic(string path, byte[] bytes)
        {
            string directory = Path.GetDirectoryName(path);
            string temp = Path.Combine(directory, "." + Path.GetFileName(path) + "." +
                Guid.NewGuid().ToString("N") + ".tmp");
            try
            {
                using (FileStream stream = new FileStream(temp, FileMode.CreateNew, FileAccess.Write, FileShare.None))
                {
                    stream.Write(bytes, 0, bytes.Length);
                    stream.Flush(true);
                }
                if (File.Exists(path))
                {
                    try { File.Replace(temp, path, null); }
                    catch
                    {
                        File.Delete(path);
                        File.Move(temp, path);
                    }
                }
                else
                {
                    File.Move(temp, path);
                }
            }
            finally
            {
                if (File.Exists(temp))
                {
                    try { File.Delete(temp); }
                    catch { }
                }
            }
        }

        private static bool IsDirectoryEmpty(string path)
        {
            using (IEnumerator<string> entries = Directory.EnumerateFileSystemEntries(path).GetEnumerator())
                return !entries.MoveNext();
        }

        private static string ShortcutPath(bool machine)
        {
            string desktop = Environment.GetFolderPath(machine
                ? Environment.SpecialFolder.CommonDesktopDirectory
                : Environment.SpecialFolder.DesktopDirectory);
            if (string.IsNullOrEmpty(desktop))
                throw new InvalidOperationException("The Desktop folder is not available.");
            return Path.Combine(desktop, ShortcutName);
        }

        private static bool IsSafeShortcutPath(string linkPath)
        {
            try
            {
                string full = Path.GetFullPath(linkPath);
                if (!string.Equals(Path.GetFileName(full), ShortcutName, StringComparison.OrdinalIgnoreCase))
                    return false;
                string parent = Path.GetDirectoryName(full);
                string desktop = Environment.GetFolderPath(Environment.SpecialFolder.DesktopDirectory);
                string common = Environment.GetFolderPath(Environment.SpecialFolder.CommonDesktopDirectory);
                if (!string.IsNullOrEmpty(desktop) &&
                    string.Equals(parent, Path.GetFullPath(desktop).TrimEnd(Path.DirectorySeparatorChar), StringComparison.OrdinalIgnoreCase))
                    return true;
                if (!string.IsNullOrEmpty(common) &&
                    string.Equals(parent, Path.GetFullPath(common).TrimEnd(Path.DirectorySeparatorChar), StringComparison.OrdinalIgnoreCase))
                    return true;
                return false;
            }
            catch { return false; }
        }

        private static void CreateShortcut(string batPath, string workDir, string linkPath, string iconPath)
        {
            string cmdPath = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.System), "cmd.exe");
            string directory = Path.GetDirectoryName(linkPath);
            string temp = Path.Combine(directory, "." + Path.GetFileName(linkPath) + "." +
                Guid.NewGuid().ToString("N") + ".tmp");
            IShellLinkW link = (IShellLinkW)new ShellLink();
            try
            {
                link.SetPath(cmdPath);
                link.SetArguments("/k \"\"" + batPath + "\"\"");
                link.SetWorkingDirectory(workDir);
                link.SetDescription(Product + " - Terminal File Manager");
                if (!string.IsNullOrEmpty(iconPath))
                    link.SetIconLocation(iconPath, 0);
                ((IPersistFile)link).Save(temp, false);
                if (!File.Exists(temp))
                    throw new IOException("The Desktop shortcut was not created.");
                if (File.Exists(linkPath))
                {
                    try { File.Replace(temp, linkPath, null); }
                    catch
                    {
                        File.Delete(linkPath);
                        File.Move(temp, linkPath);
                    }
                }
                else
                {
                    File.Move(temp, linkPath);
                }
            }
            finally
            {
                try { Marshal.FinalReleaseComObject(link); }
                catch { }
                if (File.Exists(temp))
                {
                    try { File.Delete(temp); }
                    catch { }
                }
            }
        }

        private static void Log(Action<string> log, string message)
        {
            if (log != null) log(message);
        }

        [ComImport]
        [Guid("00021401-0000-0000-C000-000000000046")]
        private class ShellLink
        {
        }

        [ComImport]
        [InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
        [Guid("000214F9-0000-0000-C000-000000000046")]
        private interface IShellLinkW
        {
            void GetPath([Out, MarshalAs(UnmanagedType.LPWStr)] StringBuilder pszFile, int cch, IntPtr pfd, uint fFlags);
            void GetIDList(out IntPtr ppidl);
            void SetIDList(IntPtr pidl);
            void GetDescription([Out, MarshalAs(UnmanagedType.LPWStr)] StringBuilder pszName, int cch);
            void SetDescription([MarshalAs(UnmanagedType.LPWStr)] string pszName);
            void GetWorkingDirectory([Out, MarshalAs(UnmanagedType.LPWStr)] StringBuilder pszDir, int cch);
            void SetWorkingDirectory([MarshalAs(UnmanagedType.LPWStr)] string pszDir);
            void GetArguments([Out, MarshalAs(UnmanagedType.LPWStr)] StringBuilder pszArgs, int cch);
            void SetArguments([MarshalAs(UnmanagedType.LPWStr)] string pszArgs);
            void GetHotkey(out short pwHotkey);
            void SetHotkey(short wHotkey);
            void GetShowCmd(out int piShowCmd);
            void SetShowCmd(int iShowCmd);
            void GetIconLocation([Out, MarshalAs(UnmanagedType.LPWStr)] StringBuilder pszIconPath, int cch, out int piIcon);
            void SetIconLocation([MarshalAs(UnmanagedType.LPWStr)] string pszIconPath, int iIcon);
            void SetRelativePath([MarshalAs(UnmanagedType.LPWStr)] string pszPathRel, uint dwReserved);
            void Resolve(IntPtr hwnd, uint fFlags);
            void SetPath([MarshalAs(UnmanagedType.LPWStr)] string pszFile);
        }

        [ComImport]
        [InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
        [Guid("0000010b-0000-0000-C000-000000000046")]
        private interface IPersistFile
        {
            [PreserveSig]
            int GetClassID(out Guid pClassID);
            [PreserveSig]
            int IsDirty();
            void Load([MarshalAs(UnmanagedType.LPWStr)] string pszFileName, uint dwMode);
            void Save([MarshalAs(UnmanagedType.LPWStr)] string pszFileName, [MarshalAs(UnmanagedType.Bool)] bool fRemember);
            void SaveCompleted([MarshalAs(UnmanagedType.LPWStr)] string pszFileName);
            void GetCurFile([MarshalAs(UnmanagedType.LPWStr)] out string ppszFileName);
        }
    }
}
