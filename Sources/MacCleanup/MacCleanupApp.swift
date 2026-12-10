import AppKit
import SwiftUI

@main
struct MacCleanupApp: App {
    @State private var appState = AppState()

    init() {
        // Without this, launching through swift run gives no window and no focus
        NSApplication.shared.setActivationPolicy(.regular)
        NSApplication.shared.activate(ignoringOtherApps: true)
    }

    var body: some Scene {
        WindowGroup("MacCleanup") {
            ContentView()
                .environment(appState)
                .frame(minWidth: 960, minHeight: 640)
        }
        .windowStyle(.titleBar)
        .defaultSize(width: 1140, height: 740)
        .commands {
            CommandGroup(after: .toolbar) {
                Button(L("Быстрый переход…", "Quick Jump…")) {
                    appState.showCommandPalette = true
                }
                .keyboardShortcut("k", modifiers: .command)

                Button(L("Проверить Mac", "Scan Mac")) {
                    appState.selectedSection = .smartScan
                    Task { await appState.runSmartScan() }
                }
                .keyboardShortcut("r", modifiers: .command)

                Button(L("История очисток", "Cleanup History")) {
                    appState.showHistorySheet = true
                }
                .keyboardShortcut("y", modifiers: .command)
            }

            CommandGroup(replacing: .appSettings) {
                Button(L("Настройки…", "Settings…")) {
                    appState.selectedSection = .settings
                }
                .keyboardShortcut(",", modifiers: .command)
            }
        }

        MenuBarExtra {
            MenuBarMonitorView()
                .environment(appState)
        } label: {
            Label(ByteFormatter.string(appState.diskUsage.freeBytes), systemImage: "internaldrive")
        }
        .menuBarExtraStyle(.window)
    }
}
