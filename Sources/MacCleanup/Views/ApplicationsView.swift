import AppKit
import SwiftUI

struct ApplicationsView: View {
    @Environment(AppState.self) private var state
    @Environment(\.colorScheme) private var scheme
    @State private var searchText = ""
    @State private var filter: AppFilter = .all
    @State private var expandedAppIDs: Set<String> = []
    @State private var confirmUninstall = false

    private enum AppFilter: String, CaseIterable, Identifiable {
        case all = "Все"
        case ready = "Не запущены"
        case running = "Запущены"
        case intel = "Только Intel"
        var id: String { rawValue }
    }

    private var filteredApps: [InstalledApp] {
        state.installedApps.filter { app in
            switch filter {
            case .all: break
            case .ready: if app.isRunning { return false }
            case .running: if !app.isRunning { return false }
            case .intel: if app.architecture != .intelOnly { return false }
            }
            if searchText.isEmpty { return true }
            return app.name.localizedCaseInsensitiveContains(searchText)
                || (app.bundleID?.localizedCaseInsensitiveContains(searchText) ?? false)
        }
    }

    private var totalAppsSize: Int64 {
        state.installedApps.reduce(0) { $0 + $1.size }
    }

    private var totalDataSize: Int64 {
        state.installedApps.reduce(0) { $0 + $1.relatedDataSize }
    }

    private var selectedTotalBytes: Int64 {
        state.installedApps.reduce(0) { $0 + $1.selectedRemovalSize }
    }

    private var selectedAppCount: Int {
        state.installedApps.filter { $0.selectedRemovalSize > 0 }.count
    }

    var body: some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 12) {
                ScreenHeader(.applications) {
                    Button {
                        Task { await state.scanApplications() }
                    } label: {
                        Label(L("Сканировать", "Scan"), systemImage: "arrow.clockwise")
                    }
                    .disabled(state.isScanningApps)
                }

                if !state.installedApps.isEmpty {
                    HStack(spacing: 12) {
                        HStack(spacing: 6) {
                            ForEach(AppFilter.allCases) { f in
                                FilterChip(title: "\(f.title) \(countForFilter(f))", isActive: filter == f) {
                                    filter = f
                                }
                            }
                        }

                        Spacer()

                        Text(L("Приложения: \(ByteFormatter.string(totalAppsSize)) · данные: \(ByteFormatter.string(totalDataSize))", "Apps: \(ByteFormatter.string(totalAppsSize)) · data: \(ByteFormatter.string(totalDataSize))"))
                            .font(.caption.weight(.semibold).monospacedDigit())
                            .foregroundStyle(.secondary)

                        TextField(L("Поиск…", "Search…"), text: $searchText)
                            .textFieldStyle(.roundedBorder)
                            .frame(width: 190)
                    }
                }
            }
            .headerInsets()

            Divider()

            if state.installedApps.isEmpty {
                EmptyScanView(
                    icon: "shippingbox",
                    title: L("Приложения ещё не просканированы", "Apps haven’t been scanned yet"),
                    actionTitle: L("Сканировать", "Scan"),
                    isLoading: state.isScanningApps
                ) {
                    Task { await state.scanApplications() }
                }
            } else {
                ScrollView {
                    LazyVStack(spacing: 10) {
                        ForEach(filteredApps) { app in
                            appRowCard(app)
                        }
                    }
                    .padding(24)
                }

                Divider()
                HStack {
                    Text(L("Выбрано приложений: \(selectedAppCount) (\(ByteFormatter.string(selectedTotalBytes)))", "Apps selected: \(selectedAppCount) (\(ByteFormatter.string(selectedTotalBytes)))"))
                        .font(.subheadline.monospacedDigit())
                        .foregroundStyle(selectedTotalBytes > 0 ? Color.primary : Color.secondary)
                    Spacer()
                    Button(L("Удалить", "Delete")) {
                        confirmUninstall = true
                    }
                    .buttonStyle(PrimaryButtonStyle())
                    .disabled(selectedTotalBytes == 0)
                }
                .padding(.horizontal, 24)
                .padding(.vertical, 12)
                .background(AppTheme.surface(scheme))
            }
        }
        .confirmationDialog(
            L("Перенести выбранное в Корзину (\(ByteFormatter.string(selectedTotalBytes)))?", "Move selection to Trash (\(ByteFormatter.string(selectedTotalBytes)))?"),
            isPresented: $confirmUninstall,
            titleVisibility: .visible
        ) {
            Button(L("Перенести в Корзину", "Move to Trash"), role: .destructive) {
                Task { await state.executeSelectedAppsUninstall() }
            }
            Button(L("Отмена", "Cancel"), role: .cancel) {}
        } message: {
            Text(L("Приложения и отмеченные данные можно будет вернуть из Корзины.", "Apps and selected data can be restored from the Trash."))
        }
    }

    private func countForFilter(_ f: AppFilter) -> Int {
        switch f {
        case .all: return state.installedApps.count
        case .ready: return state.installedApps.filter { !$0.isRunning }.count
        case .running: return state.installedApps.filter(\.isRunning).count
        case .intel: return state.installedApps.filter { $0.architecture == .intelOnly }.count
        }
    }

    private func appRowCard(_ app: InstalledApp) -> some View {
        let isExpanded = expandedAppIDs.contains(app.id)

        return DashboardCard(padding: 0) {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 12) {
                    Toggle("", isOn: Binding(
                        get: { app.isAppSelected },
                        set: { newVal in
                            state.setAppAndRelatedSelected(appID: app.id, selected: newVal)
                        }
                    ))
                    .labelsHidden()

                    Image(nsImage: NSWorkspace.shared.icon(forFile: app.path))
                        .resizable()
                        .frame(width: 34, height: 34)

                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 8) {
                            Text(app.name)
                                .font(.subheadline.weight(.semibold))
                            if let ver = app.version {
                                Text(ver.hasPrefix("v") ? ver : "v\(ver)")
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }
                            if app.architecture == .intelOnly {
                                BadgePill(text: app.architecture.title, color: AppTheme.amber)
                            } else if app.architecture != .unknown {
                                Text(app.architecture.title)
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        HStack(spacing: 8) {
                            if let bid = app.bundleID {
                                Text(bid)
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }
                            if !app.relatedFiles.isEmpty {
                                Text(L("· папок и файлов данных: \(app.relatedFiles.count)", "· data folders and files: \(app.relatedFiles.count)"))
                                    .font(.caption2)
                                    .foregroundStyle(.tertiary)
                            }
                        }
                    }

                    Spacer()

                    if app.isRunning, let bid = app.bundleID {
                        Button(L("Закрыть", "Quit")) {
                            if AppsScanner.quitRunningApp(bundleID: bid) {
                                state.markAppStopped(appID: app.id)
                                state.showToast(L("Закрываю «\(app.name)»", "Quitting “\(app.name)”"))
                            }
                        }
                        .controlSize(.small)
                    } else if app.requiresAdmin {
                        BadgePill(text: L("Нужны права админа", "Admin rights needed"), color: AppTheme.amber)
                    }

                    VStack(alignment: .trailing, spacing: 1) {
                        Text(ByteFormatter.string(app.size))
                            .font(.subheadline.weight(.bold).monospacedDigit())
                        if app.relatedDataSize > 0 || app.hasDeniedData {
                            Text(L("+ \(sizeLabel(app.relatedDataSize, isAccessDenied: app.hasDeniedData)) данных", "+ \(sizeLabel(app.relatedDataSize, isAccessDenied: app.hasDeniedData)) data"))
                                .font(.caption2.monospacedDigit())
                                .foregroundStyle(.secondary)
                        }
                    }
                    .frame(width: 120, alignment: .trailing)

                    Button {
                        withAnimation(.easeInOut(duration: 0.18)) {
                            if isExpanded {
                                expandedAppIDs.remove(app.id)
                            } else {
                                expandedAppIDs.insert(app.id)
                            }
                        }
                    } label: {
                        Image(systemName: isExpanded ? "chevron.up" : "chevron.down")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                            .frame(width: 24, height: 24)
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 11)
                .contentShape(Rectangle())
                .onTapGesture {
                    withAnimation(.easeInOut(duration: 0.18)) {
                        if isExpanded {
                            expandedAppIDs.remove(app.id)
                        } else {
                            expandedAppIDs.insert(app.id)
                        }
                    }
                }

                if isExpanded {
                    Divider().opacity(0.4)
                    VStack(spacing: 0) {
                        HStack(spacing: 10) {
                            Toggle("", isOn: Binding(
                                get: { app.isAppSelected },
                                set: { newVal in
                                    state.setOnlyAppBundleSelected(appID: app.id, selected: newVal)
                                }
                            ))
                            .labelsHidden()

                            Image(systemName: "app.badge")
                                .foregroundStyle(.secondary)
                                .frame(width: 16)

                            VStack(alignment: .leading, spacing: 1) {
                                Text(L("Приложение", "Application"))
                                    .font(.caption.weight(.medium))
                                Text(app.path)
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                                    .truncationMode(.middle)
                            }

                            Spacer()

                            RevealButton(path: app.path)

                            Text(ByteFormatter.string(app.size))
                                .font(.caption.weight(.semibold).monospacedDigit())
                                .frame(width: 82, alignment: .trailing)
                        }
                        .padding(.horizontal, 18)
                        .padding(.vertical, 8)

                        ForEach(app.relatedFiles) { rel in
                            Divider().padding(.leading, 46).opacity(0.3)
                            HStack(spacing: 10) {
                                Toggle("", isOn: Binding(
                                    get: { rel.isSelected },
                                    set: { newVal in
                                        state.setRelatedFileSelected(appID: app.id, relatedID: rel.id, selected: newVal)
                                    }
                                ))
                                .labelsHidden()

                                Image(systemName: rel.isRegenerable ? "internaldrive" : "folder")
                                    .foregroundStyle(.secondary)
                                    .frame(width: 16)

                                VStack(alignment: .leading, spacing: 1) {
                                    Text(rel.kind)
                                        .font(.caption.weight(.medium))
                                    Text(rel.path)
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                        .lineLimit(1)
                                        .truncationMode(.middle)
                                }

                                Spacer()

                                if !rel.isRegenerable {
                                    BadgePill(text: L("Ваши данные", "Your data"), color: AppTheme.amber)
                                }

                                RevealButton(path: rel.path)

                                Text(sizeLabel(rel.size, isAccessDenied: rel.isAccessDenied))
                                    .font(.caption.weight(.semibold).monospacedDigit())
                                    .frame(width: 82, alignment: .trailing)
                            }
                            .padding(.horizontal, 18)
                            .padding(.vertical, 8)
                        }
                    }
                    .background(Color.primary.opacity(0.025))
                }
            }
        }
    }
}
