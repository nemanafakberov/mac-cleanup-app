import Foundation

enum DiskScanner {
    /// Space taken on disk (allocated size); symlinks are not followed.
    static func itemSize(at url: URL) -> Int64 {
        measure(at: url).size
    }

    /// isAccessDenied: macOS refused to open something inside, so the size is incomplete.
    static func measure(at url: URL) -> (size: Int64, isAccessDenied: Bool) {
        let fm = FileManager.default
        let keys: Set<URLResourceKey> = [
            .isRegularFileKey,
            .isSymbolicLinkKey,
            .isDirectoryKey,
            .totalFileAllocatedSizeKey,
            .fileAllocatedSizeKey,
            .fileSizeKey
        ]

        let values: URLResourceValues
        do { values = try url.resourceValues(forKeys: keys) } catch { return (0, isPermissionError(error)) }
        if values.isSymbolicLink == true { return (0, false) }

        if values.isRegularFile == true {
            return (Int64(values.totalFileAllocatedSize ?? values.fileAllocatedSize ?? values.fileSize ?? 0), false)
        }

        guard values.isDirectory == true else { return (0, false) }

        var total: Int64 = 0
        var isAccessDenied = false
        guard let enumerator = fm.enumerator(
            at: url,
            includingPropertiesForKeys: Array(keys),
            options: [],
            errorHandler: { _, error in
                if isPermissionError(error) { isAccessDenied = true }
                return true
            }
        ) else {
            return (0, false)
        }

        // Walk all files, hidden ones included; skip symlinks without skipDescendants(),
        // because calling skipDescendants() on a symlink in NSDirectoryEnumerator skips the whole parent folder.
        for case let fileURL as URL in enumerator {
            guard let rv = try? fileURL.resourceValues(forKeys: keys) else { continue }
            if rv.isSymbolicLink == true {
                continue
            }
            if rv.isRegularFile == true {
                total += Int64(rv.totalFileAllocatedSize ?? rv.fileAllocatedSize ?? rv.fileSize ?? 0)
            }
        }
        return (total, isAccessDenied)
    }

    private static func isPermissionError(_ error: Error) -> Bool {
        (error as? CocoaError)?.code == .fileReadNoPermission
    }

    static func scanSpaceMap(rootPath: String, maxDepth: Int = 2) async -> DiskNode {
        let rootURL = URL(fileURLWithPath: (rootPath as NSString).expandingTildeInPath).standardizedFileURL
        return await buildNode(url: rootURL, depth: 0, maxDepth: maxDepth)
    }

    private static func buildNode(url: URL, depth: Int, maxDepth: Int) async -> DiskNode {
        let fm = FileManager.default
        let keys: [URLResourceKey] = [.isDirectoryKey, .isSymbolicLinkKey, .totalFileAllocatedSizeKey, .fileSizeKey]
        let name = url.lastPathComponent.isEmpty ? url.path : url.lastPathComponent
        let cacheHint = isLikelyCachePath(url.path)

        guard let rv = try? url.resourceValues(forKeys: Set(keys)), rv.isSymbolicLink != true else {
            return DiskNode(name: name, path: url.path, size: 0, isDirectory: false)
        }

        if rv.isDirectory != true {
            let sz = Int64(rv.totalFileAllocatedSize ?? rv.fileSize ?? 0)
            return DiskNode(name: name, path: url.path, size: sz, isDirectory: false, isLikelyCache: cacheHint)
        }

        if depth >= maxDepth {
            let measured = measure(at: url)
            return DiskNode(name: name, path: url.path, size: measured.size, isDirectory: true, isLikelyCache: cacheHint, isAccessDenied: measured.isAccessDenied)
        }

        guard let contents = try? fm.contentsOfDirectory(
            at: url,
            includingPropertiesForKeys: keys,
            options: []
        ) else {
            return DiskNode(name: name, path: url.path, size: 0, isDirectory: true, isLikelyCache: cacheHint, isAccessDenied: true)
        }

        let children: [DiskNode] = await withTaskGroup(of: DiskNode?.self) { group in
            for childURL in contents {
                // System mount points
                if childURL.path == "/Volumes" || childURL.path == "/System/Volumes" { continue }
                group.addTask {
                    await buildNode(url: childURL, depth: depth + 1, maxDepth: maxDepth)
                }
            }
            var result: [DiskNode] = []
            for await node in group {
                if let node, node.size > 0 || node.isAccessDenied {
                    result.append(node)
                }
            }
            return result.sorted { $0.size > $1.size }
        }

        let total = children.reduce(0) { $0 + $1.size }
        return DiskNode(
            name: name,
            path: url.path,
            size: total,
            isDirectory: true,
            isLikelyCache: cacheHint,
            isAccessDenied: children.contains(where: \.isAccessDenied),
            children: children
        )
    }

    /// Large folders that belong to no app in the list. Shown for information, never deleted from here.
    static func otherUsageCandidates(home: String, uid: uid_t) -> [(title: String, hint: String, path: String, action: OtherUsageAction?)] {
        let assets = "/System/Library/AssetsV2/com_apple_MobileAsset_"
        return [
            (L("Индекс поиска Spotlight", "Spotlight search index"), L("Если занимает гигабайты, индекс можно пересоздать", "If it takes gigabytes, it can be rebuilt"), "\(home)/Library/Metadata/CoreSpotlight", .trashSpotlightIndex),
            ("Homebrew", L("Очистка убирает только старые версии, установленные пакеты остаются", "Cleanup removes old versions only, installed packages stay"), "/opt/homebrew", .brewCleanup),
            (L("Системы симуляторов iOS", "iOS Simulator runtimes"), L("Нужны для запуска симулятора, скачиваются заново в Xcode", "Needed to run the simulator, can be downloaded again in Xcode"), "\(assets)iOSSimulatorRuntime", .deleteSimulatorRuntimes),
            (L("Документация Apple для разработчиков", "Apple developer documentation"), L("Загружается для Xcode", "Downloaded for Xcode"), "\(assets)AppleDeveloperDocumentation", .openXcode),
            (L("Временные файлы Claude Code", "Claude Code temporary files"), L("Рабочие файлы сессий", "Session working files"), "/private/tmp/claude-\(uid)", nil),
            (L("Проекты IDE", "IDE projects"), L("Ваш код и сборки", "Your code and builds"), "\(home)/IdeaProjects", nil),
            (L("Общий кэш инструментов", "Shared tool cache"), "~/.cache", "\(home)/.cache", nil),
            (L("Кэш Gradle", "Gradle cache"), "~/.gradle", "\(home)/.gradle", nil),
            (L("Библиотеки Maven", "Maven libraries"), "~/.m2", "\(home)/.m2", nil),
            (L("Пакеты npm", "npm packages"), "~/.npm", "\(home)/.npm", nil)
        ]
    }

    static func scanOtherUsage() async -> [OtherUsageItem] {
        await Task.detached {
            otherUsageCandidates(home: SafetyGuard.homePath, uid: getuid()).compactMap { candidate -> OtherUsageItem? in
                guard FileManager.default.fileExists(atPath: candidate.path) else { return nil }
                let measured = measure(at: URL(fileURLWithPath: candidate.path))
                guard measured.size > 0 || measured.isAccessDenied else { return nil }
                return OtherUsageItem(title: candidate.title, hint: candidate.hint, path: candidate.path, size: measured.size, isAccessDenied: measured.isAccessDenied, action: candidate.action)
            }
            .sorted { $0.size > $1.size }
        }.value
    }

    /// Runs the cleanup behind a button on the "Outside apps" tab. Returns an error text or nil.
    static func perform(_ action: OtherUsageAction, on item: OtherUsageItem) async -> String? {
        let command: (binary: String, args: [String])
        switch action {
        case .trashSpotlightIndex:
            return await SafetyGuard.delete(paths: [(item.path, item.size)], policy: .trash).failures.first
        case .openXcode:
            let opened = await ShellRunner.run("/usr/bin/open", args: ["-b", "com.apple.dt.Xcode"])
            return opened.exitCode == 0 ? nil : opened.stderr
        case .brewCleanup:
            command = ("brew", ["cleanup"])
        case .deleteSimulatorRuntimes:
            command = ("xcrun", ["simctl", "runtime", "delete", "all"])
        }
        guard let path = ShellRunner.findBinary(command.binary) else {
            return L("\(command.binary) не найден", "\(command.binary) not found")
        }
        let result = await ShellRunner.run(path, args: command.args, timeoutSeconds: 300)
        return result.exitCode == 0 ? nil : result.stderr
    }

    private static func isLikelyCachePath(_ path: String) -> Bool {
        let lower = path.lowercased()
        let markers = [
            "/caches", "/cache", "deriveddata", "coresimulator", "devicesupport",
            "node_modules", "/.gradle", "/.cargo", "/.npm", "/.trash",
            "docker", "logs", "crashreporter", "downloads"
        ]
        return markers.contains { lower.contains($0) }
    }

    /// Internals of a git repository and the Telegram database: deleting a single file corrupts the whole store.
    private static func isInternalStorage(_ url: URL) -> Bool {
        if url.lastPathComponent == ".git" { return true }
        return url.lastPathComponent == "db" && url.path.contains("keepcoder.Telegram")
            && url.deletingLastPathComponent().lastPathComponent == "postbox"
    }

    static func scanLargeFiles(minSizeMB: Int = 50, rootPath: String = SafetyGuard.homePath) async -> [LargeFileItem] {
        let minBytes = Int64(minSizeMB) * 1_048_576
        let rootURL = URL(fileURLWithPath: rootPath)
        let fm = FileManager.default
        let keys: [URLResourceKey] = [
            .isRegularFileKey,
            .isSymbolicLinkKey,
            .isDirectoryKey,
            .isPackageKey,
            .fileSizeKey,
            .totalFileAllocatedSizeKey,
            .contentAccessDateKey,
            .contentModificationDateKey
        ]

        let skipDirs: Set<String> = [
            "\(rootPath)/Library/Mail",
            "\(rootPath)/Library/Messages",
            "\(rootPath)/Library/Mobile Documents",
            "\(rootPath)/Library/CloudStorage",
            "\(rootPath)/Pictures/Photos Library.photoslibrary",
            // Already deleted items, Spotlight indexes and the Telegram Desktop session
            "\(rootPath)/.Trash",
            "\(rootPath)/Library/Metadata",
            "\(rootPath)/Library/Application Support/Telegram Desktop/tdata"
        ]

        var results: [LargeFileItem] = []

        guard let enumerator = fm.enumerator(
            at: rootURL,
            includingPropertiesForKeys: keys,
            options: [.skipsPackageDescendants]
        ) else {
            return []
        }

        while let url = enumerator.nextObject() as? URL {
            let path = url.path
            if skipDirs.contains(path) || isInternalStorage(url) {
                enumerator.skipDescendants()
                continue
            }
            guard let rv = try? url.resourceValues(forKeys: Set(keys)) else { continue }
            if rv.isSymbolicLink == true {
                continue
            }
            guard rv.isRegularFile == true else { continue }

            let size = Int64(rv.totalFileAllocatedSize ?? rv.fileSize ?? 0)
            guard size >= minBytes else { continue }

            let kind = classifyLargeFile(url: url)
            results.append(LargeFileItem(
                name: url.lastPathComponent,
                path: path,
                size: size,
                lastOpenedDate: rv.contentAccessDate,
                modifiedDate: rv.contentModificationDate,
                kind: kind
            ))
        }

        return results.sorted { $0.size > $1.size }
    }

    private static func classifyLargeFile(url: URL) -> LargeFileKind {
        let ext = url.pathExtension.lowercased()
        let videoExts: Set<String> = ["mp4", "mov", "mkv", "avi", "webm", "m4v", "prores", "ts"]
        let archiveExts: Set<String> = ["zip", "tar", "gz", "tgz", "bz2", "xz", "7z", "rar", "dmg", "iso", "pkg", "xip"]
        let devExts: Set<String> = ["raw", "qcow2", "vmdk", "img", "ipsw", "ipa", "apk", "jar", "war", "dylib", "a", "o", "bc"]

        if videoExts.contains(ext) { return .video }
        if archiveExts.contains(ext) { return .archive }
        if devExts.contains(ext) || url.path.contains("/Developer/") || url.path.contains("Docker") { return .developer }
        return .other
    }
}
