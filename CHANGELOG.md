# Changelog

All notable changes to FileSail are documented in this file.

FileSail uses [Semantic Versioning](https://semver.org/) in the form `MAJOR.MINOR.PATCH`.
The current version is stored in `FileSail/VERSION` and is shown in the application,
installers, and documentation. Release tags should use the form `vMAJOR.MINOR.PATCH`
(for example, `v1.1.5`). The original `1.0.0` release was published under the legacy
tag `FileSail`.

## [1.1.5] - 2026-12-18

### Fixed

- Fixed copy and move into an existing folder of the same name: folders now merge into the destination instead of creating an extra nested folder inside it. Existing files with the same name are replaced, and unrelated destination files are kept.
- Replaced recursive `Copy-Item`/`Move-Item` calls with explicit file and folder copy/move helpers that handle read-only destination files, hidden items, empty folders, cross-drive moves, and clear errors for symbolic links and directory junctions.
- Cross-drive file and merged-folder moves now copy first and remove the source only after the copy succeeds; if removal fails, the copy remains and a specific error is reported.
- Invalid destinations now keep the picker open with an actionable error instead of returning to the browser and losing the operation.

### Changed

- Split the old **Copy / Move** action into separate **Copy to...** and **Move to...** actions, removing the hidden `m:` destination prefix.
- Added a destination picker that starts in the displayed folder and supports keyboard and mouse folder navigation, a ready-drive list, **[ Use this folder ]**, and **[ Type a path... ]**.
- Added text input cursor movement (`Left`, `Right`, `Home`, `End`, `Delete`) and `Ctrl+V` clipboard paste, and fixed `Ctrl+C` to work with either Ctrl key.
- Updated README, website, and release documentation for the new copy/move workflow.

## [1.1.4] - 2026-12-18

### Security and installer improvements

- Installers now download `VERSION`, `filesail.bat`, and `logo.ico` from the latest published GitHub release (`releases/latest`) and verify every file against the release `SHA256SUMS.txt` before writing anything. Releases no longer install directly from the mutable `main` branch.
- Added strict checksum-manifest parsing, HTTPS and GitHub host validation, download size limits, ICO validation, and a cross-check that `VERSION` matches the embedded version in `filesail.bat`. Any mismatch or missing asset cancels installation with no files written.
- Added an `asInvoker` application manifest to both installers, so Windows does not auto-elevate them. All-users installs still require the user to explicitly choose **Run as administrator**.
- Added complete executable metadata: FileSail product and company names, file description, copyright, file version, product version, and original filename, generated from `FileSail/VERSION`.
- Replaced `WScript.Shell` shortcut creation with native `IShellLinkW`/`IPersistFile` COM calls.
- Added transactional installation with atomic file replacement, post-write SHA-256 verification, and rollback of files, PATH, shortcut, and registry on failure.
- Hardened uninstallation: it removes only FileSail-owned files whose SHA-256 hashes match the installed release, never recursively deletes folders, preserves modified or unrelated files, and removes folders only when empty.
- Current-user installation is the default (`%LOCALAPPDATA%\FileSail`); all-users installation uses `%ProgramFiles%\FileSail`, stores settings under `HKLM\Software\FileSail`, and creates its shortcut on the Common Desktop. User installations keep settings under `HKCU\Software\FileSail`.
- Build script generates `FileSail/SHA256SUMS.txt` for all release assets and supports optional Authenticode signing with `-SignThumbprint` only when an existing trusted code-signing certificate and Windows SDK `signtool.exe` are available. Default builds remain unsigned and never create or trust self-signed certificates.
- Updated documentation and website for the verified release installer. SmartScreen may still warn about unsigned installers until a trusted code-signing certificate is used.

## [1.1.3] - 2026-12-18

### Changed

- Removed the password prompt from Copy/Move and Delete. Delete still requires a separate confirmation.
- Pressing `Enter` on a file now opens the action menu instead of launching the file directly. Pressing `Enter` on a folder still opens the folder.
- Removed password input masking, which is no longer needed.
- Updated the application hint bar, status text, website, and README to match the new behavior.

## [1.1.2] - 2026-12-17

### Changed

- Released the current application as version 1.1.2.
- Updated version references in the application, installers, website, and documentation.
- Installers fetch raw GitHub files through the explicit `refs/heads/main` path to avoid stale cached branch responses.
- No other functional changes from version 1.1.0; this release republishes the current application under the `v1.1.2` tag.

## [1.1.0] - 2026-12-17

### Added

- Proper versioning system with `FileSail/VERSION`, Semantic Versioning, and this changelog.
- The current version is displayed next to the FileSail name in the console window title
  and the top header bar.
- Online installers: both the graphical and console installers now require an internet
  connection and download the latest `filesail.bat`, `assets\logo.ico`, and `VERSION`
  files from `https://github.com/gamermuntahi/FileSail` (the `main` branch) before
  installing. There is no offline fallback copy.
- Installers display their own version and the version downloaded from GitHub, and record
  the installed version in the registry.
- `Ctrl+C` now behaves like `Esc` in the file manager.
- Copy/move destination validation, including same-path, folder-into-itself, missing parent
  folder, and `M:\` drive-path handling.

### Changed

- Reworked the console renderer to use a double-buffered C# character grid that writes
  only changed rows atomically. This fixes the side-panel and mouse-hover flicker.
- Password input is now masked with asterisks.
- Relative copy/move destinations now resolve against the folder currently displayed.
- Environment variables in copy/move destinations are expanded.
- Moving a directory across drives now copies the directory and then removes the original
  after the copy succeeds.
- Rename and Create reject invalid names and path separators.
- Directory refresh uses a single enumeration and list accumulation.
- Launcher passes file paths through environment variables for safer quoting.
- Console rendering now accounts for the console window's `Left` and `Top` offsets.
- README and website updated for the new versioning, online installation, and behavior changes.

### Fixed

- Side-panel flicker and screen tearing caused by full redraws and separate character and
  attribute writes.
- Unnecessary redraws on mouse movement when hover has not changed.
- Mouse confirmation/menu actions now handle errors and cannot use stale hit regions.
- Info panel text no longer overlaps the Close button in short console windows.
- Input actions and pending password callbacks are cleared on cancel.
- Graphical installer Help no longer displays the hardcoded password.
- Console installer Help shows `/nopath` instead of the misspelled `/noppath`.
- Non-interactive console launches exit with a clear error instead of waiting forever.
- Console color is reset on exit.
- Downloaded `filesail.bat` files are normalized to Windows CRLF line endings before installation.

### Removed

- Embedded application payloads from the installers. Installers always fetch the latest
  files from GitHub and fail with an error when no internet connection is available.

## [1.0.0] - 2026-12-16

### Added

- Initial public release of FileSail.
- Interactive terminal file manager for Windows with keyboard and mouse navigation.
- Open, copy, move, rename, delete, create, properties, and Command Prompt actions.
- Action menu, confirmation dialogs, and password gate for Copy/Move and Delete.
- Graphical installer (`FileSailInstaller.exe`) and console installer
  (`FileSailInstallerCLI.exe`) with PATH integration, Desktop shortcut, and uninstall
  support.
- FileSail logo, website, and documentation.

[1.1.5]: https://github.com/gamermuntahi/FileSail/releases/tag/v1.1.5
[1.1.4]: https://github.com/gamermuntahi/FileSail/releases/tag/v1.1.4
[1.1.3]: https://github.com/gamermuntahi/FileSail/releases/tag/v1.1.3
[1.1.2]: https://github.com/gamermuntahi/FileSail/releases/tag/v1.1.2
[1.1.0]: https://github.com/gamermuntahi/FileSail/releases/tag/v1.1.0
[1.0.0]: https://github.com/gamermuntahi/FileSail/releases/tag/FileSail

