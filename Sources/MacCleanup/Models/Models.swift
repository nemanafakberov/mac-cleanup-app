import AppKit
import Foundation
import SwiftUI

// MARK: - Navigation

enum SidebarGroup: String, CaseIterable, Identifiable {
    case overview = ""
    case storage = "Хранилище"
    case security = "Безопасность"
    case system = "Система"
    case ai = "ИИ"

    var id: String { rawValue }
}

enum SidebarSection: String, CaseIterable, Identifiable, Hashable {
    case smartScan = "Обзор"
    case cleanup = "Очистка"
    case largeFiles = "Крупные файлы"
    case duplicates = "Дубликаты"
    case spaceMap = "Карта диска"
    case leftovers = "Остатки программ"
    case privacy = "Конфиденциальность"
    case security = "Защита macOS"
    case applications = "Удаление приложений"
    case startup = "Автозагрузка"
    case optimizer = "Оптимизация системы"
    case maintenance = "Техобслуживание"
    case keyboardCleaning = "Чистка клавиатуры"
    case updates = "Обновления"
    case aiAssistant = "ИИ-ассистент"
    case settings = "Настройки"

    var id: String { rawValue }

    var group: SidebarGroup {
        switch self {
        case .smartScan: return .overview
        case .cleanup, .largeFiles, .duplicates, .spaceMap: return .storage
        case .leftovers, .privacy, .security: return .security
        case .applications, .startup, .optimizer, .maintenance, .keyboardCleaning, .updates: return .system
        case .aiAssistant, .settings: return .ai
        }
    }

    var isShownInSidebarList: Bool {
        self != .settings
    }

    var icon: String {
        switch self {
        case .smartScan: return "house"
        case .cleanup: return "paintbrush"
        case .leftovers: return "puzzlepiece.extension"
        case .privacy: return "hand.raised"
        case .spaceMap: return "chart.pie"
        case .applications: return "shippingbox"
        case .largeFiles: return "doc.badge.clock"
        case .duplicates: return "doc.on.doc"
        case .startup: return "power"
        case .security: return "checkmark.shield"
        case .optimizer: return "slider.horizontal.3"
        case .maintenance: return "wrench.and.screwdriver"
        case .keyboardCleaning: return "keyboard"
        case .updates: return "arrow.triangle.2.circlepath.circle"
        case .aiAssistant: return "bubble.left"
        case .settings: return "gearshape"
        }
    }

    var subtitle: String {
        switch self {
        case .smartScan: return L("Состояние Mac, диск, история", "Mac status, disk, history")
        case .cleanup: return L("Кэши, логи, старые загрузки", "Caches, logs, old downloads")
        case .leftovers: return L("Файлы удалённых приложений", "Files of removed apps")
        case .privacy: return L("История браузеров и терминала, буфер обмена", "Browser and terminal history, clipboard")
        case .spaceMap: return L("Что занимает место", "What takes up space")
        case .applications: return L("Удаление приложений вместе с данными", "Remove apps together with their data")
        case .largeFiles: return L("Большие и давно не открытые файлы", "Big and long unopened files")
        case .duplicates: return L("Одинаковые файлы", "Identical files")
        case .startup: return L("Что запускается при входе", "What runs at login")
        case .security: return L("SIP, Gatekeeper, FileVault, расширения Chrome", "SIP, Gatekeeper, FileVault, Chrome extensions")
        case .optimizer: return L("Настройки Finder, Dock и ввода", "Finder, Dock and input settings")
        case .maintenance: return L("Сброс кэшей и перезапуск служб", "Reset caches and restart services")
        case .keyboardCleaning: return L("Блокирует ввод, пока вы протираете клавиши", "Blocks input while you wipe the keys")
        case .updates: return "macOS, Homebrew, Java"
        case .aiAssistant: return L("Разбор диска через Claude, Codex или Gemini", "Disk analysis with Claude, Codex or Gemini")
        case .settings: return L("Тема, пороги, ИИ, доступ к диску", "Theme, language, thresholds, AI, disk access")
        }
    }
}

// MARK: - Deletion & Risk Policies

enum DeletionPolicy: String, Codable, Sendable {
    case trash = "В Корзину"
    case permanent = "Навсегда"

    var color: Color { .secondary }
}

enum RiskLevel: String, Codable, Sendable {
    case safe = "Безопасно"
    case review = "Проверить"
    case keep = "Оставить"

    var color: Color {
        switch self {
        case .safe: return AppTheme.green
        case .review: return AppTheme.amber
        case .keep: return .secondary
        }
    }
}

// MARK: - Cleanup Models

struct CleanupEntry: Identifiable, Hashable, Sendable {
    let id: UUID
    let name: String
    let path: String
    let size: Int64
    var isSelected: Bool

    init(id: UUID = UUID(), name: String, path: String, size: Int64, isSelected: Bool = true) {
        self.id = id
        self.name = name
        self.path = path
        self.size = size
        self.isSelected = isSelected
    }
}

struct CleanupCategory: Identifiable, Hashable, Sendable {
    let id: String
    let title: String
    let subtitle: String
    let icon: String
    let risk: RiskLevel
    let policy: DeletionPolicy
    var entries: [CleanupEntry]

    var totalSize: Int64 {
        entries.reduce(0) { $0 + $1.size }
    }

    var selectedSize: Int64 {
        entries.filter(\.isSelected).reduce(0) { $0 + $1.size }
    }

    var selectedCount: Int {
        entries.filter(\.isSelected).count
    }
}

// MARK: - Leftovers Models

struct LeftoverItem: Identifiable, Hashable, Sendable {
    let id: UUID
    let appName: String
    let path: String
    let locationKind: String
    let size: Int64
    var isSelected: Bool

    init(id: UUID = UUID(), appName: String, path: String, locationKind: String, size: Int64, isSelected: Bool = false) {
        self.id = id
        self.appName = appName
        self.path = path
        self.locationKind = locationKind
        self.size = size
        self.isSelected = isSelected
    }
}

// MARK: - Space Map Models

struct DiskNode: Identifiable, Hashable, Sendable {
    let id: String
    let name: String
    let path: String
    let size: Int64
    let isDirectory: Bool
    let isLikelyCache: Bool
    let isAccessDenied: Bool
    var children: [DiskNode]

    init(name: String, path: String, size: Int64, isDirectory: Bool, isLikelyCache: Bool = false, isAccessDenied: Bool = false, children: [DiskNode] = []) {
        self.id = path
        self.name = name
        self.path = path
        self.size = size
        self.isDirectory = isDirectory
        self.isLikelyCache = isLikelyCache
        self.isAccessDenied = isAccessDenied
        self.children = children
    }
}

enum OtherUsageAction: Sendable {
    case trashSpotlightIndex, brewCleanup, deleteSimulatorRuntimes, openXcode
}

struct OtherUsageItem: Identifiable, Sendable {
    var id: String { path }
    let title: String
    let hint: String
    let path: String
    let size: Int64
    let isAccessDenied: Bool
    var action: OtherUsageAction?
}

// MARK: - Applications Models

enum AppArchitecture: String, Sendable {
    case appleSilicon = "Apple Silicon"
    case universal = "Universal"
    case intelOnly = "Только Intel (Rosetta)"
    case unknown = "Неизвестно"

}

struct RelatedAppFile: Identifiable, Hashable, Sendable {
    let id: UUID
    let path: String
    let kind: String
    let size: Int64
    let isRegenerable: Bool
    var isSelected: Bool
    /// false: the app's checkbox doesn't select this folder, only its own does.
    let selectsWithApp: Bool
    let isAccessDenied: Bool

    init(id: UUID = UUID(), path: String, kind: String, size: Int64, isRegenerable: Bool = false, isSelected: Bool = true, selectsWithApp: Bool = true, isAccessDenied: Bool = false) {
        self.id = id
        self.path = path
        self.kind = kind
        self.size = size
        self.isRegenerable = isRegenerable
        self.isSelected = isSelected
        self.selectsWithApp = selectsWithApp
        self.isAccessDenied = isAccessDenied
    }
}

struct InstalledApp: Identifiable, Hashable, Sendable {
    let id: String
    let name: String
    let bundleID: String?
    let version: String?
    let path: String
    let size: Int64
    let architecture: AppArchitecture
    var isRunning: Bool
    let requiresAdmin: Bool
    var isAppSelected: Bool
    var relatedFiles: [RelatedAppFile]

    /// Excluding the .app itself.
    var relatedDataSize: Int64 {
        relatedFiles.reduce(0) { $0 + $1.size }
    }

    var hasDeniedData: Bool {
        relatedFiles.contains(where: \.isAccessDenied)
    }

    /// The app's checkbox. Clearing it clears all selections.
    mutating func setSelectedWithData(_ selected: Bool) {
        isAppSelected = selected
        for i in relatedFiles.indices where !selected || relatedFiles[i].selectsWithApp {
            relatedFiles[i].isSelected = selected
        }
    }

    var selectedRemovalSize: Int64 {
        (isAppSelected ? size : 0) + relatedFiles.filter(\.isSelected).reduce(0) { $0 + $1.size }
    }
}

// MARK: - Large Files Models

enum LargeFileKind: String, CaseIterable, Sendable {
    case all = "Все"
    case video = "Видео"
    case archive = "Архивы и образы"
    case developer = "Разработка"
    case other = "Прочее"
}

struct LargeFileItem: Identifiable, Hashable, Sendable {
    let id: UUID
    let name: String
    let path: String
    let size: Int64
    let lastOpenedDate: Date?
    let modifiedDate: Date?
    let kind: LargeFileKind
    var isSelected: Bool

    init(id: UUID = UUID(), name: String, path: String, size: Int64, lastOpenedDate: Date?, modifiedDate: Date?, kind: LargeFileKind, isSelected: Bool = false) {
        self.id = id
        self.name = name
        self.path = path
        self.size = size
        self.lastOpenedDate = lastOpenedDate
        self.modifiedDate = modifiedDate
        self.kind = kind
        self.isSelected = isSelected
    }
}

// MARK: - Duplicates Models

struct DuplicateFile: Identifiable, Hashable, Sendable {
    let id: UUID
    let name: String
    let path: String
    let modifiedDate: Date
    var isOriginal: Bool
    var isSelectedForTrash: Bool

    init(id: UUID = UUID(), name: String, path: String, modifiedDate: Date, isOriginal: Bool, isSelectedForTrash: Bool) {
        self.id = id
        self.name = name
        self.path = path
        self.modifiedDate = modifiedDate
        self.isOriginal = isOriginal
        self.isSelectedForTrash = isSelectedForTrash
    }
}

struct DuplicateGroup: Identifiable, Hashable, Sendable {
    let id: String
    let fileSize: Int64
    var files: [DuplicateFile]

    var reclaimableSize: Int64 {
        let selected = files.filter(\.isSelectedForTrash).count
        return Int64(selected) * fileSize
    }

    /// Selected copies, but only if at least one unselected copy stays on disk.
    var pathsSafeToTrash: [String] {
        let keepsOne = files.contains { !$0.isSelectedForTrash && FileManager.default.fileExists(atPath: $0.path) }
        return keepsOne ? files.filter(\.isSelectedForTrash).map(\.path) : []
    }
}

// MARK: - Startup Items Models

enum StartupScope: String, Sendable {
    case userAgent = "Пользовательский агент"
    case globalAgent = "Системный агент"
    case globalDaemon = "Системный демон"
}

struct StartupItem: Identifiable, Hashable, Sendable {
    let id: String
    let label: String
    let program: String
    /// A file that isn't on disk: such an item won't launch anything
    let missingPath: String?
    let plistPath: String
    let scope: StartupScope
    var isEnabled: Bool
    let isLoaded: Bool
    let canToggleWithoutSudo: Bool
}

// MARK: - Security Models

enum SecurityStatus: String, Sendable {
    case ok = "Включено"
    case warning = "Внимание"
    case critical = "Отключено"
    case info = "Инфо"

    var color: Color {
        switch self {
        case .ok: return AppTheme.green
        case .warning: return AppTheme.amber
        case .critical: return AppTheme.red
        case .info: return .secondary
        }
    }

    var icon: String {
        switch self {
        case .ok: return "checkmark.shield.fill"
        case .warning: return "exclamationmark.shield.fill"
        case .critical: return "xmark.shield.fill"
        case .info: return "info.circle.fill"
        }
    }
}

struct SecurityCheckItem: Identifiable, Hashable, Sendable {
    let id: String
    let title: String
    let status: SecurityStatus
    let detail: String
    let recommendation: String?
}

// MARK: - AI Assistant Models

enum AIProviderCLI: String, CaseIterable, Identifiable, Codable, Sendable {
    case claude = "Claude Code"
    case codex = "OpenAI Codex"
    case gemini = "Gemini CLI"

    var id: String { rawValue }

    var binaryName: String {
        switch self {
        case .claude: return "claude"
        case .codex: return "codex"
        case .gemini: return "gemini"
        }
    }
}

struct AIVerdictItem: Identifiable, Hashable, Codable, Sendable {
    let id: UUID
    let title: String
    let path: String
    let sizeBytes: Int64
    let verdict: String // "safe", "review", "keep"
    let reason: String
    var isHandled: Bool
    var canTrash = true

    init(id: UUID = UUID(), title: String, path: String, sizeBytes: Int64, verdict: String, reason: String, isHandled: Bool = false) {
        self.id = id
        self.title = title
        self.path = path
        self.sizeBytes = sizeBytes
        self.verdict = verdict
        self.reason = reason
        self.isHandled = isHandled
    }

    var riskLevel: RiskLevel {
        switch verdict.lowercased() {
        case "safe": return .safe
        case "review": return .review
        default: return .keep
        }
    }
}

// MARK: - Disk Info

struct DiskUsageInfo: Sendable {
    let totalBytes: Int64
    let freeBytes: Int64
    let usedBytes: Int64

    var usedFraction: Double {
        guard totalBytes > 0 else { return 0 }
        return Double(usedBytes) / Double(totalBytes)
    }

    static func current() -> DiskUsageInfo {
        let url = URL(fileURLWithPath: "/")
        let values = try? url.resourceValues(forKeys: [
            .volumeTotalCapacityKey,
            .volumeAvailableCapacityForImportantUsageKey,
            .volumeAvailableCapacityKey
        ])
        let total = Int64(values?.volumeTotalCapacity ?? 0)
        let free = values?.volumeAvailableCapacityForImportantUsage ?? Int64(values?.volumeAvailableCapacity ?? 0)
        let used = max(0, total - free)
        return DiskUsageInfo(totalBytes: total, freeBytes: free, usedBytes: used)
    }
}

// MARK: - Formatting Helpers

enum ByteFormatter {
    static func string(_ bytes: Int64) -> String {
        let formatter = ByteCountFormatter()
        formatter.countStyle = .file
        formatter.allowedUnits = [.useBytes, .useKB, .useMB, .useGB, .useTB]
        return formatter.string(fromByteCount: bytes)
    }
}

// MARK: - Localization

/// Language choice in settings. “System” means Russian if it is first in the macOS language list, otherwise English.
enum AppLanguage: String, CaseIterable, Identifiable {
    case system, ru, en

    static let key = "appLanguage"

    var id: String { rawValue }

    static var selected: AppLanguage {
        AppLanguage(rawValue: UserDefaults.standard.string(forKey: key) ?? "") ?? .system
    }

    /// The language of this launch. A change in settings takes effect after a restart.
    static let isEnglish = resolveIsEnglish(selected, preferred: Locale.preferredLanguages)

    static func resolveIsEnglish(_ choice: AppLanguage, preferred: [String]) -> Bool {
        switch choice {
        case .ru: return false
        case .en: return true
        case .system: return !(preferred.first?.hasPrefix("ru") ?? false)
        }
    }

    /// macOS languages, ignoring the choice made inside the app
    static var systemLanguages: [String] {
        UserDefaults.standard.persistentDomain(forName: UserDefaults.globalDomain)?["AppleLanguages"] as? [String]
            ?? Locale.preferredLanguages
    }

    @MainActor
    static func restartApp() {
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.createsNewApplicationInstance = true
        NSWorkspace.shared.openApplication(at: Bundle.main.bundleURL, configuration: configuration) { _, error in
            guard error == nil else { return }
            DispatchQueue.main.async { NSApp.terminate(nil) }
        }
    }

    /// AppleLanguages also translates what macOS draws itself: menus, dates, size units.
    static func select(_ choice: AppLanguage) {
        let defaults = UserDefaults.standard
        defaults.set(choice.rawValue, forKey: key)
        if choice == .system {
            defaults.removeObject(forKey: "AppleLanguages")
        } else {
            defaults.set([choice.rawValue], forKey: "AppleLanguages")
        }
    }
}

func L(_ ru: @autoclosure () -> String, _ en: @autoclosure () -> String) -> String {
    AppLanguage.isEnglish ? en() : ru()
}

/// Raw enum values stay in Russian: they are already stored in history and snapshots on disk.
enum EnumTitles {
    static func title(_ raw: String) -> String {
        AppLanguage.isEnglish ? english[raw] ?? raw : raw
    }

    static let english: [String: String] = [
        "Автозагрузка": "Startup Items",
        "Активность в браузерах": "Browser activity",
        "Активность системы": "System activity",
        "Архивы и образы": "Archives and images",
        "Безопасно": "Safe",
        "Безопасность": "Security",
        "В Корзину": "To Trash",
        "Видео": "Video",
        "Включено": "On",
        "Внешний вид": "Appearance",
        "Внимание": "Warning",
        "Все": "All",
        "Выросло": "Grew",
        "Диск": "Disk",
        "Дубликаты": "Duplicates",
        "Запущены": "Running",
        "Защита macOS": "macOS Protection",
        "ИИ": "AI",
        "ИИ-ассистент": "AI Assistant",
        "Инфо": "Info",
        "Карта диска": "Disk Map",
        "Конфиденциальность": "Privacy",
        "Крупные файлы": "Large Files",
        "Навсегда": "Permanent",
        "Настройки": "Settings",
        "Не запущены": "Not running",
        "Неизвестно": "Unknown",
        "Новое": "New",
        "Обзор": "Overview",
        "Обновления": "Updates",
        "Оптимизация системы": "System Tweaks",
        "Оставить": "Keep",
        "Остатки программ": "App Leftovers",
        "Отключено": "Off",
        "Очистка": "Cleanup",
        "Память": "Memory",
        "Питание": "Power",
        "Поиск и интерфейс": "Search and interface",
        "Пользовательский агент": "User agent",
        "Проверить": "Review",
        "Продуктивность": "Productivity",
        "Производительность": "Performance",
        "Прочее": "Other",
        "Разработка": "Development",
        "Ремонт системы": "System repair",
        "Сеть": "Network",
        "Система": "System",
        "Системный агент": "System agent",
        "Системный демон": "System daemon",
        "Техобслуживание": "Maintenance",
        "Только Intel (Rosetta)": "Intel only (Rosetta)",
        "Только Intel": "Intel only",
        "Удаление приложений": "Uninstaller",
        "Удалено": "Removed",
        "Уменьшилось": "Shrank",
        "Хранилище": "Storage",
        "Чистка клавиатуры": "Keyboard Cleaning",
    ]
}

extension RawRepresentable where RawValue == String {
    var title: String { EnumTitles.title(rawValue) }
}
