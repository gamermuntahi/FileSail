using System;
using System.IO;
using System.Net;
using System.Net.Cache;
using System.Text;
using System.Text.RegularExpressions;
using System.Threading;
using FileSailBuild;

namespace FileSailInstaller
{
    internal sealed class RemotePackage
    {
        public string Version;
        public byte[] BatchBytes;
        public byte[] IconBytes;
        public string BatchUrl;
        public string IconUrl;
        public string VersionUrl;
    }

    internal static class OnlinePackage
    {
        public const string RepositoryUrl = "https://github.com/gamermuntahi/FileSail";
        // Use the explicit refs/heads/main raw path so GitHub serves the current main
        // branch contents instead of a stale cached copy of the short branch URL.
        public const string RawBaseUrl = "https://raw.githubusercontent.com/gamermuntahi/FileSail/refs/heads/main/";
        public const string BatchUrl = RawBaseUrl + "FileSail/app/filesail.bat";
        public const string IconUrl = RawBaseUrl + "FileSail/app/assets/logo.ico";
        public const string VersionUrl = RawBaseUrl + "FileSail/VERSION";

        private const int MaxBatchBytes = 5 * 1024 * 1024;
        private const int MaxIconBytes = 5 * 1024 * 1024;
        private const int MaxVersionBytes = 4096;
        private const int RequestTimeoutMs = 20000;

        private static readonly Regex VersionPattern = new Regex(
            @"^[0-9]+\.[0-9]+\.[0-9]+(?:-[0-9A-Za-z.-]+)?(?:\+[0-9A-Za-z.-]+)?$",
            RegexOptions.CultureInvariant);

        public static bool IsValidVersion(string version)
        {
            return !string.IsNullOrEmpty(version) && VersionPattern.IsMatch(version);
        }

        public static RemotePackage DownloadLatest(Action<string> log)
        {
            ConfigureTls();

            Log(log, "An internet connection is required. Downloading the latest FileSail files from GitHub...");

            byte[] versionBytes = DownloadBytes(VersionUrl, "VERSION", MaxVersionBytes, log);
            string version;
            try
            {
                version = new UTF8Encoding(false, true).GetString(versionBytes).Trim();
            }
            catch (Exception ex)
            {
                throw new InvalidOperationException("The VERSION file downloaded from GitHub is not valid UTF-8 text.", ex);
            }
            if (!IsValidVersion(version))
            {
                throw new InvalidOperationException(
                    "The VERSION file downloaded from GitHub is not a valid semantic version number (MAJOR.MINOR.PATCH).");
            }

            byte[] batchBytes = DownloadBytes(BatchUrl, "filesail.bat", MaxBatchBytes, log);
            string batchText;
            try
            {
                batchText = new UTF8Encoding(false, true).GetString(batchBytes);
            }
            catch (Exception ex)
            {
                throw new InvalidOperationException("The filesail.bat file downloaded from GitHub is not valid UTF-8 text.", ex);
            }
            if (batchText.IndexOf("@echo off", StringComparison.Ordinal) < 0 ||
                batchText.IndexOf("#POWERSHELL", StringComparison.Ordinal) < 0)
            {
                throw new InvalidOperationException(
                    "The filesail.bat file downloaded from GitHub does not look like a valid FileSail launcher.");
            }
            // GitHub raw serves the repository's normalized LF line endings. The launcher
            // must be installed with Windows CRLF line endings.
            batchText = batchText.Replace("\r\n", "\n").Replace("\r", "\n").Replace("\n", "\r\n");
            batchBytes = new UTF8Encoding(false).GetBytes(batchText);

            byte[] iconBytes = DownloadBytes(IconUrl, "assets/logo.ico", MaxIconBytes, log);
            if (iconBytes.Length < 6 || iconBytes[0] != 0 || iconBytes[1] != 0 ||
                iconBytes[2] != 1 || iconBytes[3] != 0)
            {
                throw new InvalidOperationException(
                    "The assets/logo.ico file downloaded from GitHub is not a valid Windows icon.");
            }

            RemotePackage package = new RemotePackage();
            package.Version = version;
            package.BatchBytes = batchBytes;
            package.IconBytes = iconBytes;
            package.BatchUrl = BatchUrl;
            package.IconUrl = IconUrl;
            package.VersionUrl = VersionUrl;

            Log(log, "Downloaded latest FileSail " + version + " from GitHub.");
            return package;
        }

        public static void WriteFileReplacing(string path, byte[] bytes)
        {
            string temp = path + ".download";
            try
            {
                File.WriteAllBytes(temp, bytes);
                if (File.Exists(path))
                {
                    try
                    {
                        File.Replace(temp, path, null);
                    }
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

        private static void ConfigureTls()
        {
            // GitHub requires TLS 1.2. .NET Framework 4.0 does not enable it by default.
            try { ServicePointManager.SecurityProtocol = (SecurityProtocolType)3072; }
            catch { }
            try { ServicePointManager.Expect100Continue = false; }
            catch { }
        }

        private static byte[] DownloadBytes(string url, string label, int maxBytes, Action<string> log)
        {
            Exception lastError = null;
            for (int attempt = 1; attempt <= 2; attempt++)
            {
                try
                {
                    Log(log, "Downloading " + label + " from GitHub...");
                    HttpWebRequest request = (HttpWebRequest)WebRequest.Create(url);
                    request.Method = "GET";
                    request.Timeout = RequestTimeoutMs;
                    request.ReadWriteTimeout = RequestTimeoutMs;
                    request.UserAgent = "FileSailInstaller/" + BuildInfo.Version;
                    request.Accept = "*/*";
                    request.CachePolicy = new RequestCachePolicy(RequestCacheLevel.NoCacheNoStore);

                    using (HttpWebResponse response = (HttpWebResponse)request.GetResponse())
                    {
                        if (response.StatusCode != HttpStatusCode.OK)
                        {
                            throw new WebException("GitHub returned HTTP " + (int)response.StatusCode + " (" + response.StatusDescription + ").");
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
                    if (attempt < 2)
                    {
                        Log(log, "Download failed for " + label + "; retrying...");
                        Thread.Sleep(750);
                    }
                }
            }

            string detail = lastError != null ? lastError.Message : "Unknown network error.";
            throw new InvalidOperationException(
                "An internet connection is required to install FileSail. Could not download " +
                label + " from " + url + ". Check your connection, proxy, or firewall and try again. Details: " + detail,
                lastError);
        }

        private static void Log(Action<string> log, string message)
        {
            if (log != null) log(message);
        }
    }
}
