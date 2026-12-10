import SwiftUI

struct LargeFilesView: View {
    @Environment(AppState.self) private var state
    @State private var selectedKind: LargeFileKind = .all
    @State private var searchText = ""
    @State private var confirmTrash = false

    private var filteredItems: [LargeFileItem] {
        state.largeFiles.filter { item in
            if selectedKind != .all && item.kind != selectedKind { return false }
            if !searchText.isEmpty {
                return item.name.localizedCaseInsensitiveContains(searchText)
                    || item.path.localizedCaseInsensitiveContains(searchText)
            }
            return true
        }
    }

    private var selectedBytes: Int64 {
        state.largeFiles.filter(\.isSelected).reduce(0) { $0 + $1.size }
    }

    var body: some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 12) {
                ScreenHeader(.largeFiles, note: L("От \(state.largeFilesMinMB) МБ. Удаляются в Корзину.", "From \(state.largeFilesMinMB) MB. Deleted files go to Trash.")) {
                    Button {
                        Task { await state.scanLargeFiles() }
                    } label: {
                        Label(L("Сканировать", "Scan"), systemImage: "arrow.clockwise")
                    }
                    .disabled(state.isScanningLargeFiles)

                    Button(L("В Корзину (\(ByteFormatter.string(selectedBytes)))", "To Trash (\(ByteFormatter.string(selectedBytes)))")) {
                        confirmTrash = true
                    }
                    .buttonStyle(PrimaryButtonStyle())
                    .disabled(selectedBytes == 0)
                }

                if !state.largeFiles.isEmpty {
                    HStack(spacing: 12) {
                        Picker("", selection: $selectedKind) {
                            ForEach(LargeFileKind.allCases, id: \.self) { kind in
                                Text(kind.title).tag(kind)
                            }
                        }
                        .pickerStyle(.segmented)
                        .labelsHidden()

                        TextField(L("Поиск…", "Search…"), text: $searchText)
                            .textFieldStyle(.roundedBorder)
                            .frame(maxWidth: 220)
                    }
                }
            }
            .headerInsets()

            Divider()

            if state.largeFiles.isEmpty {
                EmptyScanView(
                    icon: "doc.badge.clock",
                    title: L("Крупные файлы ещё не искались", "No large file search yet"),
                    message: L("Поиск по домашней папке. Почта, Фото и iCloud пропускаются.", "Searches the home folder. Mail, Photos and iCloud are skipped."),
                    actionTitle: L("Найти", "Find"),
                    isLoading: state.isScanningLargeFiles
                ) {
                    Task { await state.scanLargeFiles() }
                }
            } else {
                List {
                    ForEach(filteredItems) { item in
                        HStack(spacing: 12) {
                            Toggle("", isOn: state.flagBinding(\.largeFiles, id: item.id, \.isSelected))
                                .labelsHidden()

                            VStack(alignment: .leading, spacing: 2) {
                                HStack(spacing: 8) {
                                    Text(item.name)
                                        .font(.subheadline.weight(.medium))
                                        .lineLimit(1)
                                    BadgePill(text: item.kind.title)
                                }
                                Text(item.path)
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                                    .truncationMode(.middle)
                            }

                            Spacer()

                            if let opened = item.lastOpenedDate ?? item.modifiedDate {
                                Text(opened.formatted(date: .abbreviated, time: .omitted))
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .frame(width: 90, alignment: .trailing)
                                    .help(L("Последнее открытие", "Last opened"))
                            }

                            ExplainButton(path: item.path, size: item.size)
                            RevealButton(path: item.path)

                            Text(ByteFormatter.string(item.size))
                                .font(.subheadline.weight(.semibold).monospacedDigit())
                                .frame(width: 84, alignment: .trailing)
                        }
                        .padding(.vertical, 3)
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
                Task { await state.trashSelectedLargeFiles() }
            }
            Button(L("Отмена", "Cancel"), role: .cancel) {}
        }
    }
}
