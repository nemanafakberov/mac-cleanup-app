import SwiftUI

/// Section header with buttons on the right. `note` is only what matters before acting.
struct ScreenHeader<Actions: View>: View {
    let title: String
    var note: String?
    let actions: Actions

    init(_ section: SidebarSection, note: String? = nil, @ViewBuilder actions: () -> Actions) {
        self.title = section.title
        self.note = note
        self.actions = actions()
    }

    var body: some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.title2.weight(.semibold))
                if let note {
                    Text(note)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }
            Spacer()
            actions
        }
    }
}

extension ScreenHeader where Actions == EmptyView {
    init(_ section: SidebarSection, note: String? = nil) {
        self.init(section, note: note) { EmptyView() }
    }
}

extension View {
    func headerInsets() -> some View {
        padding(.horizontal, 24)
            .padding(.top, 20)
            .padding(.bottom, 12)
    }
}

struct BadgePill: View {
    let text: String
    var color: Color = .secondary

    var body: some View {
        Text(text)
            .font(.caption.weight(.medium))
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(color.opacity(0.14), in: Capsule())
            .foregroundStyle(color)
    }
}

struct FilterChip: View {
    let title: String
    let isActive: Bool
    let action: () -> Void

    var body: some View {
        Button(title, action: action)
            .buttonStyle(.plain)
            .font(.caption.weight(isActive ? .semibold : .regular))
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(Color.primary.opacity(isActive ? 0.14 : 0.05), in: Capsule())
            .foregroundStyle(isActive ? Color.primary : Color.secondary)
    }
}

struct RevealButton: View {
    let path: String

    var body: some View {
        Button {
            SafetyGuard.revealInFinder(path)
        } label: {
            Image(systemName: "folder")
        }
        .buttonStyle(.borderless)
        .help(L("Показать в Finder", "Show in Finder"))
    }
}

struct ExplainButton: View {
    @Environment(AppState.self) private var state
    let path: String
    let size: Int64

    var body: some View {
        Button {
            state.askAIToExplain(path: path, size: size)
        } label: {
            Image(systemName: "questionmark.circle")
        }
        .buttonStyle(.borderless)
        .help(L("Спросить ИИ, что это", "Ask AI what this is"))
    }
}

struct EmptyScanView: View {
    let icon: String
    let title: String
    var message: String?
    let actionTitle: String
    let isLoading: Bool
    let action: () -> Void

    var body: some View {
        VStack(spacing: 14) {
            if isLoading {
                ProgressView()
                    .controlSize(.large)
                Text(L("Сканирование…", "Scanning…"))
                    .font(.headline)
            } else {
                Image(systemName: icon)
                    .font(.system(size: 40))
                    .foregroundStyle(.secondary)
                Text(title)
                    .font(.headline)
                if let message {
                    Text(message)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: 420)
                }
                Button(actionTitle, action: action)
                    .buttonStyle(PrimaryButtonStyle())
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(40)
    }
}

struct FullDiskAccessBanner: View {
    @Environment(AppState.self) private var state

    var body: some View {
        DashboardCard(padding: 12) {
            HStack(spacing: 12) {
                Image(systemName: "lock.shield")
                    .font(.title3)
                    .foregroundStyle(AppTheme.amber)
                VStack(alignment: .leading, spacing: 2) {
                    Text(L("Нет полного доступа к диску", "No Full Disk Access"))
                        .font(.subheadline.weight(.semibold))
                    Text(L("Добавьте этот .app в настройках и перезапустите приложение.", "Add this .app in Settings and restart the app."))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button(L("Показать .app", "Show .app")) {
                    SafetyGuard.revealCurrentAppInFinder()
                }
                Button(L("Проверить", "Check")) {
                    state.refreshDiskAndPermissions()
                }
                Button(L("Открыть настройки", "Open Settings")) {
                    SafetyGuard.openFullDiskAccessSettings()
                }
            }
            .controlSize(.small)
        }
    }
}

/// A folder size that says so when macOS didn't let us read all of it.
func sizeLabel(_ size: Int64, isAccessDenied: Bool) -> String {
    guard isAccessDenied else { return ByteFormatter.string(size) }
    return size > 0 ? "≥ \(ByteFormatter.string(size))" : L("Нет доступа", "No access")
}
