import SwiftUI

struct StartupView: View {
    @Environment(AppState.self) private var state
    @State private var searchText = ""

    private var filtered: [StartupItem] {
        guard !searchText.isEmpty else { return state.startupItems }
        return state.startupItems.filter {
            $0.label.localizedCaseInsensitiveContains(searchText)
            || $0.program.localizedCaseInsensitiveContains(searchText)
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 12) {
                ScreenHeader(.startup, note: L("Выключение не удаляет .plist.", "Turning off doesn’t delete the .plist.")) {
                    Button {
                        Task { await state.scanStartup() }
                    } label: {
                        Label(L("Сканировать", "Scan"), systemImage: "arrow.clockwise")
                    }
                    .disabled(state.isScanningStartup)
                }

                if !state.startupItems.isEmpty {
                    TextField(L("Поиск…", "Search…"), text: $searchText)
                        .textFieldStyle(.roundedBorder)
                }
            }
            .headerInsets()

            Divider()

            if state.startupItems.isEmpty {
                EmptyScanView(
                    icon: "power",
                    title: L("Автозагрузка ещё не проверена", "Startup items haven’t been checked yet"),
                    actionTitle: L("Проверить", "Check"),
                    isLoading: state.isScanningStartup
                ) {
                    Task { await state.scanStartup() }
                }
            } else {
                List(filtered) { item in
                    HStack(spacing: 12) {
                        Toggle("", isOn: Binding(
                            get: { item.isEnabled },
                            set: { newVal in
                                Task { await state.toggleStartupItem(item, enabled: newVal) }
                            }
                        ))
                        .toggleStyle(.switch)
                        .labelsHidden()
                        .disabled(!item.canToggleWithoutSudo)

                        VStack(alignment: .leading, spacing: 3) {
                            HStack(spacing: 8) {
                                Text(item.label)
                                    .font(.subheadline.weight(.semibold))
                                BadgePill(text: item.scope.title)
                                if item.missingPath != nil {
                                    BadgePill(text: L("Файл не найден", "File not found"), color: AppTheme.amber)
                                } else if item.isLoaded {
                                    BadgePill(text: L("Активен", "Active"), color: AppTheme.green)
                                }
                            }
                            Text(item.program)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                                .truncationMode(.middle)
                                .help(item.missingPath.map { L("Нет файла: \($0)", "Missing file: \($0)") } ?? item.program)
                        }

                        Spacer()

                        RevealButton(path: item.plistPath)
                    }
                    .padding(.vertical, 4)
                }
                .listStyle(.inset)
            }
        }
    }
}
