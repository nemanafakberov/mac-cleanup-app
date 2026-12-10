import AppKit
import ApplicationServices
import Carbon.HIToolbox
import Observation

/// The system side of the lock. A separate protocol keeps tests away from the real keyboard.
@MainActor
protocol KeyboardBlocking: AnyObject {
    var isTrusted: Bool { get }
    /// Another app turned on secure input: keystrokes bypass the tap.
    var isSecureInputActive: Bool { get }
    /// Shows the system Accessibility prompt.
    func requestAccess()
    /// Locks the keyboard (and with `blockPointer` the trackpad and mouse) for at most `duration` seconds.
    /// `onExitKeys`: both ⌘ keys were pressed or released. `onInterrupted`: macOS disabled the tap itself.
    func start(
        duration: TimeInterval,
        blockPointer: Bool,
        onExitKeys: @escaping @MainActor (Bool) -> Void,
        onInterrupted: @escaping @MainActor () -> Void
    ) -> Bool
    func stop()
}

/// Input event tap. Keystrokes are never stored or sent anywhere: an event is dropped
/// by its type. The only thing checked is whether both ⌘ keys are held (the exit when the trackpad is locked).
@MainActor
final class EventTapKeyboardBlocker: KeyboardBlocking {
    /// NX_SYSDEFINED: volume, brightness and media keys arrive through this event.
    nonisolated static let systemDefinedType: UInt32 = 14
    /// NX_SUBTYPE_AUX_CONTROL_BUTTONS. Other subtypes pass through.
    nonisolated static let mediaKeySubtype: Int16 = 8
    /// NX_SUBTYPE_AUX_MOUSE_BUTTONS
    nonisolated static let mouseButtonSubtype: Int16 = 7
    /// Clicks, movement, scrolling and gestures. The numbers are CGEvent and NSEvent types.
    nonisolated static let pointerTypes: [UInt32] = [
        1, 2, 3, 4, 5, 6, 7,        // left and right buttons, movement, dragging
        18, 19, 20,                 // rotation, gesture begin and end
        22, 23, 24,                 // scrolling, tablet
        25, 26, 27,                 // other buttons
        29, 30, 31, 32, 34          // gesture, magnify, swipe, smart zoom, pressure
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
        // Value of kAXTrustedCheckOptionPrompt
        let options = ["AXTrustedCheckOptionPrompt": true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(options)
    }

    /// Left and right ⌘ held at once (bits NX_DEVICELCMDKEYMASK and NX_DEVICERCMDKEYMASK).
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
            // The source is added to the main run loop, so the callback always runs on the main thread
            let suppress = MainActor.assumeIsolated { blocker.handle(type: type, event: event) }
            return suppress ? nil : Unmanaged.passUnretained(event)
        }

        // If the app crashes or is killed, macOS destroys the tap together with the process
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
            // Don't re-enable the tap: after any failure the keyboard must work
            let interrupted = onInterrupted
            Task { @MainActor in interrupted?() }
            return false
        }
        // Time is up but the UI timer somehow didn't fire: let input through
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
    /// How long to hold both ⌘ keys, so a stray touch of the cloth doesn't unlock.
    static let exitHoldSeconds: TimeInterval = 3

    private(set) var isPointerBlocked = false
    private(set) var isHoldingExitKeys = false

    private(set) var isLocked = false
    private(set) var remainingSeconds = 0
    private(set) var hasAccess: Bool
    private(set) var lastUnlockReason: KeyboardUnlockReason?
    private(set) var errorMessage: String?

    /// Called on lock and unlock: the window with the exit button.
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

        // A lock always has a time limit: the value is always within the list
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
        // So App Nap doesn't delay the unlock timer
        activity = ProcessInfo.processInfo.beginActivity(options: .userInitiated, reason: L("Клавиатура заблокирована", "Keyboard is locked"))

        let timer = Timer(timeInterval: 0.5, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
        // .common: the timer keeps running while a menu is open or a window is dragged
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
            // Fast user switching
            (workspace, NSWorkspace.sessionDidResignActiveNotification, .interrupted)
        ]
        for (center, name, reason) in events {
            // queue: nil runs the handler right away; when the app is quitting there is no time to wait for a queue
            subscriptions.add(center.addObserver(forName: name, object: nil, queue: nil) { [weak self] _ in
                MainActor.assumeIsolated { self?.unlock(reason) }
            }, in: center)
        }
    }
}

/// Notification subscriptions that are removed together with their owner.
/// A separate class not bound to an actor: its deinit can touch the subscriptions,
/// while the main-actor controller's deinit can't before macOS 15.4.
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
