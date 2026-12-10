import AppKit
import ApplicationServices
import Carbon.HIToolbox
import Observation

/// Системная часть блокировки. Отдельный протокол нужен, чтобы тесты не трогали настоящую клавиатуру.
@MainActor
protocol KeyboardBlocking: AnyObject {
    var isTrusted: Bool { get }
    /// Другое приложение включило защищённый ввод: нажатия идут мимо перехвата.
    var isSecureInputActive: Bool { get }
    /// Показывает системный запрос «Универсального доступа».
    func requestAccess()
    /// Блокирует клавиатуру (а с `blockPointer` и трекпад с мышью) не дольше `duration` секунд.
    /// `onExitKeys` — зажаты или отпущены обе клавиши ⌘. `onInterrupted` — macOS сама отключила перехват.
    func start(
        duration: TimeInterval,
        blockPointer: Bool,
        onExitKeys: @escaping @MainActor (Bool) -> Void,
        onInterrupted: @escaping @MainActor () -> Void
    ) -> Bool
    func stop()
}

/// Перехват событий ввода. Нажатия не сохраняются и никуда не передаются: событие отбрасывается
/// по его типу. Единственное, что проверяется, — зажаты ли обе клавиши ⌘ (выход при заблокированном трекпаде).
@MainActor
final class EventTapKeyboardBlocker: KeyboardBlocking {
    /// NX_SYSDEFINED: через это событие приходят клавиши громкости, яркости и плеера.
    nonisolated static let systemDefinedType: UInt32 = 14
    /// NX_SUBTYPE_AUX_CONTROL_BUTTONS. Другие подтипы пропускаются.
    nonisolated static let mediaKeySubtype: Int16 = 8
    /// NX_SUBTYPE_AUX_MOUSE_BUTTONS
    nonisolated static let mouseButtonSubtype: Int16 = 7
    /// Клики, движение, прокрутка и жесты. Числа — типы CGEvent и NSEvent.
    nonisolated static let pointerTypes: [UInt32] = [
        1, 2, 3, 4, 5, 6, 7,        // левая и правая кнопки, движение, перетаскивание
        18, 19, 20,                 // поворот, начало и конец жеста
        22, 23, 24,                 // прокрутка, планшет
        25, 26, 27,                 // прочие кнопки
        29, 30, 31, 32, 34          // жест, масштаб, смахивание, двойной тап, сила нажатия
    ]

    private var tap: CFMachPort?
    private var source: CFRunLoopSource?
    private var deadline: TimeInterval = 0
    private var onInterrupted: (@MainActor () -> Void)?
    private var onExitKeys: (@MainActor (Bool) -> Void)?
    private var blocksPointer = false

    var isTrusted: Bool { AXIsProcessTrusted() }

    var isSecureInputActive: Bool { IsSecureEventInputEnabled() }

    func requestAccess() {
        // Значение kAXTrustedCheckOptionPrompt
        let options = ["AXTrustedCheckOptionPrompt": true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(options)
    }

    /// Зажаты левая и правая ⌘ одновременно (биты NX_DEVICELCMDKEYMASK и NX_DEVICERCMDKEYMASK).
    nonisolated static func isExitCombo(flags: UInt64) -> Bool {
        flags & 0x18 == 0x18
    }

    nonisolated static func shouldSuppress(type: UInt32, subtype: Int16?, blockPointer: Bool = false) -> Bool {
        switch type {
        case CGEventType.keyDown.rawValue, CGEventType.keyUp.rawValue, CGEventType.flagsChanged.rawValue:
            return true
        case systemDefinedType:
            return subtype == mediaKeySubtype || (blockPointer && subtype == mouseButtonSubtype)
        default:
            return blockPointer && pointerTypes.contains(type)
        }
    }

    func start(
        duration: TimeInterval,
        blockPointer: Bool,
        onExitKeys: @escaping @MainActor (Bool) -> Void,
        onInterrupted: @escaping @MainActor () -> Void
    ) -> Bool {
        stop()

        let types: [UInt32] = [
            CGEventType.keyDown.rawValue,
            CGEventType.keyUp.rawValue,
            CGEventType.flagsChanged.rawValue,
            Self.systemDefinedType
        ] + (blockPointer ? Self.pointerTypes : [])
        let mask = types.reduce(CGEventMask(0)) { $0 | (CGEventMask(1) << $1) }

        let callback: CGEventTapCallBack = { _, type, event, userInfo in
            guard let userInfo else { return Unmanaged.passUnretained(event) }
            let blocker = Unmanaged<EventTapKeyboardBlocker>.fromOpaque(userInfo).takeUnretainedValue()
            // Источник добавлен в главный run loop, поэтому колбэк всегда на главном потоке
            let suppress = MainActor.assumeIsolated { blocker.handle(type: type, event: event) }
            return suppress ? nil : Unmanaged.passUnretained(event)
        }

        // Если приложение упадёт или будет убито, macOS уничтожит перехват вместе с процессом
        guard let port = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .defaultTap,
            eventsOfInterest: mask,
            callback: callback,
            userInfo: Unmanaged.passUnretained(self).toOpaque()
        ) else { return false }

        let runLoopSource = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, port, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), runLoopSource, .commonModes)
        CGEvent.tapEnable(tap: port, enable: true)

        tap = port
        source = runLoopSource
        deadline = ProcessInfo.processInfo.systemUptime + duration
        self.onInterrupted = onInterrupted
        self.onExitKeys = onExitKeys
        blocksPointer = blockPointer
        return true
    }

    func stop() {
        if let tap {
            CGEvent.tapEnable(tap: tap, enable: false)
            CFMachPortInvalidate(tap)
        }
        if let source {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes)
        }
        tap = nil
        source = nil
        onInterrupted = nil
        onExitKeys = nil
        blocksPointer = false
    }

    private func handle(type: CGEventType, event: CGEvent) -> Bool {
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            // Не включаем перехват обратно: при любом сбое клавиатура должна работать
            let interrupted = onInterrupted
            Task { @MainActor in interrupted?() }
            return false
        }
        // Срок вышел, а таймер интерфейса почему-то не сработал — пропускаем ввод
        guard ProcessInfo.processInfo.systemUptime < deadline else { return false }

        let subtype = type.rawValue == Self.systemDefinedType
            ? NSEvent(cgEvent: event)?.subtype.rawValue
            : nil
        if blocksPointer, type == .flagsChanged {
            let held = Self.isExitCombo(flags: event.flags.rawValue)
            let report = onExitKeys
            Task { @MainActor in report?(held) }
        }
        return Self.shouldSuppress(type: type.rawValue, subtype: subtype, blockPointer: blocksPointer)
    }
}

enum KeyboardUnlockReason: Equatable {
    case user
    case exitKeys
    case timeout
    case appQuit
    case sleep
    case accessRevoked
    case interrupted

    var message: String {
        switch self {
        case .user, .exitKeys: return L("Клавиатура разблокирована.", "Keyboard unlocked.")
        case .timeout: return L("Время вышло, клавиатура разблокирована.", "Time is up, keyboard unlocked.")
        case .appQuit: return L("Клавиатура разблокирована перед выходом.", "Keyboard unlocked before quitting.")
        case .sleep: return L("Mac уходил в сон, клавиатура разблокирована.", "The Mac went to sleep, keyboard unlocked.")
        case .accessRevoked: return L("Универсальный доступ отключён, клавиатура разблокирована.", "Accessibility access was turned off, keyboard unlocked.")
        case .interrupted: return L("macOS прервала блокировку, клавиатура снова работает.", "macOS interrupted the lock, the keyboard works again.")
        }
    }
}

@MainActor
@Observable
final class KeyboardLockController {
    static let shared = KeyboardLockController(blocker: EventTapKeyboardBlocker())
    static let durations: [Int] = [30, 60, 120, 300]
    /// Сколько держать обе ⌘, чтобы случайное касание тряпкой не разблокировало.
    static let exitHoldSeconds: TimeInterval = 3

    private(set) var isPointerBlocked = false
    private(set) var isHoldingExitKeys = false

    private(set) var isLocked = false
    private(set) var remainingSeconds = 0
    private(set) var hasAccess: Bool
    private(set) var lastUnlockReason: KeyboardUnlockReason?
    private(set) var errorMessage: String?

    /// Вызывается при блокировке и разблокировке: окно с кнопкой выхода.
    @ObservationIgnored var onLockChange: (@MainActor (Bool) -> Void)?

    @ObservationIgnored private let blocker: KeyboardBlocking
    @ObservationIgnored private let now: () -> TimeInterval
    @ObservationIgnored private var deadline: TimeInterval = 0
    @ObservationIgnored private var exitKeysSince: TimeInterval?
    @ObservationIgnored private var timer: Timer?
    @ObservationIgnored private var activity: NSObjectProtocol?
    @ObservationIgnored private let subscriptions = NotificationSubscriptions()

    init(
        blocker: KeyboardBlocking,
        now: @escaping () -> TimeInterval = { ProcessInfo.processInfo.systemUptime }
    ) {
        self.blocker = blocker
        self.now = now
        self.hasAccess = blocker.isTrusted
        observeSystem()
    }

    func refreshAccess() {
        hasAccess = blocker.isTrusted
    }

    func requestAccess() {
        blocker.requestAccess()
        refreshAccess()
    }

    func lock(seconds: Int, blockPointer: Bool = false) {
        guard !isLocked else { return }
        errorMessage = nil
        lastUnlockReason = nil

        refreshAccess()
        guard hasAccess else {
            errorMessage = L("Нужен «Универсальный доступ».", "Accessibility access is required.")
            return
        }
        guard !blocker.isSecureInputActive else {
            errorMessage = L("Какое-то приложение включило защищённый ввод (обычно это поле пароля), и клавиатуру сейчас не заблокировать. Закройте его и повторите.", "An app has turned on secure input (usually a password field), so the keyboard can’t be locked right now. Close it and try again.")
            return
        }

        // Без срока блокировки не бывает: значение всегда в пределах списка
        let duration = min(max(seconds, Self.durations.first!), Self.durations.last!)
        let started = blocker.start(
            duration: TimeInterval(duration),
            blockPointer: blockPointer,
            onExitKeys: { [weak self] held in self?.exitKeysChanged(held) },
            onInterrupted: { [weak self] in self?.unlock(.interrupted) }
        )
        guard started else {
            errorMessage = L("macOS не разрешила заблокировать клавиатуру. Выключите и снова включите MacCleanup в «Универсальном доступе», затем перезапустите приложение.", "macOS didn’t allow locking the keyboard. Turn MacCleanup off and on again in Accessibility, then restart the app.")
            return
        }

        deadline = now() + TimeInterval(duration)
        remainingSeconds = duration
        isPointerBlocked = blockPointer
        isLocked = true
        // Чтобы App Nap не задерживал таймер разблокировки
        activity = ProcessInfo.processInfo.beginActivity(options: .userInitiated, reason: L("Клавиатура заблокирована", "Keyboard is locked"))

        let timer = Timer(timeInterval: 0.5, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
        // .common — таймер идёт и пока открыто меню или перетаскивается окно
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer

        onLockChange?(true)
    }

    func unlock(_ reason: KeyboardUnlockReason = .user) {
        guard isLocked else { return }
        blocker.stop()
        timer?.invalidate()
        timer = nil
        if let activity {
            ProcessInfo.processInfo.endActivity(activity)
        }
        activity = nil
        isLocked = false
        isPointerBlocked = false
        isHoldingExitKeys = false
        exitKeysSince = nil
        remainingSeconds = 0
        lastUnlockReason = reason
        onLockChange?(false)
    }

    func exitKeysChanged(_ held: Bool) {
        guard isLocked, isPointerBlocked else { return }
        isHoldingExitKeys = held
        if !held {
            exitKeysSince = nil
        } else if exitKeysSince == nil {
            exitKeysSince = now()
        }
    }

    func tick() {
        guard isLocked else { return }
        let left = deadline - now()
        if left <= 0 {
            unlock(.timeout)
        } else if !blocker.isTrusted {
            hasAccess = false
            unlock(.accessRevoked)
        } else if let since = exitKeysSince, now() - since >= Self.exitHoldSeconds {
            unlock(.exitKeys)
        } else {
            remainingSeconds = Int(left.rounded(.up))
        }
    }

    private func observeSystem() {
        let workspace = NSWorkspace.shared.notificationCenter
        let events: [(NotificationCenter, Notification.Name, KeyboardUnlockReason)] = [
            (.default, NSApplication.willTerminateNotification, .appQuit),
            (workspace, NSWorkspace.willSleepNotification, .sleep),
            (workspace, NSWorkspace.screensDidSleepNotification, .sleep),
            // Быстрое переключение пользователей
            (workspace, NSWorkspace.sessionDidResignActiveNotification, .interrupted)
        ]
        for (center, name, reason) in events {
            // queue: nil — обработчик срабатывает сразу; при выходе из приложения ждать очереди уже некогда
            subscriptions.add(center.addObserver(forName: name, object: nil, queue: nil) { [weak self] _ in
                MainActor.assumeIsolated { self?.unlock(reason) }
            }, in: center)
        }
    }
}

/// Подписки на уведомления, которые снимаются вместе с владельцем.
/// Отдельный класс без привязки к актору: его deinit может работать с подписками,
/// а deinit контроллера на главном акторе до macOS 15.4 этого не может.
private final class NotificationSubscriptions {
    private var tokens: [(NotificationCenter, NSObjectProtocol)] = []

    func add(_ token: NSObjectProtocol, in center: NotificationCenter) {
        tokens.append((center, token))
    }

    deinit {
        for (center, token) in tokens {
            center.removeObserver(token)
        }
    }
}
