<div align="center">

<img src="Resources/Assets.xcassets/AppIcon.appiconset/icon_128x128@2x.png" width="128" height="128" alt="MacCleanup icon">

# MacCleanup

**See what takes up space on your Mac and remove it safely.**

[![Release](https://img.shields.io/github/v/release/nemanafakberov/mac-cleanup-app)](https://github.com/nemanafakberov/mac-cleanup-app/releases/latest)
[![macOS 14+](https://img.shields.io/badge/macOS-14%2B-000000?logo=apple&logoColor=white)](#installation)
[![Swift 6](https://img.shields.io/badge/Swift-6-F05138?logo=swift&logoColor=white)](Package.swift)
[![MIT License](https://img.shields.io/badge/license-MIT-blue)](LICENSE)

[**Download**](https://github.com/nemanafakberov/mac-cleanup-app/releases/latest) · [Installation](#installation) · [Features](#features) · [Русский](README.ru.md)

<img src="docs/screenshots/overview.png" alt="Overview: space to free, free disk space, system load and cleanup history" width="860">

<sub>The app follows your system language: English or Russian.</sub>

</div>

## Features

### Storage
- Overview runs a full check with one click (`⌘R`) and shows how much you can free, free disk space, system load and past cleanups.
- Cleanup finds caches of apps, browsers, Electron apps and developer tools, plus logs, old downloads and the Trash, including Trash on external drives.
- Large Files shows the biggest files. Duplicates finds identical files by SHA-256 and always leaves one copy.
- Disk Map draws your home folder as a treemap and compares snapshots, so you can see what grew since last time.

### Security
- App Leftovers lists folders in `~/Library` whose app is gone.
- Privacy clears browser and zsh history and the clipboard.
- macOS Protection checks SIP, Gatekeeper, FileVault, the firewall, XProtect and Chrome extensions, and shows what changed since the last check.

### System
- Uninstaller removes apps together with their data. Game worlds, projects and IDE settings are listed but never selected for you.
- There are also Startup Items, System Tweaks for Finder, Dock and input, Maintenance, and Updates for macOS, Homebrew and Java.
- Keyboard Cleaning locks the keyboard for a while so you can wipe it. The lock ends on a timer (30 seconds to 5 minutes), when the Mac sleeps or when the app quits. Keystrokes are not recorded.

### AI Assistant
If you have Claude Code, Codex or Gemini CLI installed, MacCleanup can ask it what to clean up. Before the first run it asks for your consent. The CLI gets file paths, names, sizes and your question. File contents, secrets, mail and messages are not sent.

The app also has a load monitor in the menu bar and a command palette (`⌘K`).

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

Caches, logs, Trash contents, zsh history and the clipboard are deleted permanently. Everything else goes to the Trash, where you can restore it.

Some places are protected along with everything inside them: SSH and GPG keys, cloud credentials, Mail, Messages, Calendar, iCloud Drive and the Photos library. System folders, your home folder, `~/Library`, `~/Documents`, `~/Desktop` and the other standard folders can't be deleted as a whole. MacCleanup never deletes symbolic links, and it resolves links higher up a path before checking it.

These checks are in [`SafetyGuard.swift`](Sources/MacCleanup/Engine/SafetyGuard.swift), and they have tests.

## Installation

1. Download `MacCleanup-<version>.dmg` from [Releases](https://github.com/nemanafakberov/mac-cleanup-app/releases/latest), open it and drag MacCleanup onto the Applications folder.
2. Open the app. macOS will say it can't verify the developer. Click "Done".
3. Open System Settings → Privacy & Security, scroll down to the message about MacCleanup, click "Open Anyway" and confirm with your password.
4. For a full check, give MacCleanup Full Disk Access; for keyboard cleaning, give it Accessibility access. The app shows where to do this.

Requires macOS 14 or later. You need steps 2 and 3 because the app is not notarized by Apple.

> [!WARNING]
> MacCleanup deletes files, some of them permanently. Check what is selected before you clean, and keep a Time Machine backup. The app comes "as is", without warranty (see [LICENSE](LICENSE)).

## Building

Build instructions and notes for contributors are in [CONTRIBUTING.md](CONTRIBUTING.md).

## License

[MIT](LICENSE) © 2026 Manaf Akberov.

Third-party product names belong to their owners. MacCleanup is not affiliated with them.
