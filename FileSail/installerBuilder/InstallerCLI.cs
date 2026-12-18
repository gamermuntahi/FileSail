using System;
using FileSailBuild;
using FileSailInstaller;

internal static class Program
{
    private const string Product = "FileSail";
    private const string CommandName = "filesail";

    private static int Main(string[] args)
    {
        try
        {
            if (args.Length > 0)
                return ParseArguments(args);
            return Interactive();
        }
        catch (Exception ex)
        {
            Console.Error.WriteLine("Error: " + ex.Message);
            return 1;
        }
    }

    private static int ParseArguments(string[] args)
    {
        string mode = "";
        string dir = null;
        EnvironmentVariableTarget scope = EnvironmentVariableTarget.User;
        bool scopeSpecified = false;
        bool addPath = true;
        bool shortcut = true;
        bool silent = false;

        for (int i = 0; i < args.Length; i++)
        {
            string a = args[i];
            string low = a.ToLowerInvariant();
            if (low == "/help" || low == "-h" || low == "/?")
            {
                PrintHelp();
                return 0;
            }
            else if (low == "/install" || low == "-install")
                mode = "install";
            else if (low == "/uninstall" || low == "-uninstall")
                mode = "uninstall";
            else if (low == "/silent")
                silent = true;
            else if (low == "/noppath" || low == "/nopath")
                addPath = false;
            else if (low == "/noshortcut")
                shortcut = false;
            else if (low.StartsWith("/scope:"))
            {
                string s = a.Substring(7).Trim().ToLowerInvariant();
                if (s == "machine") scope = EnvironmentVariableTarget.Machine;
                else if (s == "user") scope = EnvironmentVariableTarget.User;
                else
                {
                    Console.Error.WriteLine("Invalid scope: " + a + " (use /scope:user or /scope:machine)");
                    return 1;
                }
                scopeSpecified = true;
            }
            else if (low.StartsWith("/dir:") || low.StartsWith("/dir="))
            {
                int idx = a.IndexOfAny(new char[] { ':', '=' });
                dir = a.Substring(idx + 1).Trim().Trim('"');
            }
            else if (low.StartsWith("-dir="))
                dir = a.Substring(5).Trim().Trim('"');
            else
            {
                Console.Error.WriteLine("Unknown argument: " + a);
                PrintHelp();
                return 1;
            }
        }

        if (mode == "install")
        {
            if (string.IsNullOrEmpty(dir)) dir = Engine.DefaultDir(scope);
            if (scope == EnvironmentVariableTarget.Machine && !Engine.IsAdmin())
            {
                Console.Error.WriteLine("All-users installation requires Administrator rights. Right-click the EXE and 'Run as administrator', or use /scope:user.");
                return 1;
            }
            return Install(dir, scope, addPath, shortcut, silent);
        }
        if (mode == "uninstall")
            return Uninstall(scopeSpecified ? (EnvironmentVariableTarget?)scope : null, silent);

        PrintHelp();
        return 0;
    }

    private static void PrintHelp()
    {
        Console.WriteLine(Product + " Installer (Console) " + BuildInfo.Version);
        Console.WriteLine();
        Console.WriteLine("An internet connection is required to install FileSail.");
        Console.WriteLine("The installer downloads the latest published release assets from:");
        Console.WriteLine("  " + OnlinePackage.RepositoryUrl + "/releases/latest");
        Console.WriteLine("SHA256SUMS.txt, VERSION, filesail.bat, and logo.ico are verified with");
        Console.WriteLine("SHA-256 before any files are written.");
        Console.WriteLine();
        Console.WriteLine("Usage:");
        Console.WriteLine("  FileSailInstaller.exe                  open the graphical installer");
        Console.WriteLine("  FileSailInstallerCLI.exe               this console installer");
        Console.WriteLine("  FileSailInstallerCLI.exe /install [/dir:\"PATH\"] [/scope:user|machine]");
        Console.WriteLine("                                        [/nopath] [/noshortcut] [/silent]");
        Console.WriteLine("  FileSailInstallerCLI.exe /uninstall [/scope:user|machine] [/silent]");
        Console.WriteLine("  FileSailInstallerCLI.exe /help");
        Console.WriteLine();
        Console.WriteLine("Current-user installs go to %LOCALAPPDATA%\\FileSail by default.");
        Console.WriteLine("All-users installs go to %ProgramFiles%\\FileSail and require Administrator rights:");
        Console.WriteLine("right-click the EXE -> Run as administrator, or run from an elevated prompt.");
    }

    private static int Interactive()
    {
        Console.WriteLine("==============================================");
        Console.WriteLine("  " + Product + " " + BuildInfo.Version + " - Installer");
        Console.WriteLine("==============================================");
        Console.WriteLine();
        Console.WriteLine("An internet connection is required to download verified release files from GitHub.");
        Console.WriteLine();
        if (Engine.IsAdmin())
            Console.WriteLine("Administrator rights: YES (all-users install available)");
        else
            Console.WriteLine("Administrator rights: NO  (current-user install only)");
        Console.WriteLine();

        while (true)
        {
            Console.Write("[I]nstall, [U]ninstall, [H]elp, [Q]uit: ");
            string ans = (Console.ReadLine() ?? "").Trim().ToLowerInvariant();
            if (ans == "q" || ans == "quit") return 0;
            if (ans == "i" || ans == "install")
            {
                if (DoInteractiveInstall()) return 0;
            }
            else if (ans == "u" || ans == "uninstall")
            {
                return Uninstall(null, false);
            }
            else if (ans == "h" || ans == "help" || ans == "?")
            {
                PrintHelp();
            }
            else
            {
                Console.WriteLine("Please type I, U, H or Q.");
            }
            Console.WriteLine();
        }
    }

    private static bool DoInteractiveInstall()
    {
        bool admin = Engine.IsAdmin();
        EnvironmentVariableTarget scope = EnvironmentVariableTarget.User;
        if (admin)
        {
            Console.Write("Install for [a]ll users (requires Administrator) or [c]urrent user? [c]: ");
            string s = (Console.ReadLine() ?? "").Trim().ToLowerInvariant();
            if (s == "a" || s == "all") scope = EnvironmentVariableTarget.Machine;
        }

        string defaultDir = Engine.DefaultDir(scope);
        Console.Write("Install folder [" + defaultDir + "]: ");
        string dir = (Console.ReadLine() ?? "").Trim().Trim('"');
        if (string.IsNullOrEmpty(dir)) dir = defaultDir;

        Console.Write("Add to PATH so 'filesail' works anywhere? [Y/n]: ");
        string p = (Console.ReadLine() ?? "").Trim().ToLowerInvariant();
        bool addPath = (p != "n" && p != "no");

        Console.Write("Create Desktop shortcut? [Y/n]: ");
        string sc = (Console.ReadLine() ?? "").Trim().ToLowerInvariant();
        bool shortcut = (sc != "n" && sc != "no");

        return Install(dir, scope, addPath, shortcut, false) == 0;
    }

    private static int Install(string dir, EnvironmentVariableTarget scope, bool addPath, bool shortcut, bool silent)
    {
        Action<string> log = null;
        if (!silent)
            log = delegate(string message) { Console.WriteLine(message); };

        string installedVersion = Engine.Install(dir, scope, addPath, shortcut, log);
        if (!silent)
        {
            string fullDir = System.IO.Path.GetFullPath(dir.Trim().Trim('"'));
            Console.WriteLine();
            Console.WriteLine("FileSail " + installedVersion + " installation complete.");
            Console.WriteLine("  Folder: " + fullDir);
            if (addPath)
                Console.WriteLine("  PATH updated (" + scope + "). Open a NEW cmd window and type: " + CommandName);
            Console.WriteLine("  Downloaded files were verified against the release SHA-256 checksums.");
            Console.WriteLine();
        }
        return 0;
    }

    private static int Uninstall(EnvironmentVariableTarget? scope, bool silent)
    {
        Action<string> log = null;
        if (!silent)
            log = delegate(string message) { Console.WriteLine(message); };

        string removed = Engine.Uninstall(scope, log);
        if (removed == null)
        {
            if (!silent) Console.WriteLine("No " + Product + " installation was found.");
            return 1;
        }

        if (!silent)
        {
            Console.WriteLine();
            Console.WriteLine("Uninstall complete. Restart open cmd windows for PATH changes to take effect.");
        }
        return 0;
    }
}
