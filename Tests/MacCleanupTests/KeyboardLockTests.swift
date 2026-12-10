import AppKit
import XCTest
@testable import MacCleanup

@MainActor
private final class FakeBlocker: KeyboardBlocking {
    var isTrusted = true
    var isSecureInputActive = false
    var canStart = true
    private(set) var isBlocking = false
    private(set) var startedDuration: TimeInterval?
    private(set) var blocksPointer = false
    private var onInterrupted: (@MainActor () -> Void)?

    func requestAccess() {}

    func start(
        duration: TimeInterval,
        blockPointer: Bool,
        onExitKeys: @escaping @MainActor (Bool) -> Void,
        onInterrupted: @escaping @MainActor () -> Void
    ) -> Bool {
        guard canStart else { return false }
        isBlocking = true
        startedDuration = duration
        blocksPointer = blockPointer
        self.onInterrupted = onInterrupted
        return true
    }

    func stop() {
        isBlocking = false
    }

    func interrupt() {
        onInterrupted?()
    }
}

@MainActor
final class KeyboardLockTests: XCTestCase {
    private var time: TimeInterval = 1000

    private func makeController(_ blocker: FakeBlocker) -> KeyboardLockController {
        let controller = KeyboardLockController(blocker: blocker, now: { [unowned self] in self.time })
        addTeardownBlock { @MainActor in controller.unlock() }
        return controller
    }

    func testDoesNotLockWithoutAccess() {
        let blocker = FakeBlocker()
        blocker.isTrusted = false
        let controller = makeController(blocker)

        controller.lock(seconds: 60)

        XCTAssertFalse(controller.isLocked)
        XCTAssertFalse(blocker.isBlocking)
        XCTAssertNotNil(controller.errorMessage)
    }

    func testDoesNotLockDuringSecureInputOrWhenTapFails() {
        let secure = FakeBlocker()
        secure.isSecureInputActive = true
        let failing = FakeBlocker()
        failing.canStart = false

        for blocker in [secure, failing] {
            let controller = makeController(blocker)
            controller.lock(seconds: 60)
            XCTAssertFalse(controller.isLocked)
            XCTAssertNotNil(controller.errorMessage)
        }
    }

    func testUnlocksByButton() {
        let blocker = FakeBlocker()
        let controller = makeController(blocker)
        var changes: [Bool] = []
        controller.onLockChange = { changes.append($0) }

        controller.lock(seconds: 60)
        XCTAssertTrue(controller.isLocked)
        XCTAssertTrue(blocker.isBlocking)

        controller.unlock()
        XCTAssertFalse(controller.isLocked)
        XCTAssertFalse(blocker.isBlocking)
        XCTAssertEqual(controller.lastUnlockReason, .user)
        XCTAssertEqual(changes, [true, false])
    }

    func testUnlocksByTimeout() {
        let blocker = FakeBlocker()
        let controller = makeController(blocker)
        controller.lock(seconds: 60)

        time += 59
        controller.tick()
        XCTAssertTrue(controller.isLocked)
        XCTAssertEqual(controller.remainingSeconds, 1)

        time += 1
        controller.tick()
        XCTAssertFalse(controller.isLocked)
        XCTAssertFalse(blocker.isBlocking)
        XCTAssertEqual(controller.lastUnlockReason, .timeout)
    }

    func testDurationIsAlwaysLimited() {
        for (requested, expected) in [(0, 30.0), (-5, 30.0), (100_000, 300.0)] {
            let blocker = FakeBlocker()
            let controller = makeController(blocker)
            controller.lock(seconds: requested)
            XCTAssertEqual(blocker.startedDuration, expected)
        }
    }

    func testUnlocksWhenAppQuits() {
        let blocker = FakeBlocker()
        let controller = makeController(blocker)
        controller.lock(seconds: 60)

        NotificationCenter.default.post(name: NSApplication.willTerminateNotification, object: nil)

        XCTAssertFalse(blocker.isBlocking)
        XCTAssertEqual(controller.lastUnlockReason, .appQuit)
    }

    func testControllerIsReleasedWithItsSubscriptions() {
        weak var released: KeyboardLockController?
        do {
            let controller = KeyboardLockController(blocker: FakeBlocker())
            released = controller
        }
        // Subscriptions don't retain the controller, and notifications after it is gone break nothing
        XCTAssertNil(released)
        NSWorkspace.shared.notificationCenter.post(name: NSWorkspace.willSleepNotification, object: nil)
    }

    func testUnlocksBeforeSleep() {
        let blocker = FakeBlocker()
        let controller = makeController(blocker)
        controller.lock(seconds: 60)

        NSWorkspace.shared.notificationCenter.post(name: NSWorkspace.willSleepNotification, object: nil)

        XCTAssertFalse(blocker.isBlocking)
        XCTAssertEqual(controller.lastUnlockReason, .sleep)
    }

    func testUnlocksWhenAccessIsRevoked() {
        let blocker = FakeBlocker()
        let controller = makeController(blocker)
        controller.lock(seconds: 60)

        blocker.isTrusted = false
        controller.tick()

        XCTAssertFalse(blocker.isBlocking)
        XCTAssertEqual(controller.lastUnlockReason, .accessRevoked)
    }

    func testUnlocksWhenSystemInterrupts() {
        let blocker = FakeBlocker()
        let controller = makeController(blocker)
        controller.lock(seconds: 60)

        blocker.interrupt()

        XCTAssertFalse(controller.isLocked)
        XCTAssertEqual(controller.lastUnlockReason, .interrupted)
    }

    func testPointerIsFreeByDefault() {
        let blocker = FakeBlocker()
        let controller = makeController(blocker)

        controller.lock(seconds: 60)

        XCTAssertFalse(blocker.blocksPointer)
        // The keyboard exit is needed only without a mouse, otherwise the cloth could press it easily
        controller.exitKeysChanged(true)
        time += 10
        controller.tick()
        XCTAssertTrue(controller.isLocked)
    }

    func testHoldingBothCommandKeysUnlocksBlockedPointer() {
        let blocker = FakeBlocker()
        let controller = makeController(blocker)
        controller.lock(seconds: 60, blockPointer: true)
        XCTAssertTrue(blocker.blocksPointer)

        controller.exitKeysChanged(true)
        time += 2
        controller.tick()
        XCTAssertTrue(controller.isLocked)

        // Released: the countdown starts over
        controller.exitKeysChanged(false)
        controller.exitKeysChanged(true)
        time += 2
        controller.tick()
        XCTAssertTrue(controller.isLocked)

        time += 1
        controller.tick()
        XCTAssertFalse(blocker.isBlocking)
        XCTAssertEqual(controller.lastUnlockReason, .exitKeys)
    }

    func testExitComboNeedsBothCommandKeys() {
        XCTAssertTrue(EventTapKeyboardBlocker.isExitCombo(flags: 0x100018))
        XCTAssertFalse(EventTapKeyboardBlocker.isExitCombo(flags: 0x100008))
        XCTAssertFalse(EventTapKeyboardBlocker.isExitCombo(flags: 0x100010))
        XCTAssertFalse(EventTapKeyboardBlocker.isExitCombo(flags: 0))
    }

    func testSuppressesPointerOnlyWhenAsked() {
        for type in [CGEventType.leftMouseDown, .rightMouseUp, .mouseMoved, .scrollWheel, .otherMouseDown] {
            XCTAssertTrue(EventTapKeyboardBlocker.shouldSuppress(type: type.rawValue, subtype: nil, blockPointer: true))
        }
    }

    func testSuppressesOnlyKeyboardEvents() {
        let suppress = { EventTapKeyboardBlocker.shouldSuppress(type: $0, subtype: $1) }
        for type in [CGEventType.keyDown, .keyUp, .flagsChanged] {
            XCTAssertTrue(suppress(type.rawValue, nil))
        }
        for type in [CGEventType.leftMouseDown, .leftMouseUp, .rightMouseDown, .mouseMoved, .leftMouseDragged, .scrollWheel] {
            XCTAssertFalse(suppress(type.rawValue, nil))
        }
        XCTAssertTrue(suppress(EventTapKeyboardBlocker.systemDefinedType, EventTapKeyboardBlocker.mediaKeySubtype))
        XCTAssertFalse(suppress(EventTapKeyboardBlocker.systemDefinedType, 7))
    }
}
