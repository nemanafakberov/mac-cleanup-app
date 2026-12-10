import Foundation

enum LeftoversScanner {
    /// These folders are never treated as leftovers.
    private static let systemIgnorePrefixes: [String] = [
        "com.apple.",
        "apple",
        "icloud",
        "cloudkit",
        "coreservices",
        "addressbook",
        "calendars",
        "callhistory",
        "contacts",
        "dock",
        "finder",
        "fileprovider",
        "knowledge",
        "mobilesync",
        "preferences",
        "safari",
        "spotlight",
        "syncservices",
        "crashreporter",
        "diagnosticreports",
        "google",
        "mozilla",
        "microsoft",
        "adobe",
        "jetbrains",
        "maccleanup",
        "homebrew",
        "pip",
        "pnpm",
        "yarn",
        "go-build"
    ]

    /// macOS service folders without the com.apple. prefix. Exact names only.
    private static let systemFolderNames: Set<String> = [
        "clouddocs",
        "default.store",
        "differentialprivacy",
        "facetime",
        "familycircled",
        "geoservices",
        "homeenergyd",
        "icdd",
        "instruments",
        "intelligenceflow",
        "locationaccessstored",
        "music"
    ]

    static func scan() async -> [LeftoverItem] {
        let home = SafetyGuard.homePath
        let keepList = await KeepListStore.shared.load()
        let installed = collectInstalledIdentifiers()

        let locations: [(String, String)] = [
            ("Application Support", "\(home)/Library/Application Support"),
            ("Caches", "\(home)/Library/Caches"),
            ("Saved State", "\(home)/Library/Saved Application State"),
            ("HTTPStorages", "\(home)/Library/HTTPStorages"),
            ("Containers", "\(home)/Library/Containers")
        ]

        let fm = FileManager.default
        var results: [LeftoverItem] = []

        for (kind, dirPath) in locations {
            let dirURL = URL(fileURLWithPath: dirPath)
            guard let children = try? fm.contentsOfDirectory(
                at: dirURL,
                includingPropertiesForKeys: [.isSymbolicLinkKey],
                options: [.skipsHiddenFiles]
            ) else { continue }

            for url in children {
                let fullPath = url.path
                if keepList.contains(fullPath) { continue }

                let rv = try? url.resourceValues(forKeys: [.isSymbolicLinkKey])
                if rv?.isSymbolicLink == true { continue }

                let rawName = url.lastPathComponent
                let normalized = normalizeToken(rawName)
                if normalized.count < 3 { continue }
                if isSystemOrIgnored(rawName.lowercased()) { continue }
                if matchesInstalled(rawName: rawName, normalized: normalized, installed: installed) {
                    continue
                }

                let size = DiskScanner.itemSize(at: url)
                guard size >= 524_288 else { continue } // >= 512 KB

                results.append(LeftoverItem(
                    appName: prettifyName(rawName),
                    path: fullPath,
                    locationKind: kind,
                    size: size,
                    isSelected: false
                ))
            }
        }

        return results.sorted { $0.size > $1.size }
    }

    private struct InstalledSignatures {
        let bundleIDs: Set<String>
        let normalizedNames: Set<String>
    }

    private static func collectInstalledIdentifiers() -> InstalledSignatures {
        let fm = FileManager.default
        let appDirs = [
            "/Applications",
            "/System/Applications",
            "/System/Applications/Utilities",
            "\(SafetyGuard.homePath)/Applications"
        ]

        var bundleIDs: Set<String> = []
        var names: Set<String> = []

        for dir in appDirs {
            let url = URL(fileURLWithPath: dir)
            guard let items = try? fm.contentsOfDirectory(at: url, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles]) else { continue }
            for item in items where item.pathExtension == "app" {
                let appName = item.deletingPathExtension().lastPathComponent
                names.insert(normalizeToken(appName))
                if let bundle = Bundle(url: item), let bid = bundle.bundleIdentifier {
                    bundleIDs.insert(bid.lowercased())
                    // Parts of a bundle ID count as names too: "tinyspeck", "slackmacgap"
                    for part in bid.lowercased().split(separator: ".") where part.count >= 4 {
                        if part != "com" && part != "org" && part != "net" && part != "app" && part != "mac" && part != "macos" {
                            names.insert(String(part))
                        }
                    }
                }
            }
        }

        return InstalledSignatures(bundleIDs: bundleIDs, normalizedNames: names)
    }

    static func isSystemOrIgnored(_ lower: String) -> Bool {
        if systemFolderNames.contains(lower) { return true }
        for prefix in systemIgnorePrefixes {
            if lower == prefix || lower.hasPrefix(prefix) || lower.contains(".\(prefix)") {
                return true
            }
        }
        return false
    }

    private static func matchesInstalled(rawName: String, normalized: String, installed: InstalledSignatures) -> Bool {
        let lower = rawName.lowercased()
            .replacingOccurrences(of: ".savedstate", with: "")
            .replacingOccurrences(of: ".plist", with: "")

        if installed.bundleIDs.contains(lower) { return true }
        for bid in installed.bundleIDs {
            if lower.hasPrefix(bid) || bid.hasPrefix(lower) {
                return true
            }
        }

        if installed.normalizedNames.contains(normalized) { return true }
        for name in installed.normalizedNames where name.count >= 4 {
            if normalized.contains(name) || name.contains(normalized) {
                return true
            }
        }
        return false
    }

    private static func normalizeToken(_ str: String) -> String {
        let stripped = str.lowercased()
            .replacingOccurrences(of: ".savedstate", with: "")
            .replacingOccurrences(of: ".plist", with: "")
            .replacingOccurrences(of: ".binarycookies", with: "")
        return stripped.filter { $0.isLetter || $0.isNumber }
    }

    private static func prettifyName(_ raw: String) -> String {
        let cleaned = raw
            .replacingOccurrences(of: ".savedState", with: "")
            .replacingOccurrences(of: ".plist", with: "")
        if cleaned.contains("."), let last = cleaned.split(separator: ".").last, last.count >= 3 {
            return String(last)
        }
        return cleaned
    }
}
