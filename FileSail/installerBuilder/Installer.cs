using System;
using System.Drawing;
using System.IO;
using System.Reflection;
using System.Windows.Forms;
using FileSailBuild;
using FileSailInstaller;

internal static class Program
{
    private const string Product = "FileSail";

    private const string HelpText =
        "FileSail Installer " + BuildInfo.Version + "\r\n" +
        "\r\n" +
        "Graphical installer for the FileSail terminal file manager.\r\n" +
        "An internet connection is required for installation. The installer\r\n" +
        "downloads the latest published release assets from GitHub:\r\n" +
        "  https://github.com/gamermuntahi/FileSail/releases/latest\r\n" +
        "\r\n" +
        "Every downloaded file (VERSION, filesail.bat, logo.ico) is verified\r\n" +
        "against the release's SHA-256 checksum manifest before anything is\r\n" +
        "written. If verification fails, nothing is installed.\r\n" +
        "\r\n" +
        "Run with NO arguments to open the installer window.\r\n" +
        "\r\n" +
        "Silent / scripted options (no window is shown):\r\n" +
        "  FileSailInstaller.exe /install [/dir:\"PATH\"] [/scope:user|machine]\r\n" +
        "                                  [/nopath] [/noshortcut] /silent\r\n" +
        "  FileSailInstaller.exe /uninstall [/scope:user|machine] [/silent]\r\n" +
        "  FileSailInstaller.exe /help\r\n" +
        "\r\n" +
        "The installer runs as the current user and never requests elevation\r\n" +
        "automatically. For all-users installs, right-click the EXE and choose\r\n" +
        "'Run as administrator'.\r\n" +
        "A console-only build is also provided as FileSailInstallerCLI.exe.";

    [STAThread]
    private static int Main(string[] args)
    {
        if (args != null && args.Length > 0)
            return RunCommandLine(args);

        Application.EnableVisualStyles();
        Application.SetCompatibleTextRenderingDefault(false);
        Application.Run(new InstallerForm());
        return 0;
    }

    private static int RunCommandLine(string[] args)
    {
        string mode = "";
        string dir = null;
        EnvironmentVariableTarget scope = EnvironmentVariableTarget.User;
        bool scopeSpecified = false;
        bool addPath = true;
        bool shortcut = true;
        bool silent = false;
        bool help = false;

        for (int i = 0; i < args.Length; i++)
        {
            string a = args[i];
            string low = a.ToLowerInvariant();
            if (low == "/help" || low == "-h" || low == "/?" || low == "help")
                help = true;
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
                return 1;
            }
        }

        if (help)
        {
            MessageBox.Show(HelpText, Product + " Installer Help",
                MessageBoxButtons.OK, MessageBoxIcon.Information);
            return 0;
        }

        try
        {
            if (mode == "install")
            {
                if (string.IsNullOrEmpty(dir)) dir = Engine.DefaultDir(scope);
                if (scope == EnvironmentVariableTarget.Machine && !Engine.IsAdmin())
                {
                    throw new InvalidOperationException(
                        "All-users installation requires Administrator rights. Right-click the EXE and choose 'Run as administrator', or use /scope:user.");
                }
                Engine.Install(dir, scope, addPath, shortcut, null);
                return 0;
            }
            if (mode == "uninstall")
            {
                string removed = Engine.Uninstall(scopeSpecified ? (EnvironmentVariableTarget?)scope : null, null);
                if (removed == null)
                {
                    if (!silent)
                        MessageBox.Show("No FileSail installation was found for the requested scope.",
                            Product + " Installer", MessageBoxButtons.OK, MessageBoxIcon.Information);
                    return 1;
                }
                return 0;
            }
            MessageBox.Show(HelpText, Product + " Installer Help",
                MessageBoxButtons.OK, MessageBoxIcon.Information);
            return 0;
        }
        catch (Exception ex)
        {
            Console.Error.WriteLine("Error: " + ex.Message);
            if (!silent)
                MessageBox.Show(ex.Message, Product + " Installer Error",
                    MessageBoxButtons.OK, MessageBoxIcon.Error);
            return 1;
        }
    }
}

internal class InstallerForm : Form
{
    private const string Product = "FileSail";

    private TextBox txtDir;
    private RadioButton rbUser;
    private RadioButton rbMachine;
    private Label lblAdminNote;
    private CheckBox chkPath;
    private CheckBox chkShortcut;
    private CheckBox chkLaunch;
    private Button btnBrowse;
    private Button btnInstall;
    private Button btnUninstall;
    private Button btnHelp;
    private Button btnExit;
    private Label lblStatus;
    private ProgressBar progress;
    private bool _admin;

    public InstallerForm()
    {
        InitializeComponent();
        try { this.Icon = Icon.ExtractAssociatedIcon(Application.ExecutablePath); } catch { }
        this.Load += new EventHandler(InstallerForm_Load);
    }

    private void InitializeComponent()
    {
        this.Text = Product + " " + BuildInfo.Version + " - Installer";
        this.FormBorderStyle = FormBorderStyle.FixedDialog;
        this.StartPosition = FormStartPosition.CenterScreen;
        this.MaximizeBox = false;
        this.MinimizeBox = false;
        this.ClientSize = new Size(540, 470);
        this.BackColor = SystemColors.Control;

        Label header = new Label();
        header.Text = "FileSail " + BuildInfo.Version + " Installer";
        header.Font = new Font("Segoe UI", 16F, FontStyle.Bold);
        header.ForeColor = Color.DarkBlue;
        header.Location = new Point(20, 16);
        header.Size = new Size(430, 30);
        this.Controls.Add(header);

        Label sub = new Label();
        sub.Text = "Official GitHub release installer - downloads are SHA-256 verified";
        sub.Font = new Font("Segoe UI", 9F);
        sub.ForeColor = Color.DimGray;
        sub.Location = new Point(20, 46);
        sub.Size = new Size(430, 20);
        this.Controls.Add(sub);

        PictureBox picLogo = new PictureBox();
        picLogo.Location = new Point(456, 10);
        picLogo.Size = new Size(64, 64);
        picLogo.SizeMode = PictureBoxSizeMode.Zoom;
        picLogo.BackColor = Color.Transparent;
        picLogo.Image = LoadEmbeddedImage("FileSailLogo.png");
        this.Controls.Add(picLogo);

        GroupBox gb = new GroupBox();
        gb.Text = "Installation options";
        gb.Location = new Point(20, 80);
        gb.Size = new Size(500, 240);
        this.Controls.Add(gb);

        Label lblDir = new Label();
        lblDir.Text = "Install folder:";
        lblDir.Location = new Point(15, 28);
        lblDir.Size = new Size(100, 20);
        gb.Controls.Add(lblDir);

        txtDir = new TextBox();
        txtDir.Location = new Point(110, 25);
        txtDir.Size = new Size(305, 23);
        gb.Controls.Add(txtDir);

        btnBrowse = new Button();
        btnBrowse.Text = "Browse...";
        btnBrowse.Location = new Point(425, 23);
        btnBrowse.Size = new Size(65, 26);
        btnBrowse.Click += new EventHandler(btnBrowse_Click);
        gb.Controls.Add(btnBrowse);

        rbUser = new RadioButton();
        rbUser.Text = "Current user (recommended - no administrator needed)";
        rbUser.Location = new Point(15, 65);
        rbUser.Size = new Size(450, 22);
        rbUser.Checked = true;
        gb.Controls.Add(rbUser);

        rbMachine = new RadioButton();
        rbMachine.Text = "All users (requires administrator rights)";
        rbMachine.Location = new Point(15, 90);
        rbMachine.Size = new Size(450, 22);
        gb.Controls.Add(rbMachine);

        rbUser.CheckedChanged += new EventHandler(Scope_CheckedChanged);
        rbMachine.CheckedChanged += new EventHandler(Scope_CheckedChanged);

        lblAdminNote = new Label();
        lblAdminNote.Location = new Point(33, 112);
        lblAdminNote.Size = new Size(450, 25);
        lblAdminNote.ForeColor = Color.DimGray;
        lblAdminNote.Font = new Font("Segoe UI", 8F);
        gb.Controls.Add(lblAdminNote);

        chkPath = new CheckBox();
        chkPath.Text = "Add to PATH so 'filesail' works in any command window";
        chkPath.Location = new Point(15, 150);
        chkPath.Size = new Size(460, 22);
        chkPath.Checked = true;
        gb.Controls.Add(chkPath);

        chkShortcut = new CheckBox();
        chkShortcut.Text = "Create a 'FileSail' Desktop shortcut";
        chkShortcut.Location = new Point(15, 175);
        chkShortcut.Size = new Size(460, 22);
        chkShortcut.Checked = true;
        gb.Controls.Add(chkShortcut);

        chkLaunch = new CheckBox();
        chkLaunch.Text = "Launch FileSail after installing";
        chkLaunch.Location = new Point(15, 200);
        chkLaunch.Size = new Size(460, 22);
        gb.Controls.Add(chkLaunch);

        btnInstall = new Button();
        btnInstall.Text = "Install";
        btnInstall.Location = new Point(20, 335);
        btnInstall.Size = new Size(115, 34);
        btnInstall.Font = new Font("Segoe UI", 9F, FontStyle.Bold);
        btnInstall.Click += new EventHandler(btnInstall_Click);
        this.Controls.Add(btnInstall);

        btnUninstall = new Button();
        btnUninstall.Text = "Uninstall";
        btnUninstall.Location = new Point(145, 335);
        btnUninstall.Size = new Size(115, 34);
        btnUninstall.Click += new EventHandler(btnUninstall_Click);
        this.Controls.Add(btnUninstall);

        btnHelp = new Button();
        btnHelp.Text = "Help";
        btnHelp.Location = new Point(270, 335);
        btnHelp.Size = new Size(115, 34);
        btnHelp.Click += new EventHandler(btnHelp_Click);
        this.Controls.Add(btnHelp);

        btnExit = new Button();
        btnExit.Text = "Exit";
        btnExit.Location = new Point(395, 335);
        btnExit.Size = new Size(115, 34);
        btnExit.Click += new EventHandler(btnExit_Click);
        this.Controls.Add(btnExit);

        progress = new ProgressBar();
        progress.Location = new Point(20, 385);
        progress.Size = new Size(490, 12);
        progress.Style = ProgressBarStyle.Marquee;
        progress.Visible = false;
        this.Controls.Add(progress);

        Panel statusPanel = new Panel();
        statusPanel.Location = new Point(20, 405);
        statusPanel.Size = new Size(490, 48);
        statusPanel.BorderStyle = BorderStyle.FixedSingle;
        statusPanel.BackColor = Color.White;
        this.Controls.Add(statusPanel);

        lblStatus = new Label();
        lblStatus.Location = new Point(8, 6);
        lblStatus.Size = new Size(470, 36);
        lblStatus.Text = "Internet required. Files are downloaded from GitHub and verified with SHA-256.";
        lblStatus.Font = new Font("Segoe UI", 9F);
        statusPanel.Controls.Add(lblStatus);
    }

    private static Image LoadEmbeddedImage(string resourceName)
    {
        try
        {
            using (Stream stream = Assembly.GetExecutingAssembly().GetManifestResourceStream(resourceName))
            {
                if (stream == null) return null;
                using (Image image = Image.FromStream(stream))
                    return new Bitmap(image);
            }
        }
        catch { return null; }
    }

    private void InstallerForm_Load(object sender, EventArgs e)
    {
        _admin = Engine.IsAdmin();
        rbMachine.Enabled = _admin;
        if (_admin)
            lblAdminNote.Text = "Administrator rights: YES - all-users install available; current-user install stays recommended.";
        else
            lblAdminNote.Text = "Administrator rights: NO - current-user install only.";
        txtDir.Text = Engine.DefaultDir(EnvironmentVariableTarget.User);
        SetStatus("Internet required. Files are downloaded from GitHub and verified with SHA-256.");
    }

    private void Scope_CheckedChanged(object sender, EventArgs e)
    {
        RadioButton radio = sender as RadioButton;
        if (radio == null || !radio.Checked) return;
        EnvironmentVariableTarget newScope = rbMachine.Checked
            ? EnvironmentVariableTarget.Machine
            : EnvironmentVariableTarget.User;
        EnvironmentVariableTarget oldScope = rbMachine.Checked
            ? EnvironmentVariableTarget.User
            : EnvironmentVariableTarget.Machine;
        string current = txtDir.Text.Trim();
        string oldDefault = Engine.DefaultDir(oldScope);
        if (current.Length == 0 || string.Equals(current, oldDefault, StringComparison.OrdinalIgnoreCase))
            txtDir.Text = Engine.DefaultDir(newScope);
    }

    private void btnBrowse_Click(object sender, EventArgs e)
    {
        using (FolderBrowserDialog dlg = new FolderBrowserDialog())
        {
            dlg.Description = "Choose the folder where FileSail will be installed";
            dlg.ShowNewFolderButton = true;
            string current = txtDir.Text.Trim();
            if (Directory.Exists(current)) dlg.SelectedPath = current;
            if (dlg.ShowDialog(this) == DialogResult.OK)
                txtDir.Text = dlg.SelectedPath;
        }
    }

    private void btnInstall_Click(object sender, EventArgs e)
    {
        string dir = txtDir.Text.Trim().Trim('"');
        EnvironmentVariableTarget scope = rbMachine.Checked
            ? EnvironmentVariableTarget.Machine
            : EnvironmentVariableTarget.User;
        if (dir.Length == 0) dir = Engine.DefaultDir(scope);

        if (scope == EnvironmentVariableTarget.Machine && !_admin)
        {
            MessageBox.Show(this, "All-users installation needs administrator rights.\n\nRight-click the EXE and choose 'Run as administrator', or select Current user.",
                Product, MessageBoxButtons.OK, MessageBoxIcon.Warning);
            return;
        }

        SetBusy(true);
        progress.Visible = true;
        SetStatus("Contacting GitHub for the latest verified release...");
        try
        {
            string installedVersion = Engine.Install(dir, scope, chkPath.Checked, chkShortcut.Checked,
                delegate(string s) { SetStatus(s); });
            txtDir.Text = dir;
            SetStatus("FileSail " + installedVersion + " installed with SHA-256 verified files.");
            string launchWarning = null;
            if (chkLaunch.Checked)
            {
                try { Engine.LaunchInstalled(dir); }
                catch (Exception ex) { launchWarning = ex.Message; }
            }
            string msg = "FileSail " + installedVersion + " was installed successfully.\n\nFolder: " + dir +
                "\n\nAll downloaded files were verified against the release SHA-256 checksums.";
            if (chkPath.Checked)
                msg += "\n\nOpen a NEW command prompt and type:\nfilesail";
            if (!string.IsNullOrEmpty(launchWarning))
                msg += "\n\nFileSail could not be launched automatically: " + launchWarning;
            MessageBox.Show(this, msg, Product, MessageBoxButtons.OK, MessageBoxIcon.Information);
        }
        catch (Exception ex)
        {
            SetStatus("Install failed: " + ex.Message);
            MessageBox.Show(this, "Install failed:\n\n" + ex.Message, Product,
                MessageBoxButtons.OK, MessageBoxIcon.Error);
        }
        finally
        {
            SetBusy(false);
            progress.Visible = false;
        }
    }

    private void btnUninstall_Click(object sender, EventArgs e)
    {
        if (MessageBox.Show(this, "Uninstall FileSail from this PC?\n\nOnly files whose SHA-256 hashes match the installed release are removed. Unrelated or modified files are left untouched.",
                Product, MessageBoxButtons.YesNo, MessageBoxIcon.Question) != DialogResult.Yes)
            return;

        SetBusy(true);
        progress.Visible = true;
        try
        {
            string removed = Engine.Uninstall(delegate(string s) { SetStatus(s); });
            if (removed != null)
            {
                if (txtDir.Text.Trim().Length == 0 ||
                    string.Equals(txtDir.Text.Trim(), removed, StringComparison.OrdinalIgnoreCase))
                    txtDir.Text = Engine.DefaultDir(EnvironmentVariableTarget.User);
                SetStatus("Uninstall complete: " + removed);
                MessageBox.Show(this, "FileSail was uninstalled from:\n" + removed,
                    Product, MessageBoxButtons.OK, MessageBoxIcon.Information);
            }
            else
            {
                SetStatus("No installation was found on this PC.");
                MessageBox.Show(this, "No FileSail installation was found on this PC.",
                    Product, MessageBoxButtons.OK, MessageBoxIcon.Information);
            }
        }
        catch (Exception ex)
        {
            SetStatus("Uninstall failed: " + ex.Message);
            MessageBox.Show(this, "Uninstall failed:\n\n" + ex.Message, Product,
                MessageBoxButtons.OK, MessageBoxIcon.Error);
        }
        finally
        {
            SetBusy(false);
            progress.Visible = false;
        }
    }

    private void btnHelp_Click(object sender, EventArgs e)
    {
        string help =
            "FileSail " + BuildInfo.Version + " Installer\n\n" +
            "HOW TO INSTALL\n" +
            "1. Choose an install folder (Browse to change it).\n" +
            "2. Pick Current user or All users (admin required).\n" +
            "3. Leave 'Add to PATH' checked so 'filesail' works anywhere.\n" +
            "4. Optionally create a Desktop shortcut and/or launch after install.\n" +
            "5. Click Install.\n\n" +
            "INTERNET REQUIRED - VERIFIED DOWNLOADS\n" +
            "The installer downloads the latest published release assets from:\n" +
            "  https://github.com/gamermuntahi/FileSail/releases/latest\n" +
            "  SHA256SUMS.txt (checksum manifest)\n" +
            "  VERSION\n" +
            "  filesail.bat\n" +
            "  logo.ico\n" +
            "Every file is verified against its SHA-256 checksum before writing.\n" +
            "No offline copy is bundled; installation fails without a connection.\n\n" +
            "WHAT IS WRITTEN\n" +
            "  filesail.bat, VERSION, assets\\logo.ico in the install folder\n" +
            "  Optional PATH entry and Desktop shortcut\n" +
            "  Settings in HKCU (current user) or HKLM (all users) under Software\\FileSail\n" +
            "The installer never requests administrator rights automatically.\n\n" +
            "AFTER INSTALL\n" +
            "Open a NEW command prompt and type:  filesail\n\n" +
            "SILENT INSTALL (from Command Prompt)\n" +
            "  FileSailInstaller.exe /install /silent\n" +
            "  FileSailInstaller.exe /uninstall /silent\n\n" +
            "Or use FileSailInstallerCLI.exe for full console help.";
        MessageBox.Show(this, help, Product + " Help",
            MessageBoxButtons.OK, MessageBoxIcon.Information);
    }

    private void btnExit_Click(object sender, EventArgs e)
    {
        this.Close();
    }

    private void SetBusy(bool busy)
    {
        btnInstall.Enabled = !busy;
        btnUninstall.Enabled = !busy;
        btnBrowse.Enabled = !busy;
        btnHelp.Enabled = !busy;
        btnExit.Enabled = !busy;
        txtDir.ReadOnly = busy;
        chkPath.Enabled = !busy;
        chkShortcut.Enabled = !busy;
        chkLaunch.Enabled = !busy;
        rbUser.Enabled = !busy;
        rbMachine.Enabled = !busy && _admin;
        this.Cursor = busy ? Cursors.WaitCursor : Cursors.Default;
    }

    private void SetStatus(string text)
    {
        if (lblStatus.InvokeRequired)
        {
            lblStatus.Invoke(new Action<string>(SetStatus), text);
            return;
        }
        lblStatus.Text = text;
        try { lblStatus.Refresh(); }
        catch { }
    }
}
