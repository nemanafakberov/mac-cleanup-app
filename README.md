<div align="center">

<img src="Resources/Assets.xcassets/AppIcon.appiconset/icon_128x128@2x.png" width="128" height="128" alt="MacCleanup icon">

# MacCleanup

**See what takes up space on your Mac and remove it safely.**

[![Release](https://img.shields.io/github/v/release/nemanafakberov/mac-cleanup-app)](https://github.com/nemanafakberov/mac-cleanup-app/releases/latest)
[![macOS 14+](https://img.shields.io/badge/macOS-14%2B-000000?logo=apple&logoColor=white)](#installation)
[![Swift 6](https://img.shields.io/badge/Swift-6-F05138?logo=swift&logoColor=white)](Package.swift)
[![MIT License](https://img.shields.io/badge/license-MIT-blue)](LICENSE)

[**Download**](https://github.com/nemanafakberov/mac-cleanup-app/releases/latest) · [Installation](#installation) · [Features](#features) · [Building](#building) · [Русский](README.ru.md)

<img src="docs/screenshots/overview.png" alt="Overview: space to free, free disk space, system load and cleanup history" width="860">

<sub>The app follows your system language: English or Russian.</sub>

</div>

## Features

### 🗄 Storage
- **Overview** — one-click Mac check (`⌘R`): how much can be freed, free space, system load, cleanup history.
- **Cleanup** — caches of apps, browsers, Electron apps and developer tools, logs, old downloads, Trash (including Trash on external drives).
- **Large Files** and **Duplicates** — duplicates are compared by SHA-256, and one copy is always kept.
- **Disk Map** — a treemap of your home folder and snapshot comparison: what has grown since last time.

### 🛡 Security
- **App Leftovers** — folders in `~/Library` whose app is no longer installed.
- **Privacy** — browser and zsh history, clipboard.
- **macOS Protection** — SIP, Gatekeeper, FileVault, firewall, XProtect, Chrome extensions, and what changed since the last check.

### ⚙️ System
- **Uninstaller** removes apps together with their data. Game worlds, projects and IDE settings are shown but never selected automatically.
- **Startup Items**, **System Tweaks** (Finder, Dock, input), **Maintenance**, **Updates** (macOS, Homebrew, Java).
- **Keyboard Cleaning** — temporarily locks the keyboard so you can wipe it. The lock always ends on a timer (30 seconds to 5 minutes), on sleep and when the app quits; keystrokes are never recorded.

### ✨ AI Assistant
Analyzes your disk through an already installed Claude Code, Codex or Gemini CLI. It asks for consent first: only file paths, names, sizes and your question are sent to the CLI, never file contents. Secrets, mail and messages are never sent.

There is also a load monitor in the menu bar and a command palette (`⌘K`).

<table>
  <tr>
    <td><img src="docs/screenshots/cleanup.png" alt="Cleanup: cache and log categories with sizes"></td>
    <td><img src="docs/screenshots/optimizer.png" alt="System Tweaks: toggles for Finder and macOS settings"></td>
  </tr>
  <tr>
    <td align="center">Cleanup</td>
    <td align="center">System Tweaks</td>
  </tr>
</table>

## Deletion safety

- Only caches, logs, Trash contents, zsh history and the clipboard are deleted **permanently**. Everything else goes to the Trash, so you can restore it.
- SSH and GPG keys, cloud credentials, Mail, Messages, Calendar, iCloud Drive and the Photos library are protected together with their contents and can't be deleted even by mistake.
- System folders, your home folder, `~/Library`, `~/Documents`, `~/Desktop` and other standard folders can't be deleted as a whole.
- Symbolic links are never deleted, and paths are checked with links higher up the tree resolved.

All checks live in [`SafetyGuard.swift`](Sources/MacCleanup/Engine/SafetyGuard.swift) and are covered by tests.

## Installation

1. Download `MacCleanup-<version>.dmg` from [Releases](https://github.com/nemanafakberov/mac-cleanup-app/releases/latest), open it and drag MacCleanup onto the Applications folder.
2. Open the app. macOS will say it can't verify the developer — click “Done”.
3. Open System Settings → Privacy & Security, scroll down to the message about MacCleanup, click “Open Anyway” and confirm with your password.
4. For a full check, give MacCleanup Full Disk Access; for keyboard cleaning, give it Accessibility access. The app shows where to do this.

Requires macOS 14 or later. Steps 2–3 are needed because the app is not notarized by Apple.

> [!WARNING]
> MacCleanup deletes files, some of them permanently. Review what is selected before cleaning and keep a Time Machine backup. The app is provided “as is”, without warranty of any kind (see [LICENSE](LICENSE)).

## Building

This section is for developers: to use the app, download it from [Releases](https://github.com/nemanafakberov/mac-cleanup-app/releases/latest).

Requires macOS 14+ and Xcode with Swift 6.

```bash
./scripts/build-app.sh
```

The app and a disk image for the release appear in `dist/`. To install straight into Applications, run `./scripts/install-app.sh`.

The project uses the author's development team. Pick your own in Xcode (MacCleanup target → Signing & Capabilities) or pass it to the script:

```bash
DEVELOPMENT_TEAM=<your Team ID> ./scripts/build-app.sh
```

Tests run both in Xcode and through Swift Package:

```bash
swift test
```

A new `.swift` file must also be added to the Xcode project, otherwise `XcodeProjectSyncTests` fails. Release steps are in [docs/RELEASING.md](docs/RELEASING.md).

## License

[MIT](LICENSE) © 2026 Manaf Akberov.

Third-party product names belong to their owners. MacCleanup is not affiliated with them.
