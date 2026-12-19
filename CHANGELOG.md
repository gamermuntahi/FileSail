# Changelog

All notable changes to FileSail are documented in this file.

FileSail uses [Semantic Versioning](https://semver.org/) in the form `MAJOR.MINOR.PATCH`.
The current version is stored in `FileSail/VERSION` and is shown in the application,
installers, and documentation. Release tags should use the form `vMAJOR.MINOR.PATCH`
(for example, `v1.2.0`). The original `1.0.0` release was published under the legacy
tag `FileSail`. Version 1.2.0 is on the `main` branch of the repository; the latest
published GitHub release is 1.1.5 and no GitHub release has been published for 1.2.0.

## [1.2.0] - 2026-12-19

### Added

- Added a clickable breadcrumb path bar on the second row. Click any ancestor segment,
  or press `B` to focus the bar and use `Left`/`Right`, `Home`/`End`, `Enter`/`Space`,
  `Backspace`, and `Esc`/`B`. Opening a folder from the breadcrumb bar clears an active
  Smart Search.
- Added a **Sort & Filter** panel (`V`, or click the Sort/Filter badges in the shortcut
  bar). Sort by name, size, type, date modified, or relevance (in Smart Search results)
  in ascending or descending order. Filter by all items, files only, large (>= 100 MB),
  small (< 1 MB), documents, images, video, audio, archives, code/scripts, modified
  today, modified last 7 days, modified last 30 days, or a custom extension list. The
  panel also has Reset and Close actions; Reset restores Relevance in Smart Search results
  and Name in folder listings.
- Added the `MODIFIED` column (`yyyy-MM-dd HH:mm`) and type tags (`[DIR]`, `[UP ]`, and
  short file-extension tags such as `[PDF]` and `[TXT]`). The active sort column shows
  `^` or `v`. Directories stay grouped before files, and the `..` parent entry stays
  first.
- Added folder-scoped Smart Search (`/` or `?` for a new query, `Ctrl+F` to edit the
  current query, `Ctrl+R` to rebuild the index and rerun). The compiled inline C# engine
  indexes folder trees in parallel with 2-8 worker threads, skips reparse points and
  junctions, caps an index at 250,000 items and results at 5,000, and caches indexes in
  memory per searched folder for 5 minutes.
- Added Smart Search query terms: case-insensitive name/path terms, quoted phrases,
  `-term` exclusion, `ext:`, `type:`/`kind:` groups, `size:` comparisons, equality and
  ranges, `date:` presets and specific dates, `after:`, and `before:`. Results are
  scored by relevance, then directories, relative path, and name.
- Search results display relative paths and support the normal file actions. File
  operations performed in FileSail automatically refresh an active search, while
  opening a folder result leaves search mode and opens that folder.

### Changed

- Replaced the old hint bar with a context-sensitive shortcut bar and clickable
  Sort/Filter badges. Updated the status bar and empty-folder, no-match, and
  filtered-empty messages.
- Sorting and filtering settings persist while navigating and searching in the current
  session. Folder listings keep directories visible under every filter except
  `Files only`; search results hide directories whenever a non-`All items` filter is
  active.
- FileSail 1.2.0 is on `main`; no GitHub release was created for this version.

### Fixed

- Fixed list scrolling so the selected row remains visible at the bottom of the file
  list and destination picker.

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

[1.2.0]: https://github.com/gamermuntahi/FileSail/compare/v1.1.5...main
[1.1.5]: https://github.com/gamermuntahi/FileSail/releases/tag/v1.1.5
[1.1.4]: https://github.com/gamermuntahi/FileSail/releases/tag/v1.1.4
[1.1.3]: https://github.com/gamermuntahi/FileSail/releases/tag/v1.1.3
[1.1.2]: https://github.com/gamermuntahi/FileSail/releases/tag/v1.1.2
[1.1.0]: https://github.com/gamermuntahi/FileSail/releases/tag/v1.1.0
[1.0.0]: https://github.com/gamermuntahi/FileSail/releases/tag/FileSail

