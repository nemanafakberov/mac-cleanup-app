import Foundation

enum OptimizerCategory: String, CaseIterable, Identifiable, Sendable {
    case all = "Все"
    case productivity = "Продуктивность"
    case performance = "Производительность"
    case privacy = "Конфиденциальность"
    case storage = "Хранилище"
    case appearance = "Внешний вид"

    var id: String { rawValue }
}

enum TweakValueType: Sendable {
    case bool(onValue: Bool) // значение ключа, когда твик включён; false — инвертированный ключ
    case string(on: String, off: String)
    case float(on: Double, off: Double)
    case int(on: Int, off: Int)
}

enum TweakRestartTarget: Sendable {
    case none
    case finder
    case dock
    case systemUIServer
}

struct SystemTweak: Identifiable, Sendable {
    let id: String
    let title: String
    let subtitle: String
    let category: OptimizerCategory
    let domain: String
    let key: String
    let valueType: TweakValueType
    let restart: TweakRestartTarget
    let isCaution: Bool

    init(
        id: String,
        title: String,
        subtitle: String,
        category: OptimizerCategory,
        domain: String,
        key: String,
        valueType: TweakValueType,
        restart: TweakRestartTarget = .none,
        isCaution: Bool = false
    ) {
        self.id = id
        self.title = title
        self.subtitle = subtitle
        self.category = category
        self.domain = domain
        self.key = key
        self.valueType = valueType
        self.restart = restart
        self.isCaution = isCaution
    }
}

struct SystemTweakState: Identifiable, Sendable {
    let tweak: SystemTweak
    var currentEnabled: Bool
    var desiredEnabled: Bool

    var id: String { tweak.id }
    var isPending: Bool { currentEnabled != desiredEnabled }
}

enum SystemOptimizer {
    static let catalog: [SystemTweak] = [
        // MARK: - Finder & Продуктивность
        SystemTweak(
            id: "finder_ext",
            title: L("Показывать все расширения файлов", "Show all file extensions"),
            subtitle: L("Например, .jpg и .png в именах", "Such as .jpg and .png in names"),
            category: .productivity,
            domain: "NSGlobalDomain",
            key: "AppleShowAllExtensions",
            valueType: .bool(onValue: true),
            restart: .finder
        ),
        SystemTweak(
            id: "finder_pathbar",
            title: L("Показывать строку пути в Finder", "Show the path bar in Finder"),
            subtitle: L("Цепочка папок внизу окна", "Folder chain at the bottom of the window"),
            category: .productivity,
            domain: "com.apple.finder",
            key: "ShowPathbar",
            valueType: .bool(onValue: true),
            restart: .finder
        ),
        SystemTweak(
            id: "finder_statusbar",
            title: L("Показывать строку состояния Finder", "Show the Finder status bar"),
            subtitle: L("Число объектов и свободное место", "Item count and free space"),
            category: .productivity,
            domain: "com.apple.finder",
            key: "ShowStatusBar",
            valueType: .bool(onValue: true),
            restart: .finder
        ),
        SystemTweak(
            id: "finder_hidden",
            title: L("Показывать скрытые файлы", "Show hidden files"),
            subtitle: L(".env, .git и другие файлы с точкой", ".env, .git and other dot files"),
            category: .productivity,
            domain: "com.apple.finder",
            key: "AppleShowAllFiles",
            valueType: .bool(onValue: true),
            restart: .finder
        ),
        SystemTweak(
            id: "finder_posix_title",
            title: L("Полный путь в заголовке окна Finder", "Full path in the Finder window title"),
            subtitle: L("POSIX-путь вместо имени папки", "POSIX path instead of the folder name"),
            category: .productivity,
            domain: "com.apple.finder",
            key: "_FXShowPosixPathInTitle",
            valueType: .bool(onValue: true),
            restart: .finder
        ),
        SystemTweak(
            id: "finder_folders_first",
            title: L("Сохранять папки сверху при сортировке", "Keep folders on top when sorting"),
            subtitle: L("При сортировке по имени", "When sorting by name"),
            category: .productivity,
            domain: "com.apple.finder",
            key: "_FXSortFoldersFirst",
            valueType: .bool(onValue: true),
            restart: .finder
        ),
        SystemTweak(
            id: "finder_search_current",
            title: L("Искать по умолчанию в текущей папке", "Search the current folder by default"),
            subtitle: L("Вместо поиска по всему Mac", "Instead of searching the whole Mac"),
            category: .productivity,
            domain: "com.apple.finder",
            key: "FXDefaultSearchScope",
            valueType: .string(on: "SCcf", off: "SCev"),
            restart: .finder
        ),
        SystemTweak(
            id: "finder_no_ext_warn",
            title: L("Пропускать предупреждение о смене расширения", "Skip the extension change warning"),
            subtitle: L("При переименовании файла", "When renaming a file"),
            category: .productivity,
            domain: "com.apple.finder",
            key: "FXEnableExtensionChangeWarning",
            valueType: .bool(onValue: false),
            restart: .finder
        ),
        SystemTweak(
            id: "finder_quit_menu",
            title: L("Показывать пункт меню «Завершить Finder»", "Show the “Quit Finder” menu item"),
            subtitle: L("Finder можно закрыть через ⌘Q", "Finder can be closed with ⌘Q"),
            category: .productivity,
            domain: "com.apple.finder",
            key: "QuitMenuItem",
            valueType: .bool(onValue: true),
            restart: .finder
        ),
        SystemTweak(
            id: "save_panel_expand",
            title: L("Расширять панели сохранения по умолчанию", "Expand save panels by default"),
            subtitle: L("Диалог сохранения сразу развёрнут", "The save dialog opens expanded"),
            category: .productivity,
            domain: "NSGlobalDomain",
            key: "NSNavPanelExpandedStateForSaveMode",
            valueType: .bool(onValue: true)
        ),
        SystemTweak(
            id: "print_panel_expand",
            title: L("Расширять панели печати по умолчанию", "Expand print panels by default"),
            subtitle: L("Диалог печати сразу развёрнут", "The print dialog opens expanded"),
            category: .productivity,
            domain: "NSGlobalDomain",
            key: "PMPrintingExpandedStateForPrint",
            valueType: .bool(onValue: true)
        ),
        SystemTweak(
            id: "save_local_default",
            title: L("Сохранять новые документы локально (не в iCloud)", "Save new documents locally (not to iCloud)"),
            subtitle: L("Диалог сохранения предлагает диск Mac", "The save dialog suggests the Mac’s disk"),
            category: .productivity,
            domain: "NSGlobalDomain",
            key: "NSDocumentSaveNewDocumentsToCloud",
            valueType: .bool(onValue: false)
        ),
        SystemTweak(
            id: "textedit_plain",
            title: L("Обычный текст по умолчанию в TextEdit", "Plain text by default in TextEdit"),
            subtitle: L("Новые документы без RTF", "New documents without RTF"),
            category: .productivity,
            domain: "com.apple.TextEdit",
            key: "RichText",
            valueType: .int(on: 0, off: 1)
        ),

        // MARK: - Хранилище
        SystemTweak(
            id: "dsstore_net",
            title: L("Не создавать .DS_Store на сетевых дисках", "Don’t create .DS_Store on network drives"),
            subtitle: L("В общих папках не появляются служебные файлы", "No service files appear in shared folders"),
            category: .storage,
            domain: "com.apple.desktopservices",
            key: "DSDontWriteNetworkStores",
            valueType: .bool(onValue: true),
            restart: .finder
        ),
        SystemTweak(
            id: "dsstore_usb",
            title: L("Не создавать .DS_Store на USB-дисках", "Don’t create .DS_Store on USB drives"),
            subtitle: L("На флешках не появляются служебные файлы", "No service files appear on flash drives"),
            category: .storage,
            domain: "com.apple.desktopservices",
            key: "DSDontWriteUSBStores",
            valueType: .bool(onValue: true),
            restart: .finder
        ),
        SystemTweak(
            id: "trash_auto_30d",
            title: L("Автоматически очищать Корзину через 30 дней", "Empty the Trash automatically after 30 days"),
            subtitle: L("Старые файлы удаляются без подтверждения", "Old files are deleted without confirmation"),
            category: .storage,
            domain: "com.apple.finder",
            key: "FXRemoveOldTrashItems",
            valueType: .bool(onValue: true),
            restart: .finder,
            isCaution: true
        ),
        SystemTweak(
            id: "timemachine_no_prompt",
            title: L("Скрыть предложения о новом диске Time Machine", "Hide Time Machine new disk prompts"),
            subtitle: L("При подключении нового диска", "When a new disk is connected"),
            category: .storage,
            domain: "com.apple.TimeMachine",
            key: "DoNotOfferNewDisksForBackup",
            valueType: .bool(onValue: true)
        ),

        // MARK: - Производительность и Dock
        SystemTweak(
            id: "finder_no_anim",
            title: L("Уменьшить анимации Finder", "Reduce Finder animations"),
            subtitle: L("Окна открываются без анимации", "Windows open without animation"),
            category: .performance,
            domain: "com.apple.finder",
            key: "DisableAllAnimations",
            valueType: .bool(onValue: true),
            restart: .finder
        ),
        SystemTweak(
            id: "dock_no_delay",
            title: L("Убрать задержку появления Dock", "Remove the Dock appearance delay"),
            subtitle: L("Скрытый Dock появляется сразу", "The hidden Dock appears instantly"),
            category: .performance,
            domain: "com.apple.dock",
            key: "autohide-delay",
            valueType: .float(on: 0.0, off: 0.5),
            restart: .dock
        ),
        SystemTweak(
            id: "dock_fast_hide",
            title: L("Ускорить анимацию автоскрытия Dock", "Speed up the Dock auto-hide animation"),
            subtitle: L("0,15 с вместо 0,5 с", "0.15 s instead of 0.5 s"),
            category: .performance,
            domain: "com.apple.dock",
            key: "autohide-time-modifier",
            valueType: .float(on: 0.15, off: 0.5),
            restart: .dock
        ),
        SystemTweak(
            id: "dock_scale_effect",
            title: L("Эффект масштабирования вместо «Джина»", "Scale effect instead of Genie"),
            subtitle: L("Анимация сворачивания окон", "Window minimize animation"),
            category: .performance,
            domain: "com.apple.dock",
            key: "mineffect",
            valueType: .string(on: "scale", off: "genie"),
            restart: .dock
        ),
        SystemTweak(
            id: "dock_no_bounce",
            title: L("Отключить анимацию запуска в Dock", "Turn off the Dock launch animation"),
            subtitle: L("Значки не подпрыгивают", "Icons don’t bounce"),
            category: .performance,
            domain: "com.apple.dock",
            key: "launchanim",
            valueType: .bool(onValue: false),
            restart: .dock
        ),
        SystemTweak(
            id: "window_fast_resize",
            title: L("Ускорить анимацию диалоговых окон", "Speed up dialog animations"),
            subtitle: L("Листы и диалоги появляются быстрее", "Sheets and dialogs appear faster"),
            category: .performance,
            domain: "NSGlobalDomain",
            key: "NSWindowResizeTime",
            valueType: .float(on: 0.05, off: 0.2)
        ),
        SystemTweak(
            id: "key_repeat_fast",
            title: L("Повторять символы при удержании клавиши", "Repeat characters when a key is held"),
            subtitle: L("Вместо меню с диакритикой", "Instead of the accent menu"),
            category: .performance,
            domain: "NSGlobalDomain",
            key: "ApplePressAndHoldEnabled",
            valueType: .bool(onValue: false)
        ),

        // MARK: - Внешний вид
        SystemTweak(
            id: "dock_autohide",
            title: L("Автоматически скрывать Dock", "Hide the Dock automatically"),
            subtitle: L("Dock появляется при наведении", "The Dock appears on hover"),
            category: .appearance,
            domain: "com.apple.dock",
            key: "autohide",
            valueType: .bool(onValue: true),
            restart: .dock
        ),
        SystemTweak(
            id: "dock_hide_recents",
            title: L("Скрыть недавние приложения в Dock", "Hide recent apps in the Dock"),
            subtitle: L("Раздел справа в Dock", "The section on the right side of the Dock"),
            category: .appearance,
            domain: "com.apple.dock",
            key: "show-recents",
            valueType: .bool(onValue: false),
            restart: .dock
        ),
        SystemTweak(
            id: "dock_dim_hidden",
            title: L("Затемнять значки скрытых приложений", "Dim icons of hidden apps"),
            subtitle: L("Для скрытых через ⌘H", "For apps hidden with ⌘H"),
            category: .appearance,
            domain: "com.apple.dock",
            key: "showhidden",
            valueType: .bool(onValue: true),
            restart: .dock
        ),
        SystemTweak(
            id: "dock_min_into_icon",
            title: L("Сворачивать окна в иконку приложения", "Minimize windows into the app icon"),
            subtitle: L("Без отдельных миниатюр", "No separate thumbnails"),
            category: .appearance,
            domain: "com.apple.dock",
            key: "minimize-to-application",
            valueType: .bool(onValue: true),
            restart: .dock
        ),
        SystemTweak(
            id: "spaces_keep_order",
            title: L("Сохранять порядок рабочих столов (Spaces)", "Keep the order of Spaces"),
            subtitle: L("Не переставлять по последнему использованию", "Don’t rearrange by most recent use"),
            category: .appearance,
            domain: "com.apple.dock",
            key: "mru-spaces",
            valueType: .bool(onValue: false),
            restart: .dock
        ),
        SystemTweak(
            id: "screenshot_no_shadow",
            title: L("Убрать тени у скриншотов окон", "Remove shadows from window screenshots"),
            subtitle: L("Снимок без полей вокруг окна", "A shot without margins around the window"),
            category: .appearance,
            domain: "com.apple.screencapture",
            key: "disable-shadow",
            valueType: .bool(onValue: true),
            restart: .systemUIServer
        ),
        SystemTweak(
            id: "screenshot_no_thumb",
            title: L("Отключить всплывающую миниатюру скриншота", "Turn off the floating screenshot thumbnail"),
            subtitle: L("Скриншот сохраняется сразу", "The screenshot is saved immediately"),
            category: .appearance,
            domain: "com.apple.screencapture",
            key: "show-thumbnail",
            valueType: .bool(onValue: false),
            restart: .systemUIServer
        ),

        // MARK: - Конфиденциальность и ввод
        SystemTweak(
            id: "apple_no_ads",
            title: L("Отключить персонализированную рекламу Apple", "Turn off Apple personalized ads"),
            subtitle: L("В App Store и других приложениях Apple", "In the App Store and other Apple apps"),
            category: .privacy,
            domain: "com.apple.AdLib",
            key: "allowApplePersonalizedAdvertising",
            valueType: .bool(onValue: false)
        ),
        SystemTweak(
            id: "safari_full_url",
            title: L("Показывать полные адреса сайтов в Safari", "Show full website addresses in Safari"),
            subtitle: L("Вместо одного домена", "Instead of just the domain"),
            category: .privacy,
            domain: "com.apple.Safari",
            key: "ShowFullURLInSmartSearchField",
            valueType: .bool(onValue: true)
        ),
        SystemTweak(
            id: "safari_no_auto_open",
            title: L("Не открывать загрузки Safari автоматически", "Don’t open Safari downloads automatically"),
            subtitle: L("Архивы и образы не распаковываются сами", "Archives and disk images don’t unpack themselves"),
            category: .privacy,
            domain: "com.apple.Safari",
            key: "AutoOpenSafeDownloads",
            valueType: .bool(onValue: false)
        ),
        SystemTweak(
            id: "no_autocorrect",
            title: L("Отключить автокоррекцию текста", "Turn off autocorrect"),
            subtitle: L("Слова не исправляются при наборе", "Words aren’t changed as you type"),
            category: .privacy,
            domain: "NSGlobalDomain",
            key: "NSAutomaticSpellingCorrectionEnabled",
            valueType: .bool(onValue: false)
        ),
        SystemTweak(
            id: "no_smart_quotes",
            title: L("Отключить умные кавычки и тире", "Turn off smart quotes and dashes"),
            subtitle: L("Кавычки остаются прямыми", "Quotes stay straight"),
            category: .privacy,
            domain: "NSGlobalDomain",
            key: "NSAutomaticQuoteSubstitutionEnabled",
            valueType: .bool(onValue: false)
        )
    ]

    static func loadAllStates() async -> [SystemTweakState] {
        var states: [SystemTweakState] = []
        for tweak in catalog {
            let enabled = await readCurrentState(for: tweak)
            states.append(SystemTweakState(tweak: tweak, currentEnabled: enabled, desiredEnabled: enabled))
        }
        return states
    }

    private static func readCurrentState(for tweak: SystemTweak) async -> Bool {
        let out = await ShellRunner.run("/usr/bin/defaults", args: ["read", tweak.domain, tweak.key], timeoutSeconds: 4)
        let raw = out.stdout.trimmingCharacters(in: .whitespacesAndNewlines)
        let missing = out.exitCode != 0 || raw.isEmpty

        switch tweak.valueType {
        case .bool(let onValue):
            if missing { return false }
            let boolVal = (raw == "1" || raw.lowercased() == "true" || raw.lowercased() == "yes")
            return boolVal == onValue
        case .string(let on, _):
            return !missing && raw == on
        case .float(let on, _):
            guard !missing, let val = Double(raw) else { return false }
            return abs(val - on) < 0.05
        case .int(let on, _):
            guard !missing, let val = Int(raw) else { return false }
            return val == on
        }
    }

    static func apply(changes: [SystemTweakState]) async -> Result<Int, Error> {
        await Task.detached(priority: .userInitiated) {
            var applied = 0
            var restartTargets: Set<TweakRestartTarget> = []
            var lastError: String?

            for item in changes where item.isPending {
                let t = item.tweak
                let enable = item.desiredEnabled
                let args: [String]

                switch t.valueType {
                case .bool(let onValue):
                    let actual = enable ? onValue : !onValue
                    args = ["write", t.domain, t.key, "-bool", actual ? "true" : "false"]
                case .string(let on, let off):
                    args = ["write", t.domain, t.key, "-string", enable ? on : off]
                case .float(let on, let off):
                    args = ["write", t.domain, t.key, "-float", String(enable ? on : off)]
                case .int(let on, let off):
                    args = ["write", t.domain, t.key, "-int", String(enable ? on : off)]
                }

                let res = await ShellRunner.run("/usr/bin/defaults", args: args, timeoutSeconds: 5)
                if res.exitCode == 0 {
                    applied += 1
                    if t.restart != .none {
                        restartTargets.insert(t.restart)
                    }
                } else {
                    lastError = res.stderr.trimmingCharacters(in: .whitespacesAndNewlines)
                }
            }

            if restartTargets.contains(.finder) {
                _ = await ShellRunner.run("/usr/bin/killall", args: ["Finder"], timeoutSeconds: 5)
            }
            if restartTargets.contains(.dock) {
                _ = await ShellRunner.run("/usr/bin/killall", args: ["Dock"], timeoutSeconds: 5)
            }
            if restartTargets.contains(.systemUIServer) {
                _ = await ShellRunner.run("/usr/bin/killall", args: ["SystemUIServer"], timeoutSeconds: 5)
            }

            if applied == 0, let err = lastError {
                return .failure(NSError(domain: "SystemOptimizer", code: 1, userInfo: [NSLocalizedDescriptionKey: err]))
            }
            return .success(applied)
        }.value
    }
}
