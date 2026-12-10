import SwiftUI

struct ContentView: View {
    @Environment(AppState.self) private var state

    private var scheme: ColorScheme { state.effectiveColorScheme }

    var body: some View {
        @Bindable var bindableState = state

        ZStack(alignment: .bottomTrailing) {
            AppTheme.windowBackground(scheme).ignoresSafeArea()

            HStack(spacing: 0) {
                sidebarView
                    .frame(width: 240)
                    .background(AppTheme.windowBackground(scheme))

                Rectangle()
                    .fill(AppTheme.divider(scheme))
                    .frame(width: 1)

                Group {
                    switch state.selectedSection {
                    case .smartScan: SmartScanView()
                    case .cleanup: CleanupView()
                    case .leftovers: LeftoversView()
                    case .privacy: PrivacyView()
                    case .spaceMap: SpaceMapView()
                    case .applications: ApplicationsView()
                    case .largeFiles: LargeFilesView()
                    case .duplicates: DuplicatesView()
                    case .startup: StartupView()
                    case .security: SecurityView()
                    case .optimizer: OptimizerView()
                    case .maintenance: MaintenanceView()
                    case .keyboardCleaning: KeyboardCleaningView()
                    case .updates: UpdatesView()
                    case .aiAssistant: AIAssistantView()
                    case .settings: SettingsView()
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }

            if let message = state.toastMessage {
                HStack(spacing: 10) {
                    Image(systemName: state.toastIsError ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                        .foregroundStyle(state.toastIsError ? AppTheme.amber : AppTheme.green)
                    Text(message)
                        .font(.subheadline.weight(.medium))
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .background(AppTheme.cardBackground(scheme), in: Capsule())
                .overlay(Capsule().strokeBorder(AppTheme.cardBorder(scheme), lineWidth: 1))
                .padding(22)
                // Above the bottom bar of screens, so it doesn't cover the action button
                .padding(.bottom, 52)
                .transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.18), value: state.toastMessage)
        .environment(\.colorScheme, state.effectiveColorScheme)
        .tint(AppTheme.brand(state.effectiveColorScheme))
        .onAppear {
            state.applyAppearance()
        }
        .sheet(isPresented: $bindableState.showCommandPalette) {
            CommandPaletteView()
        }
        .sheet(isPresented: $bindableState.showHistorySheet) {
            HistorySheetView()
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            state.refreshDiskAndPermissions()
        }
    }

    private var sidebarView: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 10) {
                Image(nsImage: NSApp.applicationIconImage)
                    .resizable()
                    .interpolation(.high)
                    .frame(width: 28, height: 28)

                Text("MacCleanup")
                    .font(.system(size: 15, weight: .semibold))

                Spacer()

                Button {
                    state.showCommandPalette = true
                } label: {
                    Text("⌘K")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3)
                        .background(.primary.opacity(0.07), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                }
                .buttonStyle(.plain)
                .help(L("Разделы и действия (⌘K)", "Sections and actions (⌘K)"))
            }
            .padding(.horizontal, 16)
            .padding(.top, 16)
            .padding(.bottom, 14)

            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    ForEach(SidebarGroup.allCases) { group in
                        let items = SidebarSection.allCases.filter { $0.group == group && $0.isShownInSidebarList }
                        VStack(alignment: .leading, spacing: 2) {
                            if !group.rawValue.isEmpty {
                                Text(group.title.uppercased())
                                    .font(.system(size: 10, weight: .semibold))
                                    .tracking(0.6)
                                    .foregroundStyle(.secondary.opacity(0.85))
                                    .padding(.horizontal, 12)
                                    .padding(.bottom, 3)
                            }

                            ForEach(items) { section in
                                sidebarRow(section)
                            }
                        }
                    }
                }
                .padding(.horizontal, 10)
                .padding(.bottom, 12)
            }

            VStack(spacing: 0) {
                Rectangle()
                    .fill(AppTheme.divider(scheme))
                    .frame(height: 1)

                HStack(spacing: 10) {
                    Image(systemName: "laptopcomputer")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(state.monitor.hardware.hostName)
                            .font(.caption.weight(.semibold))
                            .lineLimit(1)
                        Text(state.monitor.hardware.modelDisplayName)
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                    Spacer()
                    Button {
                        state.selectedSection = .settings
                    } label: {
                        Image(systemName: "gearshape")
                            .font(.subheadline)
                            .foregroundStyle(state.selectedSection == .settings ? AppTheme.brand(scheme) : .secondary)
                            .padding(6)
                            .background(
                                RoundedRectangle(cornerRadius: 7, style: .continuous)
                                    .fill(state.selectedSection == .settings ? AppTheme.sidebarActive(scheme) : Color.clear)
                            )
                    }
                    .buttonStyle(.plain)
                    .help(L("Настройки (⌘,)", "Settings (⌘,)"))
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 12)
            }
        }
    }

    private func sidebarRow(_ section: SidebarSection) -> some View {
        let active = state.selectedSection == section
        let shape = RoundedRectangle(cornerRadius: 8, style: .continuous)

        return Button {
            state.selectedSection = section
        } label: {
            HStack(spacing: 10) {
                Image(systemName: section.icon)
                    .font(.system(size: 13, weight: active ? .semibold : .regular))
                    .frame(width: 18)
                    .foregroundStyle(active ? AppTheme.brand(scheme) : .secondary)

                Text(section.title)
                    .font(.subheadline.weight(active ? .semibold : .regular))
                    .foregroundStyle(active ? Color.primary : Color.primary.opacity(0.78))
                    .lineLimit(1)

                Spacer()

                if let badge = badgeText(for: section) {
                    Text(badge)
                        .font(.caption2.monospacedDigit().weight(.medium))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(
                            Capsule().fill(AppTheme.muted(scheme))
                        )
                        .foregroundStyle(.secondary)
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .background {
                if active {
                    shape.fill(AppTheme.sidebarActive(scheme))
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func badgeText(for section: SidebarSection) -> String? {
        switch section {
        case .cleanup:
            let total = state.cleanupCategories.reduce(0) { $0 + $1.totalSize }
            return total > 0 ? ByteFormatter.string(total) : nil
        case .leftovers:
            return state.leftovers.isEmpty ? nil : "\(state.leftovers.count)"
        case .duplicates:
            return state.duplicateGroups.isEmpty ? nil : "\(state.duplicateGroups.count)"
        case .startup:
            return state.startupItems.isEmpty ? nil : "\(state.startupItems.count)"
        default:
            return nil
        }
    }
}
