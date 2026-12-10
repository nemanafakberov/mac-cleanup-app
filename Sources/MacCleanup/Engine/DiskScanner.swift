import Foundation

enum DiskScanner {
    /// Space taken on disk (allocated size); symlinks are not followed.
    static func itemSize(at url: URL) -> Int64 {
        let fm = FileManager.default
        let keys: Set<URLResourceKey> = [
            .isRegularFileKey,
            .isSymbolicLinkKey,
            .isDirectoryKey,
            .totalFileAllocatedSizeKey,
            .fileAllocatedSizeKey,
            .fileSizeKey
        ]

        guard let values = try? url.resourceValues(forKeys: keys) else { return 0 }
        if values.isSymbolicLink == true { return 0 }

        if values.isRegularFile == true {
            return Int64(values.totalFileAllocatedSize ?? values.fileAllocatedSize ?? values.fileSize ?? 0)
        }

        guard values.isDirectory == true else { return 0 }

        var total: Int64 = 0
        guard let enumerator = fm.enumerator(
            at: url,
            includingPropertiesForKeys: Array(keys),
            options: []
        ) else {
            return 0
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
        return total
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
            let sz = itemSize(at: url)
            return DiskNode(name: name, path: url.path, size: sz, isDirectory: true, isLikelyCache: cacheHint)
        }

        guard let contents = try? fm.contentsOfDirectory(
            at: url,
            includingPropertiesForKeys: keys,
            options: []
        ) else {
            return DiskNode(name: name, path: url.path, size: 0, isDirectory: true, isLikelyCache: cacheHint)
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
                if let node, node.size > 0 {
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
            children: children
        )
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
