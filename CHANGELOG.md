# Changelog

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and this project follows [Semantic Versioning](https://semver.org/).

## [Unreleased]

## [1.1.1] - 2026-12-24

### Fixed
- Applications find more of their data: App Scripts, folders that are symlinks, and names that differ from the app's (for example "claude-3p" or "group.com.google.gemini"). Symlink targets and group containers are not selected together with the app.

## [1.1.0] - 2026-12-24

### Added
- Applications now count group containers and the data folders of Claude, ChatGPT (Codex) and Gemini. None of these is selected together with the app.
- Disk map has an "Outside apps" tab: Homebrew, iOS Simulator runtimes, developer documentation, tool caches and projects.
- The tab also lists the Spotlight search index and has buttons to move it to the Trash, run `brew cleanup`, delete simulator runtimes and open Xcode. Destructive actions ask first.

### Fixed
- Folders that macOS doesn't let the app read are marked "No access" (or "≥ size") instead of counting as empty.

## [1.0.2] - 2026-12-15

### Fixed
- Memory figures in the menu bar monitor now match Activity Monitor. Per-app memory counts compressed and swapped pages, so apps like Java or IntelliJ IDEA no longer show a fraction of their real usage. Total memory used follows Activity Monitor's formula. System processes such as WindowServer show their real usage too.
- Control Center and the Dock appear under their own names in the process lists, and all WebKit web content processes are grouped together.

## [1.0.1] - 2026-12-10

### Changed
- Releases ship as a `.dmg` disk image instead of a `.zip` archive. The installer window shows where to drag the app.
- English is now the project's base language. The app still follows the system language (English or Russian).

### Added
- Screenshots, a Russian README, issue templates and contributor notes.

## [1.0.0] - 2026-12-10

First public release.

### Added
- Overview with a one-click Mac check, system load and cleanup history.
- Cleanup of caches, logs, old downloads and the Trash, including Trash on external drives.
- Large files, duplicates, disk map, app leftovers.
- Privacy, macOS protection check, startup items, system tweaks, maintenance, updates.
- App uninstaller that removes app data too.
- Keyboard cleaning with a timed input lock.
- AI assistant through Claude Code, Codex or Gemini CLI.
- Menu bar monitor and command palette.

[Unreleased]: https://github.com/nemanafakberov/mac-cleanup-app/compare/v1.1.1...HEAD
[1.1.1]: https://github.com/nemanafakberov/mac-cleanup-app/compare/v1.1.0...v1.1.1
[1.1.0]: https://github.com/nemanafakberov/mac-cleanup-app/compare/v1.0.2...v1.1.0
[1.0.2]: https://github.com/nemanafakberov/mac-cleanup-app/compare/v1.0.1...v1.0.2
[1.0.1]: https://github.com/nemanafakberov/mac-cleanup-app/compare/v1.0.0...v1.0.1
[1.0.0]: https://github.com/nemanafakberov/mac-cleanup-app/releases/tag/v1.0.0
