<p align="center">
  <img src="FileSail/app/assets/logo.jpeg" alt="FileSail logo" width="220">
</p>

# FileSail

**A lightweight, interactive terminal file manager for Windows.**

FileSail provides a text-based interface for browsing folders, opening files, and performing common file operations from the Windows console. You can navigate with the keyboard or mouse, use an action menu instead of typing commands, and manage files on the drive where FileSail was started.

FileSail is primarily an everyday file management application, not a dedicated data recovery program. It also has a secondary use case: when Windows still starts but the normal desktop is unavailable, FileSail may help you open a command-prompt-based file browser and copy important files to another drive. That use case has important limits, described in [Using FileSail During Windows Problems](#using-filesail-during-windows-problems).

## Contents

- [Overview](#overview)
- [Features](#features)
- [Requirements](#requirements)
- [Installation](#installation)
- [Usage](#usage)
  - [Keyboard controls](#keyboard-controls)
  - [Mouse controls](#mouse-controls)
- [File Operations](#file-operations)
- [Safety and Data Protection](#safety-and-data-protection)
- [Privacy and Security](#privacy-and-security)
- [Using FileSail During Windows Problems](#using-filesail-during-windows-problems)
- [How It Works](#how-it-works)
- [Versioning](#versioning)
- [Project Structure](#project-structure)
- [Limitations](#limitations)
- [Troubleshooting](#troubleshooting)
- [License](#license)
- [Credits](#credits)

## Overview

FileSail is a portable Windows application delivered as a single batch file. It runs an embedded Windows PowerShell engine with inline C# and uses the Win32 Console API to draw its interface and read keyboard and mouse input. No third-party libraries are required.

The application opens in the folder where it was launched. The main browser does not have an address bar, a drive picker, or a search box. To browse another drive, start FileSail from that drive or from a folder on it (see [Starting FileSail](#starting-filesail)); the copy and move destination picker can also list ready drives.

| FileSail is | FileSail is not |
|---|---|
| An interactive terminal file manager | A backup, synchronization, or version-control tool |
| A portable batch-file application | A bootable recovery environment or a WinPE replacement |
| A local tool that runs with your Windows account permissions | A way to bypass permissions, BitLocker, or account controls |
| A file manager with confirmation before permanent deletion | An encrypted vault or a security boundary |

## Features

### User interface

- A console-based text user interface with a header, file list, hint bar, and status bar.
- The current version is shown next to the FileSail name in the console window title and the top header bar.
- Keyboard and mouse navigation.
- When you are in browse mode, pressing `Enter` on a folder opens it. Pressing `Enter` on a file opens its action menu.
- A highlighted selection and an interactive action menu.
- Redrawing when the console size changes.
- A scrolling file list that follows the current selection.
- Optional FileSail icon in the console title bar and taskbar when `assets\logo.ico` is present.

### File management

- Browse the folder tree from the directory where FileSail was started, including hidden items (subject to permissions).
- Open folders and open files with their Windows file associations.
- Create empty files and new folders.
- Copy files and folders recursively.
- Move files and folders.
- Rename files and folders.
- Delete files and folders recursively.
- View file and folder properties, including the full path, item type, size, timestamps, attributes, and owner when accessible.

### Action menu

Select an item and press `M`, press `Enter` on a file, or click a file to open the action menu. The available actions depend on the selected item:

- Open / Run
- Copy to...
- Move to...
- Rename
- Delete
- Properties / Info
- Create New File / Folder
- Cancel

The `..` parent entry only offers **Open**.

### Command shell

- Open a new Command Prompt (`cmd.exe`) in the folder currently shown by FileSail.
- Run a custom command in a new Command Prompt window with that folder as its working directory.

### Delete confirmation

**Copy to...** and **Move to...** open a destination picker. Delete asks for a separate confirmation before the item is permanently removed.

### Installer

- A graphical installer (`FileSailInstaller.exe`) with folder selection, current-user or all-users scope, PATH integration, a Desktop shortcut, and an optional launch after installation.
- A console installer (`FileSailInstallerCLI.exe`) with interactive and scripted modes.
- Both installers require an internet connection and download `VERSION`, `filesail.bat`, and `logo.ico` from the latest published release of [the official GitHub repository](https://github.com/gamermuntahi/FileSail). Every downloaded file is verified against the release `SHA256SUMS.txt` SHA-256 manifest before anything is written. There is no bundled offline application copy.
- Installers embed an `asInvoker` manifest and never request administrator rights automatically. Current-user installation is the default; all-users installation requires running the installer explicitly as administrator.
- Installation is transactional: existing files, PATH, shortcut, and registry changes are rolled back if installation fails. Uninstall removes only SHA-256-verified FileSail files, its own shortcut and PATH entry, and its registry settings; it does not recursively delete folders or unrelated files. Uninstalling does not require an internet connection.

## Requirements

### To run FileSail

- **Windows 10** (verified on Windows 10 22H2, 64-bit). Windows 11, older Windows versions, and 32-bit Windows were not tested during this documentation review.
- **Windows PowerShell 5.1**, which is included with Windows 10 and Windows 11. The launcher calls `powershell.exe`; PowerShell 7 is not used.
- **.NET Framework 4.0 or later**, which is included with supported Windows versions. The embedded C# is compiled at runtime with PowerShell's `Add-Type`.
- A standard Windows console window that supports the Win32 Console API. Other terminal front ends were not tested.
- Read and write permission for the folders and files you want to manage.

The launcher runs its embedded script with `-ExecutionPolicy Bypass`. AppLocker, antivirus software, or an enterprise policy can still block the application.

### To use the provided installers

- The same requirements as above.
- An internet connection during installation. The installer connects to GitHub to download the latest published release assets (`SHA256SUMS.txt`, `VERSION`, `filesail.bat`, and `logo.ico`); without a connection, valid checksums, or all required release assets, installation fails with an error and does not create or update anything. Uninstalling works offline.
- Administrator rights only for an all-users installation. A current-user installation does not require administrator rights, and the installer never requests elevation automatically.
- The installer executables include complete FileSail metadata and an `asInvoker` manifest, but they are not digitally signed, so Windows SmartScreen may still display an unknown-publisher warning. The SHA-256 checksums verify downloads against the release manifest; they are not a replacement for Authenticode code signing.

## Installation

You can run FileSail directly from the repository, use the graphical installer, or use the console installer. Running directly is the quickest way to try it; the installers add PATH integration and a Desktop shortcut.

### Option 1: Run without installing

1. Download the repository as a ZIP file from [GitHub](https://github.com/gamermuntahi/FileSail), or clone it:

   ```cmd
   git clone https://github.com/gamermuntahi/FileSail.git
   cd FileSail
   ```

2. Locate `FileSail\app\filesail.bat`.
3. Keep the `assets` folder in the same `app` folder as `filesail.bat` if you want the FileSail console icon. The application still runs without it.
4. Run the batch file from a Command Prompt:

   ```cmd
   cd /d "C:\path\to\FileSail\app"
   filesail.bat
   ```

   You can also double-click `filesail.bat` in Windows Explorer.

This option does not modify PATH, create shortcuts, or write registry settings. FileSail does create a temporary PowerShell script in `%TEMP%` while it runs; see [Temporary files](#temporary-files).

### Option 2: Graphical installer

1. Run `FileSail\FileSailInstaller.exe`.
2. Make sure the computer has an internet connection. The installer downloads and SHA-256 verifies the latest published release assets from GitHub when you install.
3. Choose an installation folder.
4. Select **Current user** or **All users**. All-users installation requires administrator rights.
5. Choose whether to add FileSail to PATH, create a Desktop shortcut, and launch FileSail after installation.
6. Click **Install**.

The suggested installation folder is:

- `%LOCALAPPDATA%\FileSail` for a current-user installation (the default; no administrator rights needed).
- `%ProgramFiles%\FileSail` for an all-users installation (requires administrator rights).

You can change the folder before installing.

The installer downloads these assets from `https://github.com/gamermuntahi/FileSail/releases/latest` (the latest published release) and writes them to the installation folder after verifying each against the release's `SHA256SUMS.txt`:

- `filesail.bat` release asset `filesail.bat`
- `logo.ico` release asset `assets\logo.ico`
- `VERSION` release asset `VERSION`

The installer also validates the asset host, download size limits, the ICO structure, and that the version in `VERSION` matches the embedded fallback version in `filesail.bat`. If any download fails, an asset is missing, or any SHA-256 checksum does not match, the installer shows an error and does not create or update the installation.

The installed layout is:

```text
<install folder>\
├── filesail.bat
├── VERSION
└── assets\
    └── logo.ico
```

Reinstalling downloads the latest verified release files again and atomically overwrites `filesail.bat`, `VERSION`, and `assets\logo.ico` after backing them up; it does not remove other files already in the folder. Running the installer again is also how you update an existing installation to the latest release.

The installer does not recursively delete installation folders. Uninstall removes only FileSail files whose SHA-256 hashes match the installed release, leaves modified or unrelated files untouched, and removes folders only when they are empty. See [Uninstalling safely](#uninstalling-safely).

### Uninstalling

Use one of these methods:

- Open `FileSailInstaller.exe` and click **Uninstall**.
- Run the console installer with `/uninstall`:

  ```cmd
  FileSailInstallerCLI.exe /uninstall
  ```

  For an all-users installation, run it from an elevated prompt or use `/scope:machine`; `/scope:user` selects a current-user installation when both exist.

The uninstaller removes:

- The Desktop shortcut recorded at installation time, if it is still in a Desktop folder.
- The installation folder from PATH for the recorded scope, and from the user PATH when cleaning up an all-users installation.
- Only FileSail-owned files (`filesail.bat`, `VERSION`, `assets\logo.ico`) whose SHA-256 hashes match the hashes recorded at installation time, with a conservative content check for installations created by older installers. Modified or unrelated files are skipped.
- The `assets` and installation folders only when they are empty after those removals.
- The registry key: `HKEY_CURRENT_USER\Software\FileSail` for a current-user installation, or `HKEY_LOCAL_MACHINE\Software\FileSail` for an all-users installation.

Installation details are stored under the same Windows account for current-user installations and under the machine hive for all-users installations. Run the uninstaller from the same Windows account for a current-user install; an all-users uninstall requires administrator rights. If a file was modified or other files remain in the folder, the uninstaller leaves them in place; remove them manually only after checking their contents.

### Option 3: Console installer

Run `FileSailInstallerCLI.exe` without arguments for an interactive menu:

```cmd
FileSailInstallerCLI.exe
```

Scripted examples:

```cmd
FileSailInstallerCLI.exe /install
FileSailInstallerCLI.exe /install /dir:"D:\Tools\FileSail" /scope:user /nopath /noshortcut /silent
FileSailInstallerCLI.exe /uninstall /silent
FileSailInstallerCLI.exe /help
```

| Option | Meaning |
|---|---|
| `/install` | Install FileSail. |
| `/uninstall` | Uninstall FileSail using the recorded settings. |
| `/dir:"PATH"` | Install to a specific folder. `/dir=PATH` and `-dir=PATH` are also accepted. |
| `/scope:user` | Install for the current user. This is the default. |
| `/scope:machine` | Install for all users (Program Files, machine registry, Common Desktop shortcut, machine PATH). Requires administrator rights. |
| `/nopath` | Do not add the installation folder to PATH. `/noppath` is also accepted as an alias. |
| `/noshortcut` | Do not create the Desktop shortcut. |
| `/silent` | Suppress normal console output. |
| `/help` | Show help. `-h` and `/?` are also accepted. |

`/uninstall` also accepts `/scope:user` or `/scope:machine` to choose a specific installation when both exist. When `/scope` is omitted, `/uninstall` uses the current-user installation if present, otherwise an all-users installation.

The graphical `FileSailInstaller.exe` accepts the same command-line options. When arguments are supplied, it runs without showing the main installer window. Help is shown in a message box. Installation errors also appear in a message box unless `/silent` is used. Unknown arguments are rejected with an error; the console installer also prints its help text.

For an all-users installation, run the command from an elevated Command Prompt or start the executable with **Run as administrator**.

### Building from source

The build requires Windows, Windows PowerShell 5.1, and the .NET Framework C# compiler (`csc.exe`). From the repository root, run:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\FileSail\installerBuilder\build_installer.ps1
```

The build script:

1. Reads and validates the version in `FileSail\VERSION` and checks that the fallback version in `filesail.bat` matches.
2. Regenerates `FileSail\app\assets\logo.ico` and `FileSail\app\assets\logo-mark.png` from `logo.jpeg`.
3. Generates complete assembly metadata (FileSail product/company, descriptions, copyright, file/product version) and compiles both installers with `FileSail\installerBuilder\Installer.manifest`, including the `asInvoker` execution level. Only the header image is embedded as a resource; the application files are downloaded from GitHub at install time.
4. Builds and verifies the metadata of `FileSail\FileSailInstaller.exe` and `FileSail\FileSailInstallerCLI.exe`.
5. Optionally Authenticode-signs both installers only if you pass the thumbprint of an existing, trusted code-signing certificate with `-SignThumbprint` and Windows SDK `signtool.exe` is available. The script refuses certificates that are missing a private key, are expired, lack the Code Signing EKU, or do not chain to a trusted root. It never creates or trusts a self-signed certificate. Builds are unsigned by default.
6. Writes `FileSail\SHA256SUMS.txt` with SHA-256 hashes for `FileSailInstaller.exe`, `FileSailInstallerCLI.exe`, `filesail.bat`, `logo.ico`, and `VERSION`.

Optional signing example, only if you already own a trusted code-signing certificate:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\FileSail\installerBuilder\build_installer.ps1 -SignThumbprint "YOUR_CERTIFICATE_THUMBPRINT"
```

`-TimestampUrl` can override the default RFC 3161 timestamp URL. A build without a trusted certificate prints `Code signing: skipped` and remains unsigned; that is expected.

When publishing a GitHub release, upload all release assets so the online installer can verify them: `FileSailInstaller.exe`, `FileSailInstallerCLI.exe`, `filesail.bat` (from `FileSail\app\filesail.bat`), `logo.ico` (from `FileSail\app\assets\logo.ico`), `VERSION` (from `FileSail\VERSION`), and `SHA256SUMS.txt` (from `FileSail\SHA256SUMS.txt`). The installer fetches them from `https://github.com/gamermuntahi/FileSail/releases/latest/download/` and fails safely if any required asset or checksum entry is missing or does not match.

To regenerate only the logo assets without rebuilding the installers:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\FileSail\installerBuilder\build_assets.ps1
```

## Usage

### Starting FileSail

FileSail opens in the directory where it was launched.

- **Installed with PATH integration:** open a new Command Prompt and run:

  ```cmd
  filesail
  ```

- **Installed without PATH integration:** run the batch file by its full path, or use the Desktop shortcut.

- **Running from the repository:** start the batch file from `FileSail\app`.

- **Desktop shortcut:** the installer's shortcut opens FileSail in the installation folder.

To start on another drive, open a Command Prompt on that drive first, then run `filesail` if it is on PATH, or the full path to `filesail.bat`:

```cmd
cd /d D:\
filesail
```

FileSail does not change drives from inside the interface.

### Screen layout

The screen contains:

- A header showing the FileSail version and the current folder.
- A hint bar with the main shortcuts.
- A file list with `TYPE`, `NAME`, and `SIZE` columns. Folders are marked `[DIR]`, and the `..` entry opens the parent folder.
- A status bar showing the selected item and the latest status message.
- A side pane for the action menu, input prompts, confirmations, and properties.

### Keyboard controls

| Key | Action in browse mode |
|---|---|
| `Up Arrow` | Move the selection up. |
| `Down Arrow` | Move the selection down. |
| `Enter` | Open the selected folder, or open the action menu for the selected file. |
| `Backspace` | Go to the parent folder. |
| `M` | Open the action menu for the selected item. |
| `N` | Create a new file or folder. |
| `C` | Open a Command Prompt or run a custom command. |
| `Page Up` | Move the selection up by 10 items. |
| `Page Down` | Move the selection down by 10 items. |
| `Home` | Select the first item. |
| `End` | Select the last item. |
| `Esc` | Exit FileSail. |

Keys inside dialogs:

| Dialog | Keys | Action |
|---|---|---|
| Input prompt | `Enter` | Submit the text. |
| Input prompt | `Esc` | Cancel the prompt. |
| Input prompt | `Left Arrow`, `Right Arrow` | Move the text cursor. |
| Input prompt | `Home`, `End` | Jump to the start or end of the text. |
| Input prompt | `Backspace`, `Delete` | Delete the character before or at the cursor. |
| Input prompt | `Ctrl+V` | Paste text from the clipboard. |
| Destination picker | `Up Arrow`, `Down Arrow` | Move between entries. |
| Destination picker | `Enter` or `Right Arrow` | Open a folder, select a drive, or activate the highlighted entry. |
| Destination picker | `U` | Use the displayed folder as the destination. |
| Destination picker | `Backspace` or `Left Arrow` | Go up one folder, or leave the drives list. |
| Destination picker | `T` | Type a destination path instead of browsing. |
| Destination picker | `Esc` | Cancel the copy or move. |
| Destination picker | `Page Up`, `Page Down`, `Home`, `End` | Move the selection quickly. |
| Action menu | `Up Arrow`, `Down Arrow` | Move between actions. |
| Action menu | `Enter` | Run the highlighted action. |
| Action menu | `Esc` | Close the menu. |
| Confirmation | `Left Arrow` or `Up Arrow` | Select **Yes**. |
| Confirmation | `Right Arrow` or `Down Arrow` | Select **No**. |
| Confirmation | `Y` or `N` | Answer Yes or No. |
| Confirmation | `Enter` | Confirm the highlighted answer. |
| Confirmation | `Esc` | Cancel (equivalent to No). |
| Properties / Info | `Enter`, `Esc`, or `Space` | Close the panel. |

In browse mode, `Esc` exits the application. In a dialog, `Esc` closes the dialog instead. `Ctrl+C` behaves the same as `Esc`.

### Mouse controls

| Action | Result |
|---|---|
| Click a folder or the `..` entry | Open it. |
| Click a file | Open the action menu for that file. |
| Click an action, a confirmation button, or **Close** | Activate it. |
| Click an entry in the destination picker | Open a folder or drive, go up, or activate **[ Use this folder ]**, **[ Type a path... ]**, or **[ Drives ]**. |
| Hover over a list item or menu action | Highlight it. |
| Mouse wheel in the file list | Move the selection by three items. |
| Mouse wheel in the destination picker | Move the selection by three items. |
| Mouse wheel in the action menu | Move the selection by one action. |

FileSail uses single clicks; a double-click is not required.

## File Operations

Most operations are available from the action menu. Select an item, press `M`, and choose an action. Clicking a file also opens its action menu.

| Operation | How to access it | Result |
|---|---|---|
| Open / Run | **Open / Run** in the menu, or `Enter` on a folder | Opens a folder, or opens a file with its Windows file association. |
| Copy | **Copy to...** in the menu | Opens the destination picker; copies the item into the chosen folder or path. |
| Move | **Move to...** in the menu | Opens the destination picker; moves the item into the chosen folder or path. |
| Rename | **Rename** in the menu | Renames the item in its current folder. |
| Delete | **Delete** in the menu | Permanently deletes the item recursively. |
| Create | `N`, or **Create New File / Folder** | Creates an empty file or a new folder. |
| Properties | **Properties / Info** | Shows item details in the side pane. |
| Command | `C` | Opens Command Prompt or runs a custom command. |

### Copy and move

1. Select the item and press `M`.
2. Choose **Copy to...** or **Move to...**.
3. The destination picker opens at the folder currently shown by FileSail.
   - Select a folder with the arrow keys or mouse, then press `Enter` (or click it) to open it.
   - Press `U` or select **[ Use this folder ]** to place the item in the displayed folder.
   - Press `Backspace` or `Left Arrow` to go up. Select **[ Drives ]** to choose another ready drive.
   - Press `T` or select **[ Type a path... ]** to type a destination path instead. For example, entering `renamed.txt` in the typed-path prompt places the item under that new name in the main file browser folder where you opened the action menu. While typing, use `Left`, `Right`, `Home`, `End`, `Delete`, `Backspace`, and `Ctrl+V` to paste.
   - Press `Esc` to cancel.
4. FileSail performs the operation and shows the result in the status bar. If validation or the operation fails, the picker stays open with the error so you can choose another destination or press `T` to correct the path.

Choosing the displayed folder places the item inside it with its current name. When you type a path:

- If the path is an existing folder, the item is placed inside it with its current name.
- Otherwise the path is used as the full target path, so the final part can rename the item.
- Relative typed paths are resolved against the main file browser folder where you opened the action menu, not the destination folder shown in the picker and not the folder where FileSail was launched. Environment variables such as `%USERPROFILE%` and a leading `~` are expanded.
- FileSail rejects a destination that is the same as the source, a folder copy or move into the folder itself, or a path whose parent folder does not exist.

Merge and overwrite behavior:

- Copying a folder into a folder that already contains a folder with the same name merges them instead of creating an extra nested folder. Files with the same name are overwritten, and other files already in the destination are kept.
- Moving a folder into a folder that already contains a folder with the same name also merges them, then removes the source folder.
- Copying or moving a file onto an existing file replaces it, including read-only destination files.
- Copy and move use force semantics and do not ask for a separate overwrite confirmation.

Moving a folder to a new destination on the same drive moves it directly. When merging folders or moving a folder to another drive, FileSail copies the contents to the destination and then removes the source after the copy completes without error. If removing the source fails after copying, FileSail reports the error and leaves both the copied data and the original in place. If a copy fails partway through, a partial destination may remain; check the destination and remove partial copies manually if needed.

Symbolic links and directory junctions are not followed during recursive folder copy or move; FileSail stops with an error instead of risking loops or duplicate data. Selecting a symbolic link or junction itself as the item to copy or move is also rejected.

The interface does not display transfer progress and cannot cancel a copy or move once it has started. Wait for the operation to finish.

### Delete

1. Select the item and press `M`.
2. Choose **Delete**.
3. Choose **Yes** to confirm, or **No** to cancel.

Deletion is permanent. FileSail does not use the Recycle Bin, does not keep an undo history, and deletes folders and their contents recursively. Read-only attributes are forced, but files that are in use or protected by permissions may still fail to delete.

> **Before deleting anything important:** verify the selected item, check the current folder in the header, close programs that may be using the file, and keep a separate backup. During recovery work, do not delete the originals until you have verified the copies.

### Rename

1. Select the item and press `M`.
2. Choose **Rename**.
3. Enter the new name and press `Enter`, or press `Esc` to cancel.

The new name must not already exist in the folder and cannot contain path separators or invalid Windows filename characters.

### Create a file or folder

Press `N`, or choose **Create New File / Folder** from the action menu. The input prompt accepts these forms:

| Input | Result |
|---|---|
| `report.txt` | Creates a file named `report.txt`. |
| `f:report.txt` or `f=report.txt` | Creates a file named `report.txt`. |
| `file report.txt` | Creates a file named `report.txt`. |
| `d:Projects` or `d=Projects` | Creates a folder named `Projects`. |
| `folder Projects` or `dir Projects` | Creates a folder named `Projects`. |

The default is a file. The new item is created in the folder currently shown by FileSail. Names must be a single item name without path separators or invalid Windows filename characters. Creation fails if an item with that name already exists.

### Properties / Info

The properties panel shows:

- Name.
- Full path.
- Item type (file or directory).
- Size, in a readable form and in bytes, for files.
- Creation timestamp.
- Last modification timestamp.
- File attributes.
- Owner, when Windows makes the owner information available.

Owner information may be unavailable because of permissions. Close the panel with `Enter`, `Esc`, `Space`, or the **Close** action.

### Command Prompt and custom commands

Press `C` to open the command input:

- Leave the input empty and press `Enter` to open a new Command Prompt in the folder currently shown by FileSail.
- Enter a command and press `Enter` to run `cmd.exe /k <command>` in a new Command Prompt window with the current folder as its working directory.

The new window stays open so you can read the output. FileSail does not capture or display that output itself. Custom commands run with your Windows account permissions; they can perform any action that you can perform in Command Prompt, including deleting files. Do not run commands you do not understand.

## Safety and Data Protection

FileSail performs real filesystem changes. It does not provide a transaction log, an undo history, or a Recycle Bin.

### Your files, your control

FileSail works with the files and folders you select, using Windows file APIs and your Windows account permissions. It does not upload files, synchronize them to a service, or make copies on its own. Your files remain under your control, and so do the decisions about where they go and what gets deleted.

FileSail is a file management utility, not a substitute for a dedicated backup solution. For important data, maintaining a separate backup is strongly recommended.

### Before you delete

- Confirm the item name and the current folder shown in the header.
- Open **Properties / Info** and check the path and timestamps when you are unsure.
- Close programs that may be using the file.
- Remember that deletion is recursive and permanent.
- Keep a separate copy of anything important.
- During recovery work, verify every copied file before removing an original.

### Safe copy and move

- Relative typed destination paths resolve against the main file browser folder and are checked before starting. The destination picker header shows the folder that will receive the item.
- Check the destination drive letter before starting.
- Make sure the destination has enough free space. File system limits, such as FAT32's per-file size limit, still apply.
- Copy first, verify the copy, and only then delete the original.
- Moving or merging a directory copies it and then removes the original; prefer copying and verifying manually for important data.
- Do not interrupt a copy, move, or delete. The interface does not provide progress or cancellation once the operation starts.
- Expect existing files to be overwritten during a copy or move, because the operations use force semantics and do not ask for a second overwrite confirmation.
- If a copy or move fails partway through, inspect the destination for partial files before retrying or deleting anything.

Always verify copied files before removing the originals.

### Overwriting and permissions

Copy and move operations can overwrite existing files, and copying or moving a folder onto an existing same-name folder merges their contents. There is no separate overwrite prompt after the destination is chosen.

FileSail inherits the permissions of the Windows user running it. It does not elevate privileges, change NTFS permissions, bypass BitLocker, or unlock protected files. Operations on system folders or files owned by another account may fail.

### Uninstalling safely

The uninstaller only removes `filesail.bat`, `VERSION`, and `assets\logo.ico` from the recorded installation folder when their SHA-256 hashes match the installed release (with a conservative content check when uninstalling an older registration). Modified files and any unrelated files are left untouched. The `assets` folder and installation folder are removed only when empty, and the recorded shortcut is deleted only when it is still inside a Desktop folder. Reinstalling downloads the latest verified release files again and atomically replaces those three files; it does not clean other files from the folder.

### Confirmations and encryption

**Copy to...** and **Move to...** run as soon as you choose a destination folder or submit a typed path, and **Rename** runs as soon as you submit the new name. Delete asks for confirmation, but there is no Recycle Bin or undo. FileSail has no password prompt or access-control system.

FileSail does not encrypt files and does not store encrypted copies. Use Windows permissions, BitLocker, or an encrypted container to protect sensitive data from other users.

### Important safety notes

- Deletion is permanent and recursive; there is no Recycle Bin or undo.
- Copy and move can overwrite files without a second confirmation.
- Long operations block the interface and cannot be cancelled.
- Custom commands can perform arbitrary actions with your account permissions.
- External drives can be slow, disconnect, or run out of space; verify the destination before starting.
- The uninstaller only removes FileSail files that match their recorded SHA-256 hashes and removes folders only if they are empty.
- FileSail does not bypass permissions, BitLocker, or account controls.
- FileSail is not a data recovery product and cannot recover files that were already deleted or overwritten.

## Privacy and Security

### Local operation and telemetry

The FileSail application contains no telemetry, analytics, advertising, account, or networking code. It reads and writes files locally using Windows APIs and does not upload files or contact a FileSail service.

The installer is the only FileSail component that uses the network. It connects over HTTPS to GitHub at `github.com` and GitHub release-asset hosts (`*.githubusercontent.com`) to download the latest published release's `SHA256SUMS.txt`, `VERSION`, `filesail.bat`, and `logo.ico` from `https://github.com/gamermuntahi/FileSail/releases/latest`. It verifies every downloaded file against the release SHA-256 manifest and sends no files or personal information to any service. Downloads from other hosts or over plain HTTP are rejected.

If you open a network path or run a command that uses the network, Windows and the programs you launch handle that connection; FileSail itself does not provide a network browser.

### Temporary files

The launcher extracts its embedded PowerShell engine to a uniquely named script in `%TEMP%`, runs it, and deletes it after the application exits. The temporary file is named `filesail_<random>.ps1`.

If FileSail is terminated abnormally, a `filesail_*.ps1` file may remain in `%TEMP%`. You can delete it after closing FileSail.

### Installer changes

During installation, the installer downloads the latest published release assets from GitHub, verifies them against the release `SHA256SUMS.txt`, and writes only these application files to the chosen folder:

- `filesail.bat`, `VERSION`, and `assets\logo.ico` in the installation folder.
- Optionally, the installation folder in PATH (user PATH for a current-user install; machine PATH for an all-users install).
- Optionally, a Desktop shortcut named `FileSail.lnk` (the current user's Desktop, or the Common Desktop for an all-users install).
- Installation details under `HKEY_CURRENT_USER\Software\FileSail` for a current-user install or `HKEY_LOCAL_MACHINE\Software\FileSail` for an all-users install, including the downloaded application version, installer version, source URLs, and the SHA-256 hashes of the three installed files.

Installation is transactional: verified files are written to temporary files and atomically moved into place, then re-hashed on disk. If a write, PATH update, shortcut, or registry update fails, the installer rolls back the installation files, PATH, shortcut, and registry settings. The installer embeds an `asInvoker` manifest and never requests elevation automatically. It does not create a Start menu entry, a Windows service, a driver, a scheduled task, or an entry in Apps & Features. FileSail does not include an automatic background update mechanism; run the installer again to download and install the latest release. Uninstalling does not use the network.

### Code signing and distribution

The provided installer executables are not Authenticode-signed. They include complete FileSail metadata and an `asInvoker` manifest, download only SHA-256-verified release assets over HTTPS, and avoid recursive folder deletion and automatic elevation. However, Windows SmartScreen may still display an unknown-publisher warning because SmartScreen reputation and publisher identity depend on a trusted code-signing certificate. That cannot be eliminated at zero cost; a self-signed certificate would not be trusted by Windows and is not used. If you are not certain that a copy came from the official repository or another trusted source, do not run it. You can verify a downloaded installer's SHA-256 hash against the hash published on the release page or `SHA256SUMS.txt`:

```powershell
Get-FileHash .\FileSailInstaller.exe -Algorithm SHA256
```

You can also build the installers from the source in this repository, and optionally sign them with an existing trusted certificate using `-SignThumbprint` as described in [Building from source](#building-from-source).

Some security products may also scrutinize FileSail because the application is a batch launcher that extracts and runs a PowerShell script with inline C#. The installer does not try to hide that behavior or bypass any Windows protection.

### Encryption

FileSail does not have a password prompt, does not encrypt files, and is not a substitute for Windows access controls. It does not store encrypted copies.

## Using FileSail During Windows Problems

This is a **secondary** use case, not the primary purpose of FileSail. FileSail is an everyday file manager; it is not a dedicated recovery tool.

### When it may help

FileSail may be useful when:

- Windows starts, but the normal desktop, Start menu, or File Explorer is unusable.
- You can open a Command Prompt, for example through Task Manager's **File > Run new task** command.
- The files you need are readable from that Windows session.
- You have another drive or USB storage device with enough free space.

In that situation, FileSail can provide a keyboard- and mouse-driven file browser so you can copy important files to another drive without typing individual copy commands.

### When it cannot help

FileSail cannot help when:

- Windows cannot start at all. FileSail runs inside Windows and cannot run before Windows is available.
- You are in a Windows Recovery Environment (WinRE) or WinPE environment that does not provide Windows PowerShell 5.1 and the required .NET Framework. FileSail has not been tested in WinRE or WinPE and is not a bootable recovery tool.
- The files were already deleted, formatted, or overwritten. FileSail is not a data recovery program.
- The drive is encrypted and locked, or your account does not have permission to read the files.
- The storage device is failing. Stop using it and consider professional data recovery instead of writing more data to it.

FileSail does not bypass BitLocker, NTFS permissions, account protections, or locked files.

### Emergency-use steps

1. Obtain FileSail. If it is not already installed, download it on another computer and copy the `FileSail` folder to a USB drive.
2. Open a Command Prompt in the affected Windows session. For example, press `Ctrl+Shift+Esc`, choose **File > Run new task**, type `cmd`, and press `Enter`.
3. Run FileSail from its folder. If it is installed and on PATH, run `filesail`. Otherwise, run the full path to `filesail.bat`. If you are using a USB drive, check its drive letter first.
4. Navigate to the files you need. Copy rather than move whenever possible.
5. Connect the destination drive and note its drive letter.
6. Select an item, press `M`, and choose **Copy to...**. In the destination picker, select **[ Drives ]** to reach the destination drive, or press `T` and type an absolute destination path such as `E:\Rescue` (or choose a folder in the picker and press `U`).
7. Wait for the operation to finish. There is no progress bar; do not close the window or remove the drive while files are being written.
8. Verify the copied files by opening them or comparing their sizes. Only then consider removing the originals; keeping the originals until the data is secured is safer.
9. If a file cannot be copied because it is locked or protected, close the program using it or use an appropriate offline recovery tool.

### Additional requirements for emergency use

- A working Windows session with Command Prompt and Windows PowerShell 5.1.
- Permission to read the source files.
- An unlocked destination drive with enough free space.
- A separate backup or recovery plan for data that is too important to risk.

If Windows will not boot at all, use a separate bootable recovery environment or seek professional help. FileSail is not a substitute for either.

## How It Works

FileSail uses a small hybrid architecture:

1. The batch launcher reads its own source file.
2. It finds the embedded PowerShell section and extracts it to a temporary `.ps1` file in `%TEMP%`.
3. It starts Windows PowerShell with `-NoProfile -ExecutionPolicy Bypass -STA -File`.
4. The PowerShell engine compiles the inline C# with `Add-Type`.
5. The C# layer calls the Win32 Console API to read keyboard and mouse events and to render a double-buffered character grid, writing only rows that changed.
6. The PowerShell layer manages navigation, the action menu, prompts, file operations, and the properties panel.
7. On exit, FileSail restores the console input mode, clears the screen, removes the temporary script, and releases the console icon handles.

The console icon is loaded from `assets\logo.ico` when that file is present in the `assets` folder beside the batch file. If the file is missing, FileSail continues with the default console icon.

The installers are C# applications. The graphical installer uses Windows Forms; the console installer uses a text menu. Both require an internet connection during installation and download the latest published release assets (`SHA256SUMS.txt`, `VERSION`, `filesail.bat`, and `logo.ico`) from `https://github.com/gamermuntahi/FileSail/releases/latest` over HTTPS, allowing only GitHub and GitHub release-asset hosts. They strictly parse `SHA256SUMS.txt`, download each file with size limits, verify its SHA-256 hash, validate the ICO structure, and cross-check that `VERSION` matches the embedded fallback version in `filesail.bat` before touching the installation folder. Verified files are written atomically, re-hashed on disk, and rolled back on failure. On success they optionally update PATH, create the shortcut with native `IShellLinkW`/`IPersistFile` COM calls, and record the installation, source URLs, and file hashes under `HKEY_CURRENT_USER\Software\FileSail` (current user) or `HKEY_LOCAL_MACHINE\Software\FileSail` (all users). They do not embed or install an offline copy of the application.

## Versioning

FileSail uses [Semantic Versioning](https://semver.org/) in the form `MAJOR.MINOR.PATCH`:

- `FileSail/VERSION` is the source-of-truth version number for the current release.
- `CHANGELOG.md` records the changes for every release, including the original `1.0.0` release.
- Release tags use `vMAJOR.MINOR.PATCH` (for example, `v1.1.5`). The original `1.0.0` release used the legacy tag `FileSail`.
- The installers show their own version and the version downloaded from GitHub, and record both in the registry.
- The FileSail application reads `VERSION` from its own folder or the parent repository folder, falling back to a version embedded in `filesail.bat`, and shows it in the console window title and the header bar.
- The build script validates `FileSail/VERSION`, checks that the embedded fallback in `filesail.bat` matches, writes complete assembly metadata (including file and product version), and generates `FileSail/SHA256SUMS.txt` for the release assets.

## Project Structure

```text
filesail/  (repository root)
│
├── FileSail/
│   ├── app/
│   │   ├── assets/
│   │   │   ├── logo.jpeg
│   │   │   ├── logo.ico
│   │   │   └── logo-mark.png
│   │   └── filesail.bat
│   ├── installerBuilder/
│   │   ├── build_assets.ps1
│   │   ├── build_installer.ps1
│   │   ├── Installer.cs
│   │   ├── InstallerCLI.cs
│   │   ├── InstallerCommon.cs
│   │   └── Installer.manifest
│   ├── FileSailInstaller.exe
│   ├── FileSailInstallerCLI.exe
│   ├── SHA256SUMS.txt
│   └── VERSION
│
├── .gitattributes
├── .gitignore
├── CHANGELOG.md
├── LICENSE
└── README.md
```

- `FileSail/app/filesail.bat` — the application launcher and embedded PowerShell interface.
- `FileSail/VERSION` — the current Semantic Versioning version number.
- `FileSail/app/assets/logo.jpeg` — the source logo used by the README and the asset generator.
- `FileSail/app/assets/logo.ico` — the multi-size icon used by the installer and the console window.
- `FileSail/app/assets/logo-mark.png` — the header image embedded in the graphical installer.
- `FileSail/installerBuilder/build_assets.ps1` — regenerates the icon and header image from `logo.jpeg`.
- `FileSail/installerBuilder/build_installer.ps1` — builds both installer executables, injects complete metadata and the `asInvoker` manifest, supports optional signing with a trusted existing certificate, validates metadata, and generates `SHA256SUMS.txt`.
- `FileSail/installerBuilder/Installer.cs` — graphical installer source.
- `FileSail/installerBuilder/InstallerCLI.cs` — console installer source.
- `FileSail/installerBuilder/InstallerCommon.cs` — shared online download, SHA-256 verification, transactional install, safe uninstall, PATH, registry, and shortcut code.
- `FileSail/installerBuilder/Installer.manifest` — Windows application manifest (`asInvoker`, supported Windows versions, DPI awareness, Common Controls v6).
- `FileSail/FileSailInstaller.exe` — graphical installer.
- `FileSail/FileSailInstallerCLI.exe` — console installer.
- `FileSail/SHA256SUMS.txt` — SHA-256 checksums for all release assets; downloaded by the installer to authenticate app files.
- `CHANGELOG.md` — release history for every assigned version.

## Limitations

### Navigation

- The main browser has no drive picker, address bar, or "go to path" command. Start it from the drive or folder you want to browse. The copy and move destination picker can list ready drives and open folders.
- There is no search, filter, tab, or multi-select support.
- Sorting is fixed: directories first, then files, each sorted by name.
- There is no network browser. You can work with a path only if Windows can access it.

### Copy, move, and delete

- Deletion is permanent; there is no Recycle Bin or undo.
- Copy and move can overwrite existing files without a separate overwrite confirmation. Folder copies and moves merge into an existing same-name folder.
- Symbolic links and directory junctions are not followed during recursive folder copy or move.
- Copy, move, and delete operations do not show progress and cannot be cancelled from the interface.
- A failed copy or move can leave partial files in the destination; check the destination before retrying or deleting anything.
- Files that are in use, locked, or protected by permissions may not be copied or deleted.
- There is no file preview, text editor, archive tool, or built-in checksum verification.

### Security

- FileSail has no password prompt and does not encrypt files or store encrypted copies.
- **Copy to...**, **Move to...**, **Rename**, and **Create** run immediately once you choose a destination or submit the input; only Delete asks for confirmation.
- FileSail does not elevate privileges, bypass permissions, bypass BitLocker, or recover deleted data.
- Custom commands run with your account permissions.

### Platform and installer

- This documentation was verified on Windows 10 22H2 (64-bit). Windows 11, older Windows versions, and 32-bit Windows were not tested.
- The launcher uses Windows PowerShell 5.1. PowerShell 7 is not used even if it is installed.
- FileSail has not been tested in Windows Recovery Environment or WinPE.
- The installer executables are not Authenticode code-signed, so SmartScreen may still warn about an unknown publisher even though the executables have complete metadata and an `asInvoker` manifest.
- Installation requires an internet connection and downloads SHA-256-verified release assets from GitHub; uninstalling works offline. If the latest release is missing required assets or the checksums do not match, installation fails safely without changing the installation.
- The installer records current-user settings under `HKEY_CURRENT_USER\Software\FileSail` and all-users settings under `HKEY_LOCAL_MACHINE\Software\FileSail`, so uninstalling requires the same Windows account (current user) or administrator rights (all users).
- The installer creates a Desktop shortcut for the current user or a Common Desktop shortcut for all users, but no Start menu entry and no Apps & Features entry; uninstall with the installer or console installer.
- The installer never requests elevation automatically; all-users installation requires starting it with **Run as administrator**.
- There is no automatic background update mechanism; rerun the installer to update from the latest published GitHub release.

## Troubleshooting

| Problem | What to check |
|---|---|
| `filesail` is not recognized | PATH integration was not selected during installation, or the current Command Prompt was opened before PATH changed. Open a new Command Prompt, or run `filesail.bat` by its full path. |
| FileSail closes immediately | Run it from a Command Prompt so you can see the error. Make sure `powershell.exe` is available and that antivirus or AppLocker is not blocking the script. |
| Windows SmartScreen blocks the installer | The executables are not digitally signed. Improved metadata and the `asInvoker` manifest fix genuine warning causes, but SmartScreen reputation still requires a trusted code-signing certificate. Verify the SHA-256 against the release page or `SHA256SUMS.txt`. If you trust the source and hash, use **More info > Run anyway**. Do not disable system-wide security features just to run an unknown copy. |
| The installer will not start | Confirm that .NET Framework 4.0 or later is available. Check whether antivirus or application-control policy is blocking the executable. |
| Install fails with a network error | An internet connection is required to install FileSail. Check the connection, proxy, or firewall. The installer must reach `github.com` and GitHub release-asset hosts (`*.githubusercontent.com`) to download the latest release's `SHA256SUMS.txt`, `VERSION`, `filesail.bat`, and `logo.ico` from `https://github.com/gamermuntahi/FileSail/releases/latest`; nothing is installed when a download fails. If the error says the latest release does not contain an asset, the release is missing a required upload. |
| Install fails with a SHA-256 or release consistency error | A downloaded file did not match the release `SHA256SUMS.txt`, or `VERSION` and `filesail.bat` reported different versions. Installation is cancelled before any files are written. Check for a proxy or network interference, confirm the release assets on GitHub, and do not bypass verification. |
| "Cannot open file" | The file may have no associated application, may be blocked by permissions, or may be in use. Try opening it from Windows Explorer or Command Prompt to confirm the cause. |
| Copy or move fails | Check the destination folder, drive letter, free space, and permissions. In the destination picker, use **[ Drives ]** for another drive, or press `T` to type a full path. A typed destination's parent folder must already exist, and the source and destination cannot be the same. Moving or merging a directory copies it and then deletes the original; prefer copying and verifying manually for important data. Symbolic links and junctions are not followed. |
| Delete fails | The file may be in use or protected by permissions. Close the program using it and check the file's security settings. |
| A long operation appears frozen | FileSail performs the operation synchronously and does not draw progress. Wait for it to finish instead of closing the window. |
| The FileSail icon is missing | Keep `assets\logo.ico` in the `assets` folder beside `filesail.bat`, or reinstall FileSail so the installer downloads the icon. |
| The console display is truncated | Enlarge the console window. Very narrow windows truncate long paths and file names. |
| All-users installation is unavailable | Start the installer with **Run as administrator**, or use the current-user option. |
| Uninstall says no installation was found | Current-user registration is per Windows user under `HKCU\Software\FileSail`; run the uninstaller from the account that installed FileSail. For an all-users install, run as administrator with `/scope:machine`. |
| Uninstall left the installation folder | The uninstaller preserves modified or unrelated files and only removes empty folders. Check the remaining files and delete them manually only if appropriate. |
| Temporary scripts remain in `%TEMP%` | FileSail was probably terminated abnormally. After closing FileSail, delete the leftover `filesail_*.ps1` files. |

## License

This project is licensed under the MIT License.

See the [LICENSE](LICENSE) file for the full license text and copyright notice.

## Credits

**Maintainer:** SM Abdullahil Muntahi ([@gamermuntahi](https://github.com/gamermuntahi))

**Repository:** [https://github.com/gamermuntahi/FileSail](https://github.com/gamermuntahi/FileSail)

FileSail is built with Windows Batch, Windows PowerShell, C#, the Win32 Console API, and Windows Forms for the graphical installer. No third-party libraries are bundled.

---

*FileSail — a straightforward, interactive file manager for Windows.*
