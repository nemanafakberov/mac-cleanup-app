import Foundation

// MARK: - Models

struct ChromeExtensionInfo: Identifiable, Hashable, Codable, Sendable {
    let id: String // profile + extID
    let extensionID: String
    let profile: String
    let name: String
    let version: String
    let sensitivePermissions: [String]
    let path: String
    var isTrusted: Bool
}

struct SecuritySnapshot: Codable, Sendable {
    let date: Date
    let checkStatuses: [String: String] // check.id -> status.rawValue
    let chromeExtensionIDs: [String] // sorted extIDs
    let launchAgentLabels: [String] // sorted labels
}

struct SecurityDiffReport: Sendable {
    let previousDate: Date?
    let changes: [String]
}

struct SecurityAuditResult: Sendable {
    let checks: [SecurityCheckItem]
    let chromeExtensions: [ChromeExtensionInfo]
    let diff: SecurityDiffReport
}

// MARK: - Store

actor SecurityAuditStore {
    static let shared = SecurityAuditStore()

    private let trustedURL: URL
    private let snapshotURL: URL

    init() {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
            .appendingPathComponent("MacCleanup", isDirectory: true)
        try? FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)
        self.trustedURL = base.appendingPathComponent("trusted-extensions.json")
        self.snapshotURL = base.appendingPathComponent("security-snapshot.json")
    }

    func loadTrustedExtensions() -> Set<String> {
        guard let data = try? Data(contentsOf: trustedURL),
              let arr = try? JSONDecoder().decode([String].self, from: data) else {
            return []
        }
        return Set(arr)
    }

    func setTrusted(_ trusted: Bool, extensionID: String) {
        var set = loadTrustedExtensions()
        if trusted {
            set.insert(extensionID)
        } else {
            set.remove(extensionID)
        }
        if let data = try? JSONEncoder().encode(Array(set).sorted()) {
            try? data.write(to: trustedURL, options: .atomic)
        }
    }

    func loadLastSnapshot() -> SecuritySnapshot? {
        guard let data = try? Data(contentsOf: snapshotURL),
              let snap = try? JSONDecoder().decode(SecuritySnapshot.self, from: data) else {
            return nil
        }
        return snap
    }

    func saveSnapshot(_ snapshot: SecuritySnapshot) {
        if let data = try? JSONEncoder().encode(snapshot) {
            try? data.write(to: snapshotURL, options: .atomic)
        }
    }
}

// MARK: - Scanner

enum SecurityScanner {
    private static let highRiskPerms: Set<String> = [
        "<all_urls>", "http://*/*", "https://*/*", "*://*/*",
        "cookies", "webRequest", "webRequestBlocking", "declarativeNetRequest",
        "debugger", "proxy", "privacy", "management", "nativeMessaging",
        "clipboardRead", "history", "tabs", "scripting"
    ]

    static func runFullAudit() async -> SecurityAuditResult {
        let trusted = await SecurityAuditStore.shared.loadTrustedExtensions()
        let prevSnapshot = await SecurityAuditStore.shared.loadLastSnapshot()

        let checks: [SecurityCheckItem] = await withTaskGroup(of: (Int, SecurityCheckItem).self) { group in
            group.addTask { (0, await checkSIP()) }
            group.addTask { (1, await checkGatekeeper()) }
            group.addTask { (2, await checkFileVault()) }
            group.addTask { (3, await checkFirewall()) }
            group.addTask { (4, checkXProtect()) }
            group.addTask { (5, checkFullDiskAccess()) }

            var results: [(Int, SecurityCheckItem)] = []
            for await item in group {
                results.append(item)
            }
            return results.sorted { $0.0 < $1.0 }.map(\.1)
        }

        let extensions = await Task.detached(priority: .userInitiated) {
            scanChromeExtensions(trustedIDs: trusted)
        }.value

        let agentLabels = await StartupManager.scan().map(\.label).sorted()

        let currentSnap = SecuritySnapshot(
            date: Date(),
            checkStatuses: Dictionary(uniqueKeysWithValues: checks.map { ($0.id, $0.status.rawValue) }),
            chromeExtensionIDs: Array(Set(extensions.map(\.extensionID))).sorted(),
            launchAgentLabels: agentLabels
        )

        var changes: [String] = []
        if let prev = prevSnapshot {
            for check in checks {
                if let oldStatus = prev.checkStatuses[check.id], oldStatus != check.status.rawValue {
                    changes.append("\(check.title): \(EnumTitles.title(oldStatus)) → \(check.status.title)")
                }
            }
            let oldExts = Set(prev.chromeExtensionIDs)
            let newExts = Set(currentSnap.chromeExtensionIDs)
            for added in newExts.subtracting(oldExts).sorted() {
                let name = extensions.first(where: { $0.extensionID == added })?.name ?? added
                changes.append(L("Новое расширение Chrome: \(name) (\(added))", "New Chrome extension: \(name) (\(added))"))
            }
            for removed in oldExts.subtracting(newExts).sorted() {
                changes.append(L("Удалено расширение Chrome: \(removed)", "Chrome extension removed: \(removed)"))
            }

            let oldAgents = Set(prev.launchAgentLabels)
            let newAgents = Set(currentSnap.launchAgentLabels)
            for added in newAgents.subtracting(oldAgents).sorted() {
                changes.append(L("Новый агент автозагрузки: \(added)", "New startup agent: \(added)"))
            }
            for removed in oldAgents.subtracting(newAgents).sorted() {
                changes.append(L("Удалён агент автозагрузки: \(removed)", "Startup agent removed: \(removed)"))
            }
        }

        await SecurityAuditStore.shared.saveSnapshot(currentSnap)

        return SecurityAuditResult(
            checks: checks,
            chromeExtensions: extensions,
            diff: SecurityDiffReport(previousDate: prevSnapshot?.date, changes: changes)
        )
    }

    // MARK: - Chrome Extensions

    private static func scanChromeExtensions(trustedIDs: Set<String>) -> [ChromeExtensionInfo] {
        let fm = FileManager.default
        let chromeBase = "\(SafetyGuard.homePath)/Library/Application Support/Google/Chrome"
        guard let profiles = try? fm.contentsOfDirectory(atPath: chromeBase) else { return [] }

        var results: [ChromeExtensionInfo] = []

        for profile in profiles where profile == "Default" || profile.hasPrefix("Profile ") {
            let extRoot = "\(chromeBase)/\(profile)/Extensions"
            guard let extIDs = try? fm.contentsOfDirectory(atPath: extRoot) else { continue }

            for extID in extIDs where !extID.hasPrefix(".") && extID != "Temp" {
                let extDir = "\(extRoot)/\(extID)"
                guard let versions = try? fm.contentsOfDirectory(atPath: extDir),
                      let latestVer = versions.filter({ !$0.hasPrefix(".") }).sorted().last else { continue }
                let verDir = "\(extDir)/\(latestVer)"
                let manifestPath = "\(verDir)/manifest.json"
                guard let data = try? Data(contentsOf: URL(fileURLWithPath: manifestPath)),
                      let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { continue }

                var rawName = (json["name"] as? String) ?? extID
                if rawName.hasPrefix("__MSG_"), rawName.hasSuffix("__") {
                    let msgKey = String(rawName.dropFirst(6).dropLast(2))
                    if let localized = resolveChromeLocaleMessage(verDir: verDir, key: msgKey) {
                        rawName = localized
                    }
                }

                let version = (json["version"] as? String) ?? latestVer
                var perms: [String] = []
                if let p = json["permissions"] as? [String] { perms.append(contentsOf: p) }
                if let hp = json["host_permissions"] as? [String] { perms.append(contentsOf: hp) }

                let sensitive = Array(Set(perms.filter { perm in
                    highRiskPerms.contains(perm) || perm.contains("://*/*") || perm == "<all_urls>"
                })).sorted()

                results.append(ChromeExtensionInfo(
                    id: "\(profile)_\(extID)",
                    extensionID: extID,
                    profile: profile,
                    name: rawName,
                    version: version,
                    sensitivePermissions: sensitive,
                    path: verDir,
                    isTrusted: trustedIDs.contains(extID)
                ))
            }
        }

        return results.sorted {
            if $0.isTrusted != $1.isTrusted { return !$0.isTrusted }
            if $0.sensitivePermissions.count != $1.sensitivePermissions.count {
                return $0.sensitivePermissions.count > $1.sensitivePermissions.count
            }
            return $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending
        }
    }

    private static func resolveChromeLocaleMessage(verDir: String, key: String) -> String? {
        for locale in ["ru", "en", "en_US"] {
            let path = "\(verDir)/_locales/\(locale)/messages.json"
            guard let data = try? Data(contentsOf: URL(fileURLWithPath: path)),
                  let dict = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { continue }
            if let entry = dict[key] as? [String: Any], let msg = entry["message"] as? String, !msg.isEmpty {
                return msg
            }
            for (k, v) in dict where k.lowercased() == key.lowercased() {
                if let entry = v as? [String: Any], let msg = entry["message"] as? String, !msg.isEmpty {
                    return msg
                }
            }
        }
        return nil
    }

    // MARK: - System Checks

    private static func checkSIP() async -> SecurityCheckItem {
        let out = await ShellRunner.run("/usr/bin/csrutil", args: ["status"])
        let text = out.stdout.trimmingCharacters(in: .whitespacesAndNewlines)
        let enabled = text.lowercased().contains("enabled")
        return SecurityCheckItem(
            id: "sip",
            title: "System Integrity Protection (SIP)",
            status: enabled ? .ok : .critical,
            detail: enabled ? L("Системные файлы защищены.", "System files are protected.") : (text.isEmpty ? L("Не удалось определить", "Couldn’t determine") : text),
            recommendation: enabled ? nil : L("Включите в режиме восстановления: csrutil enable.", "Enable it in Recovery mode: csrutil enable.")
        )
    }

    private static func checkGatekeeper() async -> SecurityCheckItem {
        let out = await ShellRunner.run("/usr/sbin/spctl", args: ["--status"])
        let combined = (out.stdout + " " + out.stderr).trimmingCharacters(in: .whitespacesAndNewlines)
        let enabled = combined.lowercased().contains("assessments enabled")
        return SecurityCheckItem(
            id: "gatekeeper",
            title: "Gatekeeper",
            status: enabled ? .ok : .critical,
            detail: enabled ? L("Подписи приложений проверяются.", "App signatures are checked.") : combined,
            recommendation: enabled ? nil : L("Системные настройки → Конфиденциальность и безопасность.", "System Settings → Privacy & Security.")
        )
    }

    private static func checkFileVault() async -> SecurityCheckItem {
        let out = await ShellRunner.run("/usr/bin/fdesetup", args: ["status"])
        let text = (out.stdout + " " + out.stderr).trimmingCharacters(in: .whitespacesAndNewlines)
        let isOn = text.lowercased().contains("filevault is on")
        return SecurityCheckItem(
            id: "filevault",
            title: L("FileVault (шифрование диска)", "FileVault (disk encryption)"),
            status: isOn ? .ok : .warning,
            detail: isOn ? L("Системный диск зашифрован.", "The system disk is encrypted.") : L("Диск не зашифрован.", "The disk is not encrypted."),
            recommendation: isOn ? nil : L("Системные настройки → Конфиденциальность и безопасность → FileVault.", "System Settings → Privacy & Security → FileVault.")
        )
    }

    private static func checkFirewall() async -> SecurityCheckItem {
        let out = await ShellRunner.run("/usr/libexec/ApplicationFirewall/socketfilterfw", args: ["--getglobalstate"])
        let text = out.stdout.trimmingCharacters(in: .whitespacesAndNewlines)
        let isOn = text.lowercased().contains("enabled") || text.contains("state = 1") || text.contains("state = 2")
        return SecurityCheckItem(
            id: "firewall",
            title: L("Брандмауэр macOS", "macOS Firewall"),
            status: isOn ? .ok : .warning,
            detail: isOn ? L("Работает.", "On.") : L("Отключён.", "Off."),
            recommendation: isOn ? nil : L("Системные настройки → Сеть → Брандмауэр.", "System Settings → Network → Firewall.")
        )
    }

    private static func checkXProtect() -> SecurityCheckItem {
        let plistPaths = [
            "/Library/Apple/System/Library/CoreServices/XProtect.bundle/Contents/Info.plist",
            "/System/Library/CoreServices/XProtect.bundle/Contents/Info.plist"
        ]

        for path in plistPaths {
            let url = URL(fileURLWithPath: path)
            guard let data = try? Data(contentsOf: url),
                  let dict = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any] else {
                continue
            }
            let version = (dict["CFBundleShortVersionString"] as? String) ?? L("неизвестно", "unknown")
            let attrs = try? FileManager.default.attributesOfItem(atPath: path)
            let modDate = attrs?[.modificationDate] as? Date
            let dateStr = modDate.map { DateFormatter.localizedString(from: $0, dateStyle: .medium, timeStyle: .none) } ?? "—"
            return SecurityCheckItem(
                id: "xprotect",
                title: L("XProtect (базы угроз Apple)", "XProtect (Apple threat definitions)"),
                status: .ok,
                detail: L("Версия \(version), обновлено \(dateStr).", "Version \(version), updated \(dateStr)."),
                recommendation: nil
            )
        }

        return SecurityCheckItem(
            id: "xprotect",
            title: L("XProtect (базы угроз Apple)", "XProtect (Apple threat definitions)"),
            status: .info,
            detail: L("Версию определить не удалось. macOS обновляет базы сама.", "Couldn’t determine the version. macOS updates the definitions itself."),
            recommendation: nil
        )
    }

    private static func checkFullDiskAccess() -> SecurityCheckItem {
        let hasFDA = SafetyGuard.hasFullDiskAccess()
        return SecurityCheckItem(
            id: "fda",
            title: L("Полный доступ к диску", "Full Disk Access"),
            status: hasFDA ? .ok : .warning,
            detail: hasFDA
                ? L("Выдан.", "Granted.")
                : L("Без него часть кэшей и остатков не видна.", "Without it some caches and leftovers stay hidden."),
            recommendation: hasFDA ? nil : L("Системные настройки → Конфиденциальность и безопасность → Полный доступ к диску.", "System Settings → Privacy & Security → Full Disk Access.")
        )
    }
}
