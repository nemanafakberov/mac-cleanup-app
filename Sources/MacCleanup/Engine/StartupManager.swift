import Foundation

enum StartupManager {
    static func scan() async -> [StartupItem] {
        let home = SafetyGuard.homePath
        let loadedLabels = await fetchLoadedLabels()

        let dirs: [(StartupScope, String, Bool)] = [
            (.userAgent, "\(home)/Library/LaunchAgents", true),
            (.globalAgent, "/Library/LaunchAgents", false),
            (.globalDaemon, "/Library/LaunchDaemons", false)
        ]

        let fm = FileManager.default
        var items: [StartupItem] = []

        for (scope, dir, canToggle) in dirs {
            let dirURL = URL(fileURLWithPath: dir)
            guard let files = try? fm.contentsOfDirectory(at: dirURL, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles]) else { continue }

            for url in files where url.pathExtension == "plist" {
                guard let data = try? Data(contentsOf: url),
                      let dict = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any] else {
                    continue
                }

                let label = (dict["Label"] as? String) ?? url.deletingPathExtension().lastPathComponent
                let command = command(from: dict)

                let disabled = (dict["Disabled"] as? Bool) ?? false
                let runAtLoad = (dict["RunAtLoad"] as? Bool) ?? false
                let isLoaded = loadedLabels.contains(label)

                items.append(StartupItem(
                    id: url.path,
                    label: label,
                    program: command.display,
                    missingPath: command.files.first { !fm.fileExists(atPath: $0) },
                    plistPath: url.path,
                    scope: scope,
                    isEnabled: !disabled && (isLoaded || runAtLoad),
                    isLoaded: isLoaded,
                    canToggleWithoutSudo: canToggle
                ))
            }
        }

        return items.sorted {
            if $0.canToggleWithoutSudo != $1.canToggleWithoutSudo {
                return $0.canToggleWithoutSudo
            }
            return $0.label.localizedCaseInsensitiveCompare($1.label) == .orderedAscending
        }
    }

    private static let interpreters: Set<String> = [
        "sh", "bash", "zsh", "python", "python3", "ruby", "perl", "node", "osascript"
    ]

    /// What the item runs: a display string and the files that must exist.
    /// For an interpreter the script is shown too, otherwise you would only see “/bin/bash”.
    static func command(from plist: [String: Any]) -> (display: String, files: [String]) {
        let args = plist["ProgramArguments"] as? [String] ?? []
        guard let program = (plist["Program"] as? String) ?? args.first else {
            return (L("Команда не указана", "No command specified"), [])
        }

        var display = program
        var files = program.hasPrefix("/") ? [program] : []
        if interpreters.contains((program as NSString).lastPathComponent),
           args.count > 1, args[1].hasPrefix("/") {
            display += " \(args[1])"
            files.append(args[1])
        }
        return (display, files)
    }

    typealias Runner = @Sendable (String, [String]) async -> ShellOutput

    /// Changes the Disabled key and the launchd state; the .plist itself is not deleted.
    /// Succeeds only if launchd actually reached the requested state.
    static func setEnabled(
        _ enabled: Bool,
        for item: StartupItem,
        run: Runner = { await ShellRunner.run($0, args: $1) }
    ) async -> Result<Void, Error> {
        guard item.canToggleWithoutSudo else {
            return .failure(error(1, L("Системные агенты требуют прав администратора.", "System agents require administrator rights.")))
        }

        let domain = "gui/\(getuid())"
        let service = "\(domain)/\(item.label)"
        func setDisabledKey(_ disabled: Bool) async -> ShellOutput {
            await run("/usr/bin/plutil", ["-replace", "Disabled", "-bool", disabled ? "true" : "false", item.plistPath])
        }

        let plutil = await setDisabledKey(!enabled)
        if plutil.exitCode != 0 {
            return .failure(error(2, plutil.stderr.isEmpty ? L("Не удалось обновить plist", "Couldn’t update the plist") : plutil.stderr))
        }

        let toggle = await run("/bin/launchctl", [enabled ? "enable" : "disable", service])
        let change = await run("/bin/launchctl", enabled
            ? ["bootstrap", domain, item.plistPath]
            : ["bootout", domain, item.plistPath])
        // bootstrap and bootout complain if the service is already in that state, so check the actual result
        let isLoaded = await run("/bin/launchctl", ["print", service]).exitCode == 0

        guard toggle.exitCode == 0, isLoaded == enabled else {
            _ = await setDisabledKey(enabled)
            let reason = (toggle.exitCode != 0 ? toggle.stderr : change.stderr)
                .trimmingCharacters(in: .whitespacesAndNewlines)
            let action = enabled ? L("включить", "enable") : L("отключить", "disable")
            return .failure(error(3, L("Не удалось \(action) \(item.label)", "Couldn’t \(action) \(item.label)") + (reason.isEmpty ? "" : ": \(reason)")))
        }
        return .success(())
    }

    private static func error(_ code: Int, _ message: String) -> NSError {
        NSError(domain: "StartupManager", code: code, userInfo: [NSLocalizedDescriptionKey: message])
    }

    private static func fetchLoadedLabels() async -> Set<String> {
        let output = await ShellRunner.run("/bin/launchctl", args: ["list"])
        var labels: Set<String> = []
        for line in output.stdout.split(separator: "\n").dropFirst() {
            let cols = line.split(separator: "\t")
            if cols.count >= 3 {
                labels.insert(String(cols[2]))
            }
        }
        return labels
    }
}
