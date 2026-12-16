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
- [Project Structure](#project-structure)
- [Limitations](#limitations)
- [Troubleshooting](#troubleshooting)
- [License](#license)
- [Credits](#credits)

## Overview

FileSail is a portable Windows application delivered as a single batch file. It runs an embedded Windows PowerShell engine with inline C# and uses the Win32 Console API to draw its interface and read keyboard and mouse input. No third-party libraries are required.

The application opens in the folder where it was launched. It does not have an address bar, a drive picker, or a search box. To work on another drive, start FileSail from that drive or from a folder on it (see [Starting FileSail](#starting-filesail)).

| FileSail is | FileSail is not |
|---|---|
| An interactive terminal file manager | A backup, synchronization, or version-control tool |
| A portable batch-file application | A bootable recovery environment or a WinPE replacement |
| A local tool that runs with your Windows account permissions | A way to bypass permissions, BitLocker, or account controls |
| A file manager with a basic password gate for some actions | An encrypted vault or a security boundary |

## Features

### User interface

- A console-based text user interface with a header, file list, hint bar, and status bar.
- Keyboard and mouse navigation.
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

Select an item and press `M` (or click a file) to open the action menu. The available actions depend on the selected item:

- Open / Run
- Copy / Move
- Rename
- Delete
- Properties / Info
- Create New File / Folder
- Cancel

The `..` parent entry only offers **Open**.

### Command shell

- Open a new Command Prompt (`cmd.exe`) in the folder currently shown by FileSail.
- Run a custom command in a new Command Prompt window with that folder as its working directory.

### Password-gated actions

Copy/Move and Delete require a password before the operation continues. Deletion also requires a separate confirmation.

> **Important:** The password is a basic application-level safeguard, not a security boundary. It is hardcoded in the source, is not encrypted, and must not be relied on to protect sensitive files. See [Password limitations](#password-limitations).

### Installer

- A graphical installer (`FileSailInstaller.exe`) with folder selection, current-user or all-users scope, PATH integration, a Desktop shortcut, and an optional launch after installation.
- A console installer (`FileSailInstallerCLI.exe`) with interactive and scripted modes.
- Uninstall support that removes the recorded shortcut, PATH entry, installation folder, and registry settings.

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
- Administrator rights only for an all-users installation. A current-user installation does not require administrator rights.
- The installer executables are not digitally signed, so Windows SmartScreen may display a warning.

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
2. Choose an installation folder.
3. Select **Current user** or **All users**. All-users installation requires administrator rights.
4. Choose whether to add FileSail to PATH, create a Desktop shortcut, and launch FileSail after installation.
5. Click **Install**.

The suggested installation folder is:

- `%ProgramFiles%\FileSail` when the installer is running with administrator rights.
- `%LOCALAPPDATA%\FileSail` otherwise.

You can change the folder before installing.

The installed layout is:

```text
<install folder>\
├── filesail.bat
└── assets\
    └── logo.ico
```

Reinstalling overwrites `filesail.bat` and `assets\logo.ico`; it does not remove other files already in the folder.

> **Important:** The uninstaller recursively deletes the entire installation folder when `filesail.bat` is present. Install FileSail in a dedicated folder, not in a folder that contains unrelated files. See [Uninstalling safely](#uninstalling-safely).

### Uninstalling

Use one of these methods:

- Open `FileSailInstaller.exe` and click **Uninstall**.
- Run the console installer with `/uninstall`:

  ```cmd
  FileSailInstallerCLI.exe /uninstall
  ```

The uninstaller removes:

- The Desktop shortcut recorded at installation time.
- The installation folder from PATH.
- The installation folder, including `filesail.bat` and `assets\logo.ico`, if `filesail.bat` is present.
- The `HKEY_CURRENT_USER\Software\FileSail` registry key.

Installation details are stored per Windows user under `HKEY_CURRENT_USER\Software\FileSail`, even for an all-users installation. Run the uninstaller from the same Windows account that installed FileSail. If `filesail.bat` is missing from the folder, the uninstaller does not delete the folder; remove it manually after checking its contents.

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
| `/scope:machine` | Install for all users. Requires administrator rights. |
| `/nopath` | Do not add the installation folder to PATH. `/noppath` is also accepted as an alias. |
| `/noshortcut` | Do not create the Desktop shortcut. |
| `/silent` | Suppress normal console output. |
| `/help` | Show help. `-h` and `/?` are also accepted. |

The graphical `FileSailInstaller.exe` accepts the same command-line options. When arguments are supplied, it runs without showing the main installer window. Help is shown in a message box. Installation errors also appear in a message box unless `/silent` is used. Unknown arguments are rejected with an error; the console installer also prints its help text.

For an all-users installation, run the command from an elevated Command Prompt or start the executable with **Run as administrator**.

### Building from source

The build requires Windows, Windows PowerShell 5.1, and the .NET Framework C# compiler (`csc.exe`). From the repository root, run:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\FileSail\installerBuilder\build_installer.ps1
```

The build script:

1. Regenerates `FileSail\app\assets\logo.ico` and `FileSail\app\assets\logo-mark.png` from `logo.jpeg`.
2. Embeds `filesail.bat` and the icon into both executables, and the header image into the graphical installer.
3. Builds `FileSail\FileSailInstaller.exe` and `FileSail\FileSailInstallerCLI.exe`.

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

- A header showing the current folder.
- A hint bar with the main shortcuts.
- A file list with `TYPE`, `NAME`, and `SIZE` columns. Folders are marked `[DIR]`, and the `..` entry opens the parent folder.
- A status bar showing the selected item and the latest status message.
- A side pane for the action menu, input prompts, confirmations, and properties.

### Keyboard controls

| Key | Action in browse mode |
|---|---|
| `Up Arrow` | Move the selection up. |
| `Down Arrow` | Move the selection down. |
| `Enter` | Open the selected folder or file. |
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
| Input prompt | `Backspace` | Delete the last character. |
| Action menu | `Up Arrow`, `Down Arrow` | Move between actions. |
| Action menu | `Enter` | Run the highlighted action. |
| Action menu | `Esc` | Close the menu. |
| Confirmation | `Left Arrow` or `Up Arrow` | Select **Yes**. |
| Confirmation | `Right Arrow` or `Down Arrow` | Select **No**. |
| Confirmation | `Y` or `N` | Answer Yes or No. |
| Confirmation | `Enter` | Confirm the highlighted answer. |
| Confirmation | `Esc` | Cancel (equivalent to No). |
| Properties / Info | `Enter`, `Esc`, or `Space` | Close the panel. |

In browse mode, `Esc` exits the application. In a dialog, `Esc` closes the dialog instead.

### Mouse controls

| Action | Result |
|---|---|
| Click a folder or the `..` entry | Open it. |
| Click a file | Open the action menu for that file. |
| Click an action, a confirmation button, or **Close** | Activate it. |
| Hover over a list item or menu action | Highlight it. |
| Mouse wheel in the file list | Move the selection by three items. |
| Mouse wheel in the action menu | Move the selection by one action. |

FileSail uses single clicks; a double-click is not required.

## File Operations

Most operations are available from the action menu. Select an item, press `M`, and choose an action. Clicking a file also opens its action menu.

| Operation | How to access it | Result |
|---|---|---|
| Open / Run | `Enter`, or **Open / Run** in the menu | Opens a folder, or opens a file with its Windows file association. |
| Copy | **Copy / Move** in the menu | Copies the item to a destination path. |
| Move | **Copy / Move** with an `m:` destination prefix | Moves the item to a destination path. |
| Rename | **Rename** in the menu | Renames the item in its current folder. |
| Delete | **Delete** in the menu | Permanently deletes the item recursively. |
| Create | `N`, or **Create New File / Folder** | Creates an empty file or a new folder. |
| Properties | **Properties / Info** | Shows item details in the side pane. |
| Command | `C` | Opens Command Prompt or runs a custom command. |

### Copy and move

1. Select the item and press `M`.
2. Choose **Copy / Move**.
3. Enter the password.
4. Enter a destination path. Press `Enter` to continue, or `Esc` to cancel.

Destination behavior:

- The default action is **copy**.
- Prefix the destination with `m:` to **move** instead, for example `m: D:\Archive`.
- If the destination is an existing folder, the item is placed inside it with its current name.
- If the destination includes a file name, that name is used.
- Copy uses recursive copying and a force flag, so it can overwrite existing files without a separate overwrite confirmation.
- Move also uses a force flag.

Use an absolute destination path. Relative paths are resolved against the directory where FileSail was launched, not the folder currently shown in the header. This matters if you navigate to another folder before copying.

Moving a directory to a different drive may fail. In that case, copy the directory, verify the copy, and then delete the original manually.

The interface does not display transfer progress and cannot cancel a copy or move once it has started. Wait for the operation to finish.

### Delete

1. Select the item and press `M`.
2. Choose **Delete**.
3. Enter the password.
4. Choose **Yes** to confirm, or **No** to cancel.

Deletion is permanent. FileSail does not use the Recycle Bin, does not keep an undo history, and deletes folders and their contents recursively. Read-only attributes are forced, but files that are in use or protected by permissions may still fail to delete.

> **Before deleting anything important:** verify the selected item, check the current folder in the header, close programs that may be using the file, and keep a separate backup. During recovery work, do not delete the originals until you have verified the copies.

### Rename

1. Select the item and press `M`.
2. Choose **Rename**.
3. Enter the new name and press `Enter`, or press `Esc` to cancel.

Rename does not require a password. The new name must not already exist in the folder.

### Create a file or folder

Press `N`, or choose **Create New File / Folder** from the action menu. The input prompt accepts these forms:

| Input | Result |
|---|---|
| `report.txt` | Creates a file named `report.txt`. |
| `f:report.txt` or `f=report.txt` | Creates a file named `report.txt`. |
| `file report.txt` | Creates a file named `report.txt`. |
| `d:Projects` or `d=Projects` | Creates a folder named `Projects`. |
| `folder Projects` or `dir Projects` | Creates a folder named `Projects`. |

The default is a file. The new item is created in the folder currently shown by FileSail. Creation fails if an item with that name already exists. Creating an item does not require a password.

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

The new window stays open so you can read the output. FileSail does not capture or display that output itself. Custom commands run with your Windows account permissions and are **not** password-protected; they can perform any action that you can perform in Command Prompt, including deleting files. Do not run commands you do not understand.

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

- Use an absolute destination path. Relative paths are resolved against FileSail's launch directory, not the folder currently displayed.
- Check the destination drive letter before starting.
- Make sure the destination has enough free space. File system limits, such as FAT32's per-file size limit, still apply.
- Copy first, verify the copy, and only then delete the original.
- Avoid moving directories across drives; copy them instead.
- Do not interrupt a copy, move, or delete. The interface does not provide progress or cancellation once the operation starts.
- Expect existing files to be overwritten during a copy or move, because the operations use a force flag and do not ask for a second overwrite confirmation.

Always verify copied files before removing the originals.

### Overwriting and permissions

Copy and move operations can overwrite existing files. There is no separate overwrite prompt after the destination is entered.

FileSail inherits the permissions of the Windows user running it. It does not elevate privileges, change NTFS permissions, bypass BitLocker, or unlock protected files. Operations on system folders or files owned by another account may fail.

### Uninstalling safely

> **Important:** The uninstaller recursively deletes the entire installation folder when `filesail.bat` is present in it. Choose a dedicated installation folder and do not place unrelated files there.

Reinstalling overwrites `filesail.bat` and `assets\logo.ico`. It does not clean other files from the folder. The uninstaller also removes the PATH entry and the shortcut recorded at installation time.

### Password limitations

Copy/Move and Delete require a password. That password:

- Is hardcoded in `filesail.bat` (the `$script:safeModePassword` value).
- Is case-sensitive.
- Is displayed in plain text as you type; the input field is not masked.
- Is also displayed in the graphical installer's Help window.
- Is not encrypted and is not stored as a password hash.

The password is an accidental-action deterrent, not a security control. Anyone with access to the source files or the installer Help can learn it. Rename, Create, and custom commands are not password-protected.

FileSail does not encrypt files. Do not use its password gate to protect sensitive data from other users. Use Windows permissions, BitLocker, or an encrypted container for that purpose.

### Important safety notes

- Deletion is permanent and recursive; there is no Recycle Bin or undo.
- Copy and move can overwrite files without a second confirmation.
- Long operations block the interface and cannot be cancelled.
- Custom commands can perform arbitrary actions with your account permissions.
- External drives can be slow, disconnect, or run out of space; verify the destination before starting.
- The uninstaller deletes the installation folder recursively.
- FileSail does not bypass permissions, BitLocker, or account controls.
- FileSail is not a data recovery product and cannot recover files that were already deleted or overwritten.

## Privacy and Security

### Local operation and telemetry

The FileSail scripts and installers contain no telemetry, analytics, advertising, account, or networking code. FileSail reads and writes files locally using Windows APIs. It does not upload files or contact a FileSail service.

If you open a network path or run a command that uses the network, Windows and the programs you launch handle that connection; FileSail itself does not provide a network browser.

### Temporary files

The launcher extracts its embedded PowerShell engine to a uniquely named script in `%TEMP%`, runs it, and deletes it after the application exits. The temporary file is named `filesail_<random>.ps1`.

If FileSail is terminated abnormally, a `filesail_*.ps1` file may remain in `%TEMP%`. You can delete it after closing FileSail.

### Installer changes

The installers write only the files and settings needed for the installation:

- `filesail.bat` and `assets\logo.ico` in the chosen installation folder.
- Optionally, the installation folder in PATH.
- Optionally, a Desktop shortcut named `FileSail.lnk`.
- Installation details in `HKEY_CURRENT_USER\Software\FileSail`.

The installer does not create a Start menu entry, a Windows service, a driver, or a scheduled task. It does not include an automatic update mechanism.

### Code signing and distribution

The provided installer executables are not digitally signed. Windows SmartScreen may warn that the publisher is unknown. If you are not certain that a copy came from the official repository or another trusted source, do not run it. You can also build the installers from the source in this repository.

### Password and encryption

FileSail's password gate is described in [Password limitations](#password-limitations). It is not encryption, and it is not a substitute for Windows access controls. The application does not encrypt files or store encrypted copies.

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
6. Select an item, press `M`, choose **Copy / Move**, enter the password, and provide an absolute destination path such as `E:\Rescue`.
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
5. The C# layer calls the Win32 Console API to read keyboard and mouse events and to write characters and colors directly to the console buffer.
6. The PowerShell layer manages navigation, the action menu, prompts, file operations, and the properties panel.
7. On exit, FileSail restores the console input mode, clears the screen, removes the temporary script, and releases the console icon handles.

The console icon is loaded from `assets\logo.ico` when that file is present in the `assets` folder beside the batch file. If the file is missing, FileSail continues with the default console icon.

The installers are C# applications. The graphical installer uses Windows Forms; the console installer uses a text menu. Both embed `filesail.bat` and `logo.ico` as resources, extract them during installation, optionally update PATH and create a Desktop shortcut through `WScript.Shell`, and record the installation in `HKEY_CURRENT_USER\Software\FileSail`.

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
│   │   └── InstallerCLI.cs
│   ├── FileSailInstaller.exe
│   └── FileSailInstallerCLI.exe
│
├── .gitattributes
├── .gitignore
├── LICENSE
└── README.md
```

- `FileSail/app/filesail.bat` — the application launcher and embedded PowerShell interface.
- `FileSail/app/assets/logo.jpeg` — the source logo used by the README and the asset generator.
- `FileSail/app/assets/logo.ico` — the multi-size icon used by the installer and the console window.
- `FileSail/app/assets/logo-mark.png` — the header image embedded in the graphical installer.
- `FileSail/installerBuilder/build_assets.ps1` — regenerates the icon and header image from `logo.jpeg`.
- `FileSail/installerBuilder/build_installer.ps1` — builds both installer executables.
- `FileSail/installerBuilder/Installer.cs` — graphical installer source.
- `FileSail/installerBuilder/InstallerCLI.cs` — console installer source.
- `FileSail/FileSailInstaller.exe` — graphical installer.
- `FileSail/FileSailInstallerCLI.exe` — console installer.

## Limitations

### Navigation

- FileSail has no drive picker, address bar, or "go to path" command. Start it from the drive or folder you want to browse.
- There is no search, filter, tab, or multi-select support.
- Sorting is fixed: directories first, then files, each sorted by name.
- There is no network browser. You can work with a path only if Windows can access it.

### Copy, move, and delete

- Deletion is permanent; there is no Recycle Bin or undo.
- Copy and move can overwrite existing files without a separate overwrite confirmation.
- Copy, move, and delete operations do not show progress and cannot be cancelled from the interface.
- Relative copy/move destinations are resolved against the launch directory, not the folder currently displayed. Use absolute paths.
- Moving a directory to another drive may fail.
- Files that are in use, locked, or protected by permissions may not be copied or deleted.
- There is no file preview, text editor, archive tool, or built-in checksum verification.

### Security

- The password gate is hardcoded and is not a security boundary.
- The password is displayed as you type.
- FileSail does not encrypt files or store encrypted copies.
- FileSail does not elevate privileges, bypass permissions, bypass BitLocker, or recover deleted data.
- Custom commands are not password-protected and run with your account permissions.

### Platform and installer

- This documentation was verified on Windows 10 22H2 (64-bit). Windows 11, older Windows versions, and 32-bit Windows were not tested.
- The launcher uses Windows PowerShell 5.1. PowerShell 7 is not used even if it is installed.
- FileSail has not been tested in Windows Recovery Environment or WinPE.
- The installer executables are not code-signed.
- The installer records settings under `HKEY_CURRENT_USER`, so uninstalling requires the same Windows account.
- The installer creates a Desktop shortcut but no Start menu entry.
- There is no automatic update mechanism.

## Troubleshooting

| Problem | What to check |
|---|---|
| `filesail` is not recognized | PATH integration was not selected during installation, or the current Command Prompt was opened before PATH changed. Open a new Command Prompt, or run `filesail.bat` by its full path. |
| FileSail closes immediately | Run it from a Command Prompt so you can see the error. Make sure `powershell.exe` is available and that antivirus or AppLocker is not blocking the script. |
| Windows SmartScreen blocks the installer | The executables are not digitally signed. If you trust the source, use **More info > Run anyway**. Do not disable system-wide security features just to run an unknown copy. |
| The installer will not start | Confirm that .NET Framework 4.0 or later is available. Check whether antivirus or application-control policy is blocking the executable. |
| "Cannot open file" | The file may have no associated application, may be blocked by permissions, or may be in use. Try opening it from Windows Explorer or Command Prompt to confirm the cause. |
| Copy or move fails | Use an absolute destination path. Check the drive letter, free space, and permissions. Moving a directory across drives may fail; copy it instead. |
| Delete fails | The file may be in use or protected by permissions. Close the program using it and check the file's security settings. |
| A long operation appears frozen | FileSail performs the operation synchronously and does not draw progress. Wait for it to finish instead of closing the window. |
| The FileSail icon is missing | Keep `assets\logo.ico` in the `assets` folder beside `filesail.bat`, or reinstall FileSail so the installer extracts the icon. |
| The console display is truncated | Enlarge the console window. Very narrow windows truncate long paths and file names. |
| The password is rejected | The password is case-sensitive. Check the current value in `filesail.bat` or the graphical installer's Help window. |
| All-users installation is unavailable | Start the installer with **Run as administrator**, or use the current-user option. |
| Uninstall says no installation was found | The registry entry is per Windows user. Run the uninstaller from the account that installed FileSail. |
| Uninstall left the installation folder | The uninstaller only deletes the folder when `filesail.bat` is present. Check the folder contents and remove it manually if appropriate. |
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
