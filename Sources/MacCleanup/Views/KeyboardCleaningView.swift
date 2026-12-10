import AppKit
import SwiftUI

struct KeyboardCleaningView: View {
    @Environment(\.colorScheme) private var scheme
    @AppStorage("keyboardCleaningSeconds") private var seconds = 60
    @AppStorage("keyboardCleaningBlockPointer") private var blockPointer = false
    private let lock = KeyboardLockController.shared

    var body: some View {
        VStack(spacing: 0) {
            ScreenHeader(.keyboardCleaning)
                .headerInsets()

            Divider()

            ScrollView {
                VStack(spacing: 10) {
                    if !lock.hasAccess {
                        accessCard
                    }
                    lockCard
                }
                .padding(24)
            }
        }
        .onAppear {
            lock.refreshAccess()
            lock.onLockChange = { KeyboardLockPanel.shared.setVisible($0) }
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            lock.refreshAccess()
        }
    }

    private var accessCard: some View {
        DashboardCard(padding: 14) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 12) {
                    Image(systemName: "accessibility")
                        .font(.title3)
                        .foregroundStyle(AppTheme.amber)
                        .frame(width: 24)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(L("Нужен «Универсальный доступ»", "Accessibility access required"))
                            .font(.subheadline.weight(.semibold))
                        Text(L("Без него macOS не даст приложению задержать нажатия. Включите MacCleanup в «Системные настройки → Конфиденциальность и безопасность → Универсальный доступ».", "Without it macOS won’t let the app intercept key presses. Turn on MacCleanup in System Settings → Privacy & Security → Accessibility."))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer()
                }
                HStack {
                    Spacer()
                    Button(L("Проверить", "Check")) {
                        lock.refreshAccess()
                    }
                    Button(L("Открыть настройки", "Open Settings")) {
                        openAccessibilitySettings()
                    }
                    Button(L("Запросить доступ", "Request access")) {
                        lock.requestAccess()
                    }
                    .buttonStyle(PrimaryButtonStyle())
                }
                .controlSize(.small)
            }
        }
    }

    private var lockCard: some View {
        DashboardCard(padding: 14) {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 14) {
                    Image(systemName: lock.isLocked ? "lock.fill" : "keyboard")
                        .font(.title3)
                        .foregroundStyle(.secondary)
                        .frame(width: 24)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(lock.isLocked ? L("Клавиатура заблокирована", "Keyboard is locked") : L("Заблокировать клавиатуру", "Lock keyboard"))
                            .font(.subheadline.weight(.semibold))
                        Text(lock.isLocked
                             ? L("Разблокируется сама через \(KeyboardLockPanel.timeString(lock.remainingSeconds))", "Unlocks automatically in \(KeyboardLockPanel.timeString(lock.remainingSeconds))")
                             : blockPointer
                             ? L("Чтобы разблокировать, удерживайте обе клавиши ⌘ три секунды или дождитесь таймера.", "To unlock, hold both ⌘ keys for three seconds or wait for the timer.")
                             : L("Мышь и трекпад работают. Разблокировать можно кнопкой, иначе это произойдёт по таймеру.", "Mouse and trackpad work. Unlock with the button, or it happens when the timer ends."))
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    if lock.isLocked {
                        Button(L("Разблокировать", "Unlock")) {
                            lock.unlock()
                        }
                        .buttonStyle(PrimaryButtonStyle())
                    } else {
                        Button(L("Заблокировать", "Lock")) {
                            lock.lock(seconds: seconds, blockPointer: blockPointer)
                        }
                        .buttonStyle(PrimaryButtonStyle())
                        .disabled(!lock.hasAccess)
                    }
                }

                HStack(spacing: 6) {
                    ForEach(KeyboardLockController.durations, id: \.self) { value in
                        FilterChip(title: durationTitle(value), isActive: seconds == value) {
                            seconds = value
                        }
                    }
                    Spacer()
                }
                .disabled(lock.isLocked)
                .padding(.leading, 38)

                Toggle(L("Блокировать и трекпад с мышью", "Lock the trackpad and mouse too"), isOn: $blockPointer)
                    .font(.caption)
                    .disabled(lock.isLocked)
                    .padding(.leading, 38)

                if let error = lock.errorMessage {
                    Text(error)
                        .font(.caption)
                        .foregroundStyle(AppTheme.amber)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.leading, 38)
                } else if let reason = lock.lastUnlockReason, !lock.isLocked {
                    Text(reason.message)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .padding(.leading, 38)
                }
            }
        }
    }

    private func durationTitle(_ value: Int) -> String {
        value < 60 ? L("\(value) сек", "\(value) s") : L("\(value / 60) мин", "\(value / 60) min")
    }

    private func openAccessibilitySettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
    }
}

/// Окно поверх остальных с кнопкой выхода: до неё можно добраться мышью,
/// даже если главное окно свёрнуто, закрыто или перекрыто.
@MainActor
final class KeyboardLockPanel: NSObject, NSWindowDelegate {
    static let shared = KeyboardLockPanel()

    private var panel: NSPanel?

    static func timeString(_ seconds: Int) -> String {
        String(format: "%d:%02d", seconds / 60, seconds % 60)
    }

    func setVisible(_ visible: Bool) {
        guard visible else {
            let closing = panel
            panel = nil
            closing?.delegate = nil
            closing?.close()
            return
        }
        guard panel == nil else { return }

        let panel = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: 360, height: 220),
            // nonactivatingPanel — кнопка срабатывает с первого клика, даже если активно другое приложение
            styleMask: [.titled, .closable, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.title = L("Чистка клавиатуры", "Keyboard Cleaning")
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.delegate = self
        panel.contentView = NSHostingView(rootView: KeyboardLockPanelView())
        panel.center()
        panel.makeKeyAndOrderFront(nil)
        self.panel = panel
    }

    // Закрытие окна тоже разблокирует: без него не должно оставаться скрытой блокировки
    func windowWillClose(_ notification: Notification) {
        panel = nil
        KeyboardLockController.shared.unlock()
    }
}

struct KeyboardLockPanelView: View {
    private let lock = KeyboardLockController.shared

    var body: some View {
        VStack(spacing: 14) {
            Image(systemName: "keyboard")
                .font(.system(size: 34))
                .foregroundStyle(.secondary)
            Text(L("Клавиатура заблокирована", "Keyboard is locked"))
                .font(.headline)
            Text(L("Разблокируется сама через \(KeyboardLockPanel.timeString(lock.remainingSeconds))", "Unlocks automatically in \(KeyboardLockPanel.timeString(lock.remainingSeconds))"))
                .font(.subheadline.monospacedDigit())
                .foregroundStyle(.secondary)
            if lock.isPointerBlocked {
                Text(lock.isHoldingExitKeys ? L("Держите…", "Keep holding…") : L("Удерживайте обе клавиши ⌘ три секунды", "Hold both ⌘ keys for three seconds"))
                    .font(.subheadline.weight(.medium))
            } else {
                Button(L("Разблокировать", "Unlock")) {
                    lock.unlock()
                }
                .buttonStyle(PrimaryButtonStyle())
            }
        }
        .padding(24)
        .frame(width: 360, height: 220)
    }
}
