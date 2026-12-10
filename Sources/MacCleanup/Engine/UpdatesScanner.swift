import Foundation

struct BrewOutdatedItem: Identifiable, Hashable, Sendable {
    let id: String
    let name: String
    let isCask: Bool
    let installedVersion: String
    let currentVersion: String
}

struct JavaInstallation: Identifiable, Hashable, Sendable {
    let id: String
    let version: String
    let vendor: String
    let arch: String
    let path: String
}

struct UpdatesReport: Sendable {
    let macOSUpdates: [String]
    let brewOutdated: [BrewOutdatedItem]
    let brewAvailable: Bool
    let javaVersions: [JavaInstallation]
}

enum UpdatesScanner {
    static func scanAll() async -> UpdatesReport {
        await Task.detached(priority: .userInitiated) {
            async let brewRes = scanHomebrew()
            async let javaRes = scanJava()
            async let macRes = scanMacOS()

            let (brewOK, brewItems) = await brewRes
            let javas = await javaRes
            let macUpdates = await macRes

            return UpdatesReport(
                macOSUpdates: macUpdates,
                brewOutdated: brewItems,
                brewAvailable: brewOK,
                javaVersions: javas
            )
        }.value
    }

    private static func scanHomebrew() async -> (Bool, [BrewOutdatedItem]) {
        guard let brewPath = ShellRunner.findBinary("brew") else {
            return (false, [])
        }
        let out = await ShellRunner.run(brewPath, args: ["outdated", "--json=v2"], timeoutSeconds: 45)
        guard out.exitCode == 0, let data = out.stdout.data(using: .utf8) else {
            return (true, [])
        }

        struct BrewJSON: Decodable {
            struct Formula: Decodable {
                let name: String
                let installed_versions: [String]
                let current_version: String
            }
            struct Cask: Decodable {
                let name: String
                let installed_versions: [String]?
                let installed_version: String?
                let current_version: String
            }
            let formulae: [Formula]?
            let casks: [Cask]?
        }

        guard let parsed = try? JSONDecoder().decode(BrewJSON.self, from: data) else {
            return (true, [])
        }

        var items: [BrewOutdatedItem] = []
        for f in parsed.formulae ?? [] {
            items.append(BrewOutdatedItem(
                id: "formula_\(f.name)",
                name: f.name,
                isCask: false,
                installedVersion: f.installed_versions.last ?? "—",
                currentVersion: f.current_version
            ))
        }
        for c in parsed.casks ?? [] {
            items.append(BrewOutdatedItem(
                id: "cask_\(c.name)",
                name: c.name,
                isCask: true,
                installedVersion: c.installed_versions?.last ?? c.installed_version ?? "—",
                currentVersion: c.current_version
            ))
        }
        return (true, items.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending })
    }

    private static func scanJava() async -> [JavaInstallation] {
        // java_home -V writes the list to stderr
        let out = await ShellRunner.run("/usr/libexec/java_home", args: ["-V"], timeoutSeconds: 10)
        let text = out.stderr + "\n" + out.stdout
        var list: [JavaInstallation] = []

        for rawLine in text.split(separator: "\n") {
            let line = rawLine.trimmingCharacters(in: .whitespaces)
            guard line.contains(") \""), line.contains("/Contents/Home") || line.contains("/Library/") else { continue }
            // Example: 21.0.5 (arm64) "Eclipse Adoptium" - "OpenJDK 21.0.5" /Library/Java/...
            let parts = line.components(separatedBy: " - ")
            let left = parts.first ?? line
            let right = parts.count > 1 ? parts[1] : ""

            let version = left.split(separator: " ").first.map(String.init) ?? "Java"
            var arch = "—"
            if let open = left.firstIndex(of: "("), let close = left.firstIndex(of: ")"), open < close {
                arch = String(left[left.index(after: open)..<close])
            }
            var vendor = "JDK"
            if let q1 = left.firstIndex(of: "\""), let q2 = left[left.index(after: q1)...].firstIndex(of: "\"") {
                vendor = String(left[left.index(after: q1)..<q2])
            }
            var path = right
            if let slashIdx = right.firstIndex(of: "/") {
                path = String(right[slashIdx...]).trimmingCharacters(in: .whitespaces)
            }

            list.append(JavaInstallation(
                id: "\(version)_\(path)",
                version: version,
                vendor: vendor,
                arch: arch,
                path: path
            ))
        }
        return list
    }

    private static func scanMacOS() async -> [String] {
        let out = await ShellRunner.run("/usr/sbin/softwareupdate", args: ["-l", "--no-scan"], timeoutSeconds: 20)
        let combined = out.stdout + "\n" + out.stderr
        var updates: [String] = []
        for rawLine in combined.split(separator: "\n") {
            let line = rawLine.trimmingCharacters(in: .whitespaces)
            if line.hasPrefix("* Label:") || line.hasPrefix("Title:") {
                let clean = line
                    .replacingOccurrences(of: "* Label:", with: "")
                    .replacingOccurrences(of: "Title:", with: "")
                    .trimmingCharacters(in: .whitespaces)
                if !clean.isEmpty { updates.append(clean) }
            }
        }
        return updates
    }

    /// Upgrades one package, or all of them without an argument.
    static func upgradeHomebrew(_ item: BrewOutdatedItem? = nil) async -> Result<String, Error> {
        await Task.detached(priority: .userInitiated) {
            guard let brewPath = ShellRunner.findBinary("brew") else {
                return .failure(NSError(domain: "UpdatesScanner", code: 1, userInfo: [NSLocalizedDescriptionKey: L("Homebrew не найден", "Homebrew not found")]))
            }
            var args = ["upgrade"]
            if let item {
                args += item.isCask ? ["--cask", item.name] : [item.name]
            }
            let out = await ShellRunner.run(brewPath, args: args, timeoutSeconds: item == nil ? 300 : 180)
            if out.exitCode == 0 {
                return .success(item.map { L("Обновлено: \($0.name) → \($0.currentVersion)", "Updated: \($0.name) → \($0.currentVersion)") } ?? L("Пакеты Homebrew обновлены", "Homebrew packages updated"))
            }
            let err = out.stderr.trimmingCharacters(in: .whitespacesAndNewlines)
            return .failure(NSError(domain: "UpdatesScanner", code: Int(out.exitCode), userInfo: [NSLocalizedDescriptionKey: err.isEmpty ? L("Ошибка brew upgrade", "brew upgrade failed") : err]))
        }.value
    }
}
