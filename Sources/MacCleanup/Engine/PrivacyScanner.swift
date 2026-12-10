import AppKit
import Foundation

enum PrivacyGroupKind: String, CaseIterable, Identifiable, Sendable {
    case browsers = "Активность в браузерах"
    case system = "Активность системы"

    var id: String { rawValue }
    var icon: String {
        switch self {
        case .browsers: return "globe"
        case .system: return "clock.arrow.circlepath"
        }
    }
}

struct PrivacyItem: Identifiable, Hashable, Sendable {
    let id: String
    let group: PrivacyGroupKind
    let title: String
    let subtitle: String
    let path: String? // nil for the clipboard
    let sizeBytes: Int64
    var commandCount: Int? = nil
    let isLowRisk: Bool
    var isSelected: Bool
    let previewLines: [String]
}

enum PrivacyScanner {
    static func scan() async -> [PrivacyItem] {
        await Task.detached(priority: .userInitiated) {
            var items: [PrivacyItem] = []
            let home = SafetyGuard.homePath
            let fm = FileManager.default

            let chromeBase = "\(home)/Library/Application Support/Google/Chrome"
            if let entries = try? fm.contentsOfDirectory(atPath: chromeBase) {
                let profiles = entries.filter { $0 == "Default" || $0.hasPrefix("Profile ") }.sorted()
                for profile in profiles {
                    let pDir = "\(chromeBase)/\(profile)"
                    let historyPath = "\(pDir)/History"
                    if fm.fileExists(atPath: historyPath) {
                        let sz = DiskScanner.itemSize(at: URL(fileURLWithPath: historyPath))
                        items.append(PrivacyItem(
                            id: "chrome_history_\(profile)",
                            group: .browsers,
                            title: L("Chrome (\(profile)): история просмотров и загрузок", "Chrome (\(profile)): browsing and download history"),
                            subtitle: historyPath,
                            path: historyPath,
                            sizeBytes: sz,
                            isLowRisk: true,
                            isSelected: false,
                            previewLines: []
                        ))
                    }
                    let faviconsPath = "\(pDir)/Favicons"
                    if fm.fileExists(atPath: faviconsPath) {
                        let sz = DiskScanner.itemSize(at: URL(fileURLWithPath: faviconsPath))
                        items.append(PrivacyItem(
                            id: "chrome_favicons_\(profile)",
                            group: .browsers,
                            title: L("Chrome (\(profile)): значки сайтов", "Chrome (\(profile)): site icons"),
                            subtitle: faviconsPath,
                            path: faviconsPath,
                            sizeBytes: sz,
                            isLowRisk: true,
                            isSelected: false,
                            previewLines: []
                        ))
                    }
                }
            }

            let safariHistory = "\(home)/Library/Safari/History.db"
            if fm.fileExists(atPath: safariHistory) {
                let sz = DiskScanner.itemSize(at: URL(fileURLWithPath: safariHistory))
                if sz > 0 {
                    items.append(PrivacyItem(
                        id: "safari_history",
                        group: .browsers,
                        title: L("Safari: история просмотров", "Safari: browsing history"),
                        subtitle: safariHistory,
                        path: safariHistory,
                        sizeBytes: sz,
                        isLowRisk: true,
                        isSelected: false,
                        previewLines: []
                    ))
                }
            }

            let clipboardString = await MainActor.run {
                NSPasteboard.general.string(forType: .string)
            }
            if let clip = clipboardString, !clip.isEmpty {
                let preview = clip.split(separator: "\n").prefix(5).map { String($0.prefix(120)) }
                items.append(PrivacyItem(
                    id: "system_clipboard",
                    group: .system,
                    title: L("Буфер обмена", "Clipboard"),
                    subtitle: L("Скопированный текст", "Copied text"),
                    path: nil,
                    sizeBytes: Int64(clip.utf8.count),
                    isLowRisk: true,
                    isSelected: false,
                    previewLines: preview
                ))
            }

            let zshHistory = "\(home)/.zsh_history"
            if fm.fileExists(atPath: zshHistory),
               let data = try? Data(contentsOf: URL(fileURLWithPath: zshHistory)),
               let text = String(data: data, encoding: .utf8) ?? String(data: data, encoding: .isoLatin1) {
                let rawLines = text.split(separator: "\n").map(String.init)
                let cleaned = rawLines.map { line -> String in
                    if let idx = line.firstIndex(of: ";"), line.hasPrefix(": ") {
                        return String(line[line.index(after: idx)...])
                    }
                    return line
                }.filter { !$0.isEmpty }

                let preview = Array(cleaned.suffix(25).reversed())
                items.append(PrivacyItem(
                    id: "system_zsh_history",
                    group: .system,
                    title: L("История терминала (zsh)", "Terminal history (zsh)"),
                    subtitle: zshHistory,
                    path: zshHistory,
                    sizeBytes: Int64(data.count),
                    commandCount: cleaned.count,
                    isLowRisk: false,
                    isSelected: false,
                    previewLines: preview
                ))
            }

            return items
        }.value
    }

    @MainActor
    static func clean(items: [PrivacyItem]) -> (cleanedCount: Int, freedBytes: Int64, errors: [String]) {
        let fm = FileManager.default
        var cleaned = 0
        var freed: Int64 = 0
        var errors: [String] = []

        for item in items {
            if item.id == "system_clipboard" {
                NSPasteboard.general.clearContents()
                cleaned += 1
                freed += item.sizeBytes
                continue
            }

            guard let path = item.path else { continue }
            do {
                let url = try SafetyGuard.validatePath(path, policy: .trash)
                if item.id == "system_zsh_history" {
                    // Truncate instead of deleting: zsh keeps writing to the same file
                    try "".write(toFile: path, atomically: true, encoding: .utf8)
                } else {
                    var res: NSURL?
                    try fm.trashItem(at: url, resultingItemURL: &res)
                }
                cleaned += 1
                freed += item.sizeBytes
            } catch {
                errors.append("\(item.title): \(error.localizedDescription)")
            }
        }
        return (cleaned, freed, errors)
    }
}
