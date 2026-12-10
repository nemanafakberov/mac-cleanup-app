import Foundation

enum CleanupScanner {
    static func scanAll(oldDownloadsDays: Int = 30) async -> [CleanupCategory] {
        let home = SafetyGuard.homePath

        return await withTaskGroup(of: (Int, CleanupCategory)?.self) { group in
            let tasks: [(Int, @Sendable () -> CleanupCategory?)] = [
                (0, { scanUserCaches(home: home) }),
                (1, { scanElectronAndAppCaches(home: home) }),
                (2, { scanAICaches(home: home) }),
                (3, { scanLogsAndCrashReports(home: home) }),
                (4, { scanBrowserCaches(home: home) }),
                (5, { scanDeveloperCaches(home: home) }),
                (6, { scanDeveloperLeftovers(home: home) }),
                (7, { scanOldDownloads(home: home, olderThanDays: oldDownloadsDays) }),
                (8, { scanTrash(home: home) })
            ]

            for (idx, work) in tasks {
                group.addTask {
                    guard let cat = work(), !cat.entries.isEmpty else { return nil }
                    return (idx, cat)
                }
            }

            var collected: [(Int, CleanupCategory)] = []
            for await res in group {
                if let res { collected.append(res) }
            }
            return removingOverlaps(collected.sorted { $0.0 < $1.0 }.map(\.1))
        }
    }

    /// Homebrew, Chrome and others live inside ~/Library/Caches and have their own categories:
    /// remove them from the general one so they aren't counted twice.
    static func removingOverlaps(_ categories: [CleanupCategory]) -> [CleanupCategory] {
        let claimed = categories.filter { $0.id != "user_caches" }.flatMap { $0.entries.map(\.path) }
        return categories.compactMap { category in
            guard category.id == "user_caches" else { return category }
            var result = category
            result.entries.removeAll { entry in
                claimed.contains { $0 == entry.path || $0.hasPrefix(entry.path + "/") }
            }
            return result.entries.isEmpty ? nil : result
        }
    }

    // MARK: - Categories

    private static func scanUserCaches(home: String) -> CleanupCategory {
        CleanupCategory(
            id: "user_caches",
            title: L("Кэши приложений", "App caches"),
            subtitle: L("~/Library/Caches, создаются заново", "~/Library/Caches, recreated automatically"),
            icon: "internaldrive",
            risk: .safe,
            policy: .permanent,
            entries: contents(of: "\(home)/Library/Caches", minSize: 1_048_576)
        )
    }

    /// Only regenerable subfolders: sessions and settings sit next to them and are left alone.
    private static func scanElectronAndAppCaches(home: String) -> CleanupCategory {
        let appSupport = "\(home)/Library/Application Support"
        let targets: [(String, String)] = [
            ("Discord — Cache", "\(appSupport)/discord/Cache"),
            ("Discord — Code Cache", "\(appSupport)/discord/Code Cache"),
            ("Discord — GPUCache", "\(appSupport)/discord/GPUCache"),
            ("Figma — Cache", "\(appSupport)/Figma/Cache"),
            ("Figma — Code Cache", "\(appSupport)/Figma/Code Cache"),
            ("Figma — GPUCache", "\(appSupport)/Figma/GPUCache"),
            ("Postman — Cache", "\(appSupport)/Postman/Cache"),
            ("Postman — Code Cache", "\(appSupport)/Postman/Code Cache"),
            ("Spotify — PersistentCache", "\(appSupport)/Spotify/PersistentCache"),
            ("Slack — Cache", "\(appSupport)/Slack/Cache"),
            ("Slack — Code Cache", "\(appSupport)/Slack/Code Cache"),
            ("Notion — Cache", "\(appSupport)/Notion/Cache"),
            ("Obsidian — Cache", "\(appSupport)/obsidian/Cache"),
            ("Obsidian — Code Cache", "\(appSupport)/obsidian/Code Cache"),
            ("VS Code — Cache", "\(appSupport)/Code/Cache"),
            ("VS Code — CachedData", "\(appSupport)/Code/CachedData"),
            ("Cursor — Cache", "\(appSupport)/Cursor/Cache"),
            (L("Telegram — временные файлы", "Telegram — temporary files"), "\(appSupport)/Telegram Desktop/tdata/temp"),
            (L("Telegram — дампы сбоев", "Telegram — crash dumps"), "\(appSupport)/Telegram Desktop/tdata/dumps")
        ]
        return CleanupCategory(
            id: "electron_caches",
            title: L("Кэши Electron-приложений", "Electron app caches"),
            subtitle: L("Discord, Figma, Slack, VS Code и другие. Аккаунты не затрагиваются", "Discord, Figma, Slack, VS Code and others. Accounts are not affected"),
            icon: "app.dashed",
            risk: .safe,
            policy: .permanent,
            entries: existing(targets.map { ($0.0, $0.1, true) }, minSize: 524_288)
        )
    }

    private static func scanAICaches(home: String) -> CleanupCategory {
        let appSupport = "\(home)/Library/Application Support"
        // The third value says whether it is selected by default. The HuggingFace cache holds downloaded models:
        // they are large and slow to download again
        let targets: [(String, String, Bool)] = [
            ("Claude Desktop — Cache", "\(appSupport)/Claude/Cache", true),
            ("Claude Desktop — Code Cache", "\(appSupport)/Claude/Code Cache", true),
            ("Claude Desktop — GPUCache", "\(appSupport)/Claude/GPUCache", true),
            ("Claude Desktop — DawnCache", "\(appSupport)/Claude/DawnCache", true),
            ("Claude Desktop — DawnGraphiteCache", "\(appSupport)/Claude/DawnGraphiteCache", true),
            ("Claude Desktop — DawnWebGPUCache", "\(appSupport)/Claude/DawnWebGPUCache", true),
            ("Claude Code — Cache", "\(home)/.claude/cache", true),
            (L("HuggingFace — скачанные модели", "HuggingFace — downloaded models"), "\(home)/.cache/huggingface", false)
        ]
        return CleanupCategory(
            id: "ai_caches",
            title: L("Кэши ИИ-инструментов", "AI tool caches"),
            subtitle: L("Claude и HuggingFace. Чаты и настройки не затрагиваются", "Claude and HuggingFace. Chats and settings are not affected"),
            icon: "cpu",
            risk: .safe,
            policy: .permanent,
            entries: existing(targets, minSize: 262_144)
        )
    }

    private static func scanLogsAndCrashReports(home: String) -> CleanupCategory {
        CleanupCategory(
            id: "logs",
            title: L("Логи и отчёты о сбоях", "Logs and crash reports"),
            subtitle: "~/Library/Logs",
            icon: "doc.text.magnifyingglass",
            risk: .safe,
            policy: .permanent,
            entries: contents(of: "\(home)/Library/Logs", minSize: 262_144)
        )
    }

    private static func scanBrowserCaches(home: String) -> CleanupCategory {
        let targets: [(String, String)] = [
            ("Google Chrome — Cache", "\(home)/Library/Caches/Google/Chrome"),
            ("Brave — Cache", "\(home)/Library/Caches/BraveSoftware/Brave-Browser"),
            ("Microsoft Edge — Cache", "\(home)/Library/Caches/Microsoft Edge"),
            ("Arc — Cache", "\(home)/Library/Caches/company.thebrowser.Browser"),
            ("Firefox — Cache", "\(home)/Library/Caches/Firefox"),
            ("Yandex Browser — Cache", "\(home)/Library/Caches/Yandex/YandexBrowser"),
            ("Safari — Cache", "\(home)/Library/Caches/com.apple.Safari")
        ]
        return CleanupCategory(
            id: "browser_caches",
            title: L("Кэши браузеров", "Browser caches"),
            subtitle: L("Вкладки, пароли и cookies не затрагиваются", "Tabs, passwords and cookies are not affected"),
            icon: "globe",
            risk: .safe,
            policy: .permanent,
            entries: existing(targets.map { ($0.0, $0.1, true) }, minSize: 1_048_576)
        )
    }

    private static func scanDeveloperCaches(home: String) -> CleanupCategory {
        // The third value says whether it is selected by default
        let targets: [(String, String, Bool)] = [
            ("Xcode DerivedData", "\(home)/Library/Developer/Xcode/DerivedData", true),
            ("Xcode iOS DeviceSupport", "\(home)/Library/Developer/Xcode/iOS DeviceSupport", false),
            ("CoreSimulator Caches", "\(home)/Library/Developer/CoreSimulator/Caches", true),
            ("Homebrew Cache", "\(home)/Library/Caches/Homebrew", true),
            ("npm Cache", "\(home)/.npm/_cacache", true),
            ("pnpm Store Cache", "\(home)/Library/Caches/pnpm", true),
            ("Yarn Cache", "\(home)/Library/Caches/Yarn", true),
            ("pip Cache", "\(home)/Library/Caches/pip", true),
            ("uv Cache", "\(home)/.cache/uv", true),
            ("Cargo Registry Cache", "\(home)/.cargo/registry/cache", true),
            ("Gradle Caches", "\(home)/.gradle/caches", false),
            ("CocoaPods Cache", "\(home)/Library/Caches/CocoaPods", true),
            ("JetBrains Caches", "\(home)/Library/Caches/JetBrains", false),
            ("Go Build Cache", "\(home)/Library/Caches/go-build", true)
        ]
        return CleanupCategory(
            id: "dev_caches",
            title: L("Кэши разработчика", "Developer caches"),
            subtitle: "Xcode, Homebrew, npm, pip, Cargo, Gradle, Go",
            icon: "hammer",
            risk: .safe,
            policy: .permanent,
            entries: existing(targets, minSize: 1_048_576)
        )
    }

    /// Nothing is selected and everything goes to the Trash: the user decides.
    private static func scanDeveloperLeftovers(home: String) -> CleanupCategory {
        CleanupCategory(
            id: "dev_leftovers",
            title: L("Мусор разработчика", "Developer leftovers"),
            subtitle: L("Папки .build, старые агенты Xcode, брошенная установка Docker. Переносятся в Корзину",
                        ".build folders, old Xcode agents, abandoned Docker install. Moved to Trash"),
            icon: "shippingbox",
            risk: .review,
            policy: .trash,
            entries: existing(developerLeftovers(home: home).map { ($0.name, $0.path, false) }, minSize: 1_048_576)
        )
    }

    static func developerLeftovers(home: String, now: Date = Date()) -> [(name: String, path: String)] {
        abandonedDockerInstall(home: home, now: now) + oldXcodeAgents(home: home) + swiftBuildFolders(home: home)
    }

    /// A fresh folder is left alone: the install may still be running.
    private static func abandonedDockerInstall(home: String, now: Date) -> [(name: String, path: String)] {
        let path = "\(home)/Library/Application Support/com.docker.install/in_progress"
        let attributes = try? FileManager.default.attributesOfItem(atPath: path)
        guard let modified = attributes?[.modificationDate] as? Date,
              now.timeIntervalSince(modified) > 86_400 else { return [] }
        return [(L("Незавершённая установка Docker", "Unfinished Docker install"), path)]
    }

    /// Every version of each agent except the newest.
    private static func oldXcodeAgents(home: String) -> [(name: String, path: String)] {
        let base = "\(home)/Library/Developer/Xcode/CodingAssistant/Agents"
        return subfolders(of: base).flatMap { agent -> [(name: String, path: String)] in
            let versions = subfolders(of: "\(base)/\(agent)")
                .filter { $0.first?.isNumber == true }
                .sorted { $0.compare($1, options: .numeric) == .orderedAscending }
            return versions.dropLast().map {
                (L("Агент Xcode: \(agent) \($0)", "Xcode agent: \(agent) \($0)"), "\(base)/\(agent)/\($0)")
            }
        }
    }

    /// .build folders next to Package.swift in the usual project locations.
    private static func swiftBuildFolders(home: String) -> [(name: String, path: String)] {
        let fm = FileManager.default
        var found: [(name: String, path: String)] = []
        func visit(_ directory: String, depth: Int) {
            if fm.fileExists(atPath: "\(directory)/Package.swift"), subfolders(of: directory).contains(".build") {
                found.append(("\((directory as NSString).lastPathComponent) — .build", "\(directory)/.build"))
            }
            guard depth > 0 else { return }
            for name in subfolders(of: directory) where !name.hasPrefix(".") {
                visit("\(directory)/\(name)", depth: depth - 1)
            }
        }
        for root in ["Xcode", "Developer", "Projects", "IdeaProjects"] {
            visit("\(home)/\(root)", depth: 2)
        }
        return found
    }

    /// Names of real folders inside, without symlinks.
    private static func subfolders(of directory: String) -> [String] {
        let fm = FileManager.default
        return ((try? fm.contentsOfDirectory(atPath: directory)) ?? []).filter { name in
            let type = (try? fm.attributesOfItem(atPath: "\(directory)/\(name)"))?[.type] as? FileAttributeType
            return type == .typeDirectory
        }
    }

    private static func scanOldDownloads(home: String, olderThanDays: Int) -> CleanupCategory {
        let cutoff = Calendar.current.date(byAdding: .day, value: -olderThanDays, to: Date()) ?? Date()
        let entries = contents(of: "\(home)/Downloads", minSize: 1_048_576, preselected: false) { url in
            // The access date is unreliable: Spotlight and Quick Look change it. Use when the file landed in Downloads
            let values = try? url.resourceValues(forKeys: [.addedToDirectoryDateKey, .contentModificationDateKey])
            return (values?.addedToDirectoryDate ?? values?.contentModificationDate ?? Date()) < cutoff
        }
        return CleanupCategory(
            id: "old_downloads",
            title: L("Загрузки старше \(olderThanDays) дн.", "Downloads older than \(olderThanDays) days"),
            subtitle: L("Переносятся в Корзину", "Moved to Trash"),
            icon: "arrow.down.circle",
            risk: .review,
            policy: .trash,
            entries: entries
        )
    }

    private static func scanTrash(home: String) -> CleanupCategory {
        CleanupCategory(
            id: "trash",
            title: L("Корзина", "Trash"),
            subtitle: L("Удаляется навсегда, включая корзины внешних дисков", "Deleted permanently, including Trash on external drives"),
            icon: "trash",
            risk: .review,
            policy: .permanent,
            entries: trashEntries(home: home)
        )
    }

    /// Trash in the home folder and on mounted drives; items from an external drive carry its name.
    private static func trashEntries(home: String) -> [CleanupEntry] {
        var entries = contents(of: "\(home)/.Trash", minSize: 1, preselected: false, includeHidden: true)
        for folder in SafetyGuard.externalTrashFolders() {
            // /Volumes/<drive>/.Trashes/<uid>
            let volume = URL(fileURLWithPath: folder).deletingLastPathComponent().deletingLastPathComponent().lastPathComponent
            entries += contents(of: folder, minSize: 1, preselected: false, includeHidden: true).map {
                CleanupEntry(name: "\($0.name) — \(volume)", path: $0.path, size: $0.size, isSelected: false)
            }
        }
        return entries.sorted { $0.size > $1.size }
    }

    // MARK: - Collecting entries

    /// Everything in the folder of at least `minSize`, without symlinks, largest first.
    private static func contents(
        of directory: String,
        minSize: Int64,
        preselected: Bool = true,
        includeHidden: Bool = false,
        where isIncluded: (URL) -> Bool = { _ in true }
    ) -> [CleanupEntry] {
        let children = (try? FileManager.default.contentsOfDirectory(
            at: URL(fileURLWithPath: directory),
            includingPropertiesForKeys: [.isSymbolicLinkKey],
            options: includeHidden ? [] : [.skipsHiddenFiles]
        )) ?? []

        var entries: [CleanupEntry] = []
        for url in children where url.lastPathComponent != ".DS_Store" {
            let values = try? url.resourceValues(forKeys: [.isSymbolicLinkKey])
            if values?.isSymbolicLink == true || !isIncluded(url) { continue }
            let size = DiskScanner.itemSize(at: url)
            if size >= minSize {
                entries.append(CleanupEntry(name: url.lastPathComponent, path: url.path, size: size, isSelected: preselected))
            }
        }
        return entries.sorted { $0.size > $1.size }
    }

    /// Those of the listed paths that exist and are at least `minSize`.
    private static func existing(_ targets: [(String, String, Bool)], minSize: Int64) -> [CleanupEntry] {
        var entries: [CleanupEntry] = []
        for (name, path, preselected) in targets where FileManager.default.fileExists(atPath: path) {
            let size = DiskScanner.itemSize(at: URL(fileURLWithPath: path))
            if size >= minSize {
                entries.append(CleanupEntry(name: name, path: path, size: size, isSelected: preselected))
            }
        }
        return entries.sorted { $0.size > $1.size }
    }
}
