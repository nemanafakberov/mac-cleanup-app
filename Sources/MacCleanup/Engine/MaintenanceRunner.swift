import Foundation

enum MaintenanceCategory: String, CaseIterable, Identifiable, Sendable {
    case all = "Все"
    case interface = "Поиск и интерфейс"
    case repair = "Ремонт системы"
    case network = "Сеть"

    var id: String { rawValue }
}

struct MaintenanceTask: Identifiable, Sendable {
    let id: String
    let title: String
    let subtitle: String
    let icon: String
    let category: MaintenanceCategory
    let executable: String
    let arguments: [String]
}

enum MaintenanceRunner {
    static let tasks: [MaintenanceTask] = [
        MaintenanceTask(
            id: "launch_services",
            title: L("Исправить «Открыть с помощью» и связи файлов", "Fix “Open With” and file associations"),
            subtitle: L("Убирает дубли и устаревшие записи в этом меню.", "Removes duplicate and stale entries from that menu."),
            icon: "arrow.triangle.2.circlepath",
            category: .interface,
            executable: "/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister",
            arguments: ["-kill", "-r", "-domain", "local", "-domain", "system", "-domain", "user"]
        ),
        MaintenanceTask(
            id: "quicklook",
            title: L("Обновить предпросмотр Quick Look", "Refresh Quick Look previews"),
            subtitle: L("Если по пробелу показывается пустое или старое содержимое.", "If pressing Space shows empty or outdated content."),
            icon: "eye.trianglebadge.exclamationmark",
            category: .interface,
            executable: "/usr/bin/qlmanage",
            arguments: ["-r", "cache"]
        ),
        MaintenanceTask(
            id: "icon_cache",
            title: L("Восстановить кэш значков Finder", "Rebuild the Finder icon cache"),
            subtitle: L("Если вместо значков пустые квадраты.", "If you see blank squares instead of icons."),
            icon: "app.badge.checkmark",
            category: .interface,
            executable: "/usr/bin/killall",
            arguments: ["iconservicesagent"]
        ),
        MaintenanceTask(
            id: "restart_finder",
            title: L("Перезапустить Finder", "Restart Finder"),
            subtitle: L("Если окна не отвечают или не обновляется рабочий стол.", "If windows stop responding or the desktop doesn’t update."),
            icon: "macwindow",
            category: .interface,
            executable: "/usr/bin/killall",
            arguments: ["Finder"]
        ),
        MaintenanceTask(
            id: "restart_dock",
            title: L("Перезапустить Dock и Launchpad", "Restart Dock and Launchpad"),
            subtitle: L("Если зависли Dock или Mission Control.", "If the Dock or Mission Control is frozen."),
            icon: "dock.rectangle",
            category: .interface,
            executable: "/usr/bin/killall",
            arguments: ["Dock"]
        ),
        MaintenanceTask(
            id: "verify_volume",
            title: L("Проверить файловую систему стартового диска", "Verify the startup disk file system"),
            subtitle: L("diskutil verifyVolume /. Файлы не изменяются.", "diskutil verifyVolume /. No files are changed."),
            icon: "externaldrive.badge.checkmark",
            category: .repair,
            executable: "/usr/sbin/diskutil",
            arguments: ["verifyVolume", "/"]
        ),
        MaintenanceTask(
            id: "cfprefsd",
            title: L("Обновить кэш системных настроек (cfprefsd)", "Refresh the preferences cache (cfprefsd)"),
            subtitle: L("Если приложения не сохраняют настройки.", "If apps don’t save their settings."),
            icon: "gearshape.arrow.triangle.2.circlepath",
            category: .repair,
            executable: "/usr/bin/killall",
            arguments: ["cfprefsd"]
        ),
        MaintenanceTask(
            id: "dns_user",
            title: L("Обновить кэш DNS", "Flush the DNS cache"),
            subtitle: L("Если сайт переехал, а открывается по старому адресу.", "If a site has moved but still opens at the old address."),
            icon: "network",
            category: .network,
            executable: "/usr/bin/dscacheutil",
            arguments: ["-flushcache"]
        )
    ]

    static func run(_ task: MaintenanceTask) async -> Result<String, Error> {
        let out = await ShellRunner.run(task.executable, args: task.arguments, timeoutSeconds: 60)
        if out.exitCode == 0 {
            return .success(L("Готово: \(task.title)", "Done: \(task.title)"))
        }
        let err = out.stderr.trimmingCharacters(in: .whitespacesAndNewlines)
        return .failure(NSError(domain: "MaintenanceRunner", code: Int(out.exitCode), userInfo: [
            NSLocalizedDescriptionKey: err.isEmpty ? L("Код выхода \(out.exitCode)", "Exit code \(out.exitCode)") : err
        ]))
    }
}
