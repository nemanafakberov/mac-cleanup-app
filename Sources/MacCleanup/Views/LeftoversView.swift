import SwiftUI

struct LeftoversView: View {
    @Environment(AppState.self) private var state
    @State private var searchText = ""
    @State private var confirmTrash = false

    private var filteredItems: [LeftoverItem] {
        state.leftovers.filter { item in
            guard !searchText.isEmpty else { return true }
            return item.appName.localizedCaseInsensitiveContains(searchText)
                || item.path.localizedCaseInsensitiveContains(searchText)
        }
    }

    private var selectedBytes: Int64 {
        state.leftovers.filter(\.isSelected).reduce(0) { $0 + $1.size }
    }

    var body: some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 12) {
                ScreenHeader(.leftovers, note: L("Папки в ~/Library без установленного приложения. Проверьте перед удалением.", "Folders in ~/Library with no installed app. Check before deleting.")) {
                    Button {
                        Task { await state.scanLeftovers() }
                    } label: {
                        Label(L("Сканировать", "Scan"), systemImage: "arrow.clockwise")
                    }
                    .disabled(state.isScanningLeftovers)

                    Button(L("В Корзину (\(ByteFormatter.string(selectedBytes)))", "To Trash (\(ByteFormatter.string(selectedBytes)))")) {
                        confirmTrash = true
                    }
                    .buttonStyle(PrimaryButtonStyle())
                    .disabled(selectedBytes == 0)
                }

                if !state.leftovers.isEmpty {
                    TextField(L("Поиск…", "Search…"), text: $searchText)
                        .textFieldStyle(.roundedBorder)
                }
            }
            .headerInsets()

            Divider()

            if state.leftovers.isEmpty {
                EmptyScanView(
                    icon: "puzzlepiece.extension",
                    title: L("Остатков нет или поиск ещё не запускался", "No leftovers, or no search yet"),
                    actionTitle: L("Найти", "Find"),
                    isLoading: state.isScanningLeftovers
                ) {
                    Task { await state.scanLeftovers() }
                }
            } else {
                List {
                    ForEach(filteredItems) { item in
                        HStack(spacing: 12) {
                            Toggle("", isOn: state.flagBinding(\.leftovers, id: item.id, \.isSelected))
                                .labelsHidden()

                            VStack(alignment: .leading, spacing: 3) {
                                HStack(spacing: 8) {
                                    Text(item.appName)
                                        .font(.subheadline.weight(.semibold))
                                    BadgePill(text: item.locationKind)
                                }
                                Text(item.path)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                                    .truncationMode(.middle)
                            }

                            Spacer()

                            Button(L("Не показывать", "Hide")) {
                                Task { await state.keepLeftoverForever(item) }
                            }
                            .controlSize(.small)
                            .help(L("Больше не считать эту папку остатком", "Stop treating this folder as a leftover"))

                            ExplainButton(path: item.path, size: item.size)
                            RevealButton(path: item.path)

                            Text(ByteFormatter.string(item.size))
                                .font(.subheadline.monospacedDigit())
                                .frame(width: 82, alignment: .trailing)
                        }
                        .padding(.vertical, 4)
                    }
                }
                .listStyle(.inset)
            }
        }
        .confirmationDialog(
            L("Перенести в Корзину (\(ByteFormatter.string(selectedBytes)))?", "Move to Trash (\(ByteFormatter.string(selectedBytes)))?"),
            isPresented: $confirmTrash,
            titleVisibility: .visible
        ) {
            Button(L("Перенести в Корзину", "Move to Trash"), role: .destructive) {
                Task { await state.trashSelectedLeftovers() }
            }
            Button(L("Отмена", "Cancel"), role: .cancel) {}
        }
    }
}
