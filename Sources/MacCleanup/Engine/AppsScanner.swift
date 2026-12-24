import AppKit
import Foundation

enum AppsScanner {
    static func scanInstalledApps() async -> [InstalledApp] {
        let fm = FileManager.default
        let appDirs = [
            "/Applications",
            "\(SafetyGuard.homePath)/Applications"
        ]

        let runningBundleIDs = Set(
            NSWorkspace.shared.runningApplications.compactMap { $0.bundleIdentifier?.lowercased() }
        )

        var appURLs: [URL] = []
        for dir in appDirs {
            let url = URL(fileURLWithPath: dir)
            guard let items = try? fm.contentsOfDirectory(
                at: url,
                includingPropertiesForKeys: nil,
                options: [.skipsHiddenFiles]
            ) else { continue }
            for item in items where item.pathExtension == "app" && !isOwnApp(item) {
                appURLs.append(item)
            }
        }

        // ~/Library is read once for all apps
        let libraryIndex = buildLibraryIndex()

        return await withTaskGroup(of: InstalledApp?.self) { group in
            for url in appURLs {
                group.addTask {
                    inspectApp(at: url, runningBundleIDs: runningBundleIDs, libraryIndex: libraryIndex)
                }
            }

            var apps: [InstalledApp] = []
            for await app in group {
                if let app { apps.append(app) }
            }
            return apps.sorted { $0.size > $1.size }
        }
    }

    /// MacCleanup itself never appears in the removal list
    static func isOwnApp(_ url: URL) -> Bool {
        guard let id = Bundle(url: url)?.bundleIdentifier else { return false }
        return id == "io.github.nemanafakberov.MacCleanup" || id == Bundle.main.bundleIdentifier
    }

    private struct LibraryEntry: Sendable {
        let path: String
        let lowerName: String
        let kind: String
        let isRegenerable: Bool
    }

    private static func buildLibraryIndex() -> [LibraryEntry] {
        let home = SafetyGuard.homePath
        let fm = FileManager.default
        let searchDirs: [(String, String, Bool)] = [
            (L("Файлы поддержки", "Support files"), "\(home)/Library/Application Support", false),
            (L("Кэш приложения", "App cache"), "\(home)/Library/Caches", true),
            (L("Настройки", "Preferences"), "\(home)/Library/Preferences", false),
            (L("Контейнер", "Container"), "\(home)/Library/Containers", false),
            (L("Сохранённое состояние", "Saved state"), "\(home)/Library/Saved Application State", true),
            (L("Данные сайтов и сети", "Site and network data"), "\(home)/Library/HTTPStorages", true),
            (L("WebKit данные", "WebKit data"), "\(home)/Library/WebKit", false),
            (L("Логи", "Logs"), "\(home)/Library/Logs", true),
            (L("Агент запуска", "Launch agent"), "\(home)/Library/LaunchAgents", false)
        ]

        var result: [LibraryEntry] = []
        for (kind, dirPath, regenerable) in searchDirs {
            let dirURL = URL(fileURLWithPath: dirPath)
            guard let items = try? fm.contentsOfDirectory(
                at: dirURL,
                includingPropertiesForKeys: [.isSymbolicLinkKey],
                options: [.skipsHiddenFiles]
            ) else { continue }

            for item in items {
                let rv = try? item.resourceValues(forKeys: [.isSymbolicLinkKey])
                if rv?.isSymbolicLink == true { continue }
                result.append(LibraryEntry(
                    path: item.path,
                    lowerName: item.lastPathComponent.lowercased(),
                    kind: kind,
                    isRegenerable: regenerable
                ))
            }

            // Some vendors keep data one level deeper: Google/Chrome, JetBrains/*
            if kind == L("Файлы поддержки", "Support files") {
                let vendorDirs = ["Google", "JetBrains", "Microsoft", "BraveSoftware"]
                for vendor in vendorDirs {
                    let vURL = dirURL.appendingPathComponent(vendor)
                    if let subItems = try? fm.contentsOfDirectory(at: vURL, includingPropertiesForKeys: [.isSymbolicLinkKey], options: [.skipsHiddenFiles]) {
                        for sub in subItems {
                            let rv = try? sub.resourceValues(forKeys: [.isSymbolicLinkKey])
                            if rv?.isSymbolicLink == true { continue }
                            result.append(LibraryEntry(
                                path: sub.path,
                                lowerName: "\(vendor.lowercased()) \(sub.lastPathComponent.lowercased())",
                                kind: kind,
                                isRegenerable: false
                            ))
                        }
                    }
                }
            }
        }
        return result
    }

    private static func inspectApp(
        at url: URL,
        runningBundleIDs: Set<String>,
        libraryIndex: [LibraryEntry]
    ) -> InstalledApp {
        let bundle = Bundle(url: url)
        let name = (bundle?.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String)
            ?? (bundle?.object(forInfoDictionaryKey: "CFBundleName") as? String)
            ?? url.deletingPathExtension().lastPathComponent
        let bundleID = bundle?.bundleIdentifier
        let version = bundle?.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String
        let size = DiskScanner.itemSize(at: url)
        let arch = detectArchitecture(bundle: bundle)
        let isRunning = bundleID.map { runningBundleIDs.contains($0.lowercased()) } ?? false
        let requiresAdmin = !FileManager.default.isWritableFile(atPath: url.path)

        var related = matchRelatedFiles(appName: name, bundleID: bundleID, index: libraryIndex)
        let found = Set(related.map(\.path))
        related += extraData(bundleID: bundleID, appURL: url, home: SafetyGuard.homePath)
            .filter { !found.contains($0.path) }
        let known = Set(related.map(\.path))
        related += groupContainers(bundleID: bundleID, home: SafetyGuard.homePath)
            .filter { !known.contains($0.path) }
        related.sort { $0.size > $1.size }

        return InstalledApp(
            id: url.path,
            name: name,
            bundleID: bundleID,
            version: version,
            path: url.path,
            size: size,
            architecture: arch,
            isRunning: isRunning,
            requiresAdmin: requiresAdmin,
            isAppSelected: false,
            relatedFiles: related
        )
    }

    private static func matchRelatedFiles(appName: String, bundleID: String?, index: [LibraryEntry]) -> [RelatedAppFile] {
        var tokens: [String] = []
        if let bid = bundleID?.lowercased(), !bid.isEmpty {
            tokens.append(bid)
        }
        let cleanName = appName.lowercased()
        if cleanName.count >= 4 {
            tokens.append(cleanName)
        }

        var seen: Set<String> = []
        var matched: [RelatedAppFile] = []

        for entry in index {
            let hit = tokens.contains { token in
                entry.lowerName == token
                || entry.lowerName == "\(token).plist"
                || entry.lowerName == "\(token).savedstate"
                || entry.lowerName.hasPrefix("\(token).")
            }
            if hit && !seen.contains(entry.path) {
                seen.insert(entry.path)
                let measured = DiskScanner.measure(at: URL(fileURLWithPath: entry.path))
                matched.append(RelatedAppFile(
                    path: entry.path,
                    kind: entry.kind,
                    size: measured.size,
                    isRegenerable: entry.isRegenerable,
                    isSelected: false,
                    isAccessDenied: measured.isAccessDenied
                ))
            }
        }

        return matched.sorted { $0.size > $1.size }
    }

    /// Group containers are named TEAMID.bundle.id or group.bundle.id.
    static func isGroupContainer(_ folder: String, of bundleID: String) -> Bool {
        let parts = folder.split(separator: ".", maxSplits: 1)
        guard parts.count == 2 else { return false }
        let prefix = parts[0]
        let isTeamID = prefix.count == 10 && prefix.allSatisfy { $0.isNumber || $0.isUppercase }
        guard isTeamID || prefix == "group" else { return false }
        let name = parts[1].lowercased()
        let id = bundleID.lowercased()
        return name == id || name.hasPrefix(id + ".")
    }

    /// Shared containers can hold chats and documents, so they are not selected together with the app.
    static func groupContainers(bundleID: String?, home: String) -> [RelatedAppFile] {
        guard let bundleID, !bundleID.isEmpty else { return [] }
        let base = "\(home)/Library/Group Containers"
        let names = (try? FileManager.default.contentsOfDirectory(atPath: base)) ?? []
        return names.filter { isGroupContainer($0, of: bundleID) }.map { name in
            let path = "\(base)/\(name)"
            let measured = DiskScanner.measure(at: URL(fileURLWithPath: path))
            return RelatedAppFile(
                path: path,
                kind: L("Общий контейнер", "Group container"),
                size: measured.size,
                isSelected: false,
                selectsWithApp: false,
                isAccessDenied: measured.isAccessDenied
            )
        }
    }

    /// Data that can't be found by name or bundle ID. It holds worlds, projects and settings,
    /// so it is not selected together with the app.
    static func extraData(bundleID: String?, appURL: URL, home: String) -> [RelatedAppFile] {
        guard let bundleID = bundleID?.lowercased() else { return [] }
        var candidates: [(path: String, kind: String)] = []

        switch bundleID {
        case "com.apple.dt.xcode":
            candidates = [
                ("\(home)/Library/Developer/Xcode", L("Данные Xcode: сборки, архивы, настройки", "Xcode data: builds, archives, settings")),
                ("\(home)/Library/Developer/CoreSimulator", L("Симуляторы", "Simulators"))
            ]
        case "org.prismlauncher.prismlauncher":
            candidates = [("\(home)/Library/Application Support/PrismLauncher", L("Сборки и миры Minecraft", "Minecraft instances and worlds"))]
        case "com.overwolf.curseforge":
            candidates = [
                ("\(home)/curseforge", L("Сборки и миры Minecraft", "Minecraft instances and worlds")),
                ("\(home)/Documents/curseforge", L("Сборки и миры Minecraft", "Minecraft instances and worlds"))
            ]
        case "com.anthropic.claudefordesktop":
            candidates = [("\(home)/.claude", L("Данные Claude Code: история и настройки", "Claude Code data: history and settings"))]
        case "com.openai.codex":
            candidates = [
                ("\(home)/.codex", L("Данные Codex: история и настройки", "Codex data: history and settings")),
                ("\(home)/Library/Application Support/Codex", L("Файлы поддержки", "Support files"))
            ]
        case "com.google.geminimacos":
            candidates = [("\(home)/.gemini", L("Данные Gemini: история и настройки", "Gemini data: history and settings"))]
        default:
            if bundleID.hasPrefix("com.jetbrains.") {
                candidates = jetBrainsFolders(appURL: appURL, home: home)
            }
        }

        return candidates.compactMap { candidate in
            // The folder may be a symlink (Prism Launcher does this): measure what it points to
            let real = URL(fileURLWithPath: candidate.path).resolvingSymlinksInPath().path
            guard (try? SafetyGuard.validatePath(real, policy: .trash)) != nil else { return nil }
            let measured = DiskScanner.measure(at: URL(fileURLWithPath: real))
            return RelatedAppFile(
                path: real,
                kind: candidate.kind,
                size: measured.size,
                isSelected: false,
                selectsWithApp: false,
                isAccessDenied: measured.isAccessDenied
            )
        }
    }

    /// JetBrains names folders by product and version (IntelliJIdea2026.3); the product name comes from the app itself.
    /// Folders shared by all IDEs (Daemon and the like) are not included.
    private static func jetBrainsFolders(appURL: URL, home: String) -> [(path: String, kind: String)] {
        struct ProductInfo: Decodable { let dataDirectoryName: String }
        let infoURL = appURL.appendingPathComponent("Contents/Resources/product-info.json")
        guard let data = try? Data(contentsOf: infoURL),
              let info = try? JSONDecoder().decode(ProductInfo.self, from: data) else { return [] }
        let isVersion: (Character) -> Bool = { $0.isNumber || $0 == "." }
        let product = String(info.dataDirectoryName.reversed().drop(while: isVersion).reversed())
        guard !product.isEmpty else { return [] }

        let locations = [
            ("Application Support", L("Настройки и плагины IDE", "IDE settings and plugins")),
            ("Caches", L("Кэш и индексы IDE", "IDE cache and indexes")),
            ("Logs", L("Логи IDE", "IDE logs"))
        ]
        return locations.flatMap { folder, kind -> [(path: String, kind: String)] in
            let base = "\(home)/Library/\(folder)/JetBrains"
            let names = (try? FileManager.default.contentsOfDirectory(atPath: base)) ?? []
            return names
                .filter { name in
                    let version = name.dropFirst(product.count)
                    return name.hasPrefix(product) && !version.isEmpty && version.allSatisfy(isVersion)
                }
                .map { ("\(base)/\($0)", kind) }
        }
    }

    private static func detectArchitecture(bundle: Bundle?) -> AppArchitecture {
        // Read the file header ourselves instead of running lipo for every app. arm64e also reports ARM64
        guard let archs = bundle?.executableArchitectures?.map(\.intValue) else { return .unknown }
        let hasARM = archs.contains(NSBundleExecutableArchitectureARM64)
        let hasX86 = archs.contains(NSBundleExecutableArchitectureX86_64)

        if hasARM && hasX86 { return .universal }
        if hasARM { return .appleSilicon }
        if hasX86 { return .intelOnly }
        return .unknown
    }

    @MainActor
    static func quitRunningApp(bundleID: String) -> Bool {
        let running = NSRunningApplication.runningApplications(withBundleIdentifier: bundleID)
        var terminatedAny = false
        for app in running {
            if app.terminate() {
                terminatedAny = true
            }
        }
        return terminatedAny
    }
}
