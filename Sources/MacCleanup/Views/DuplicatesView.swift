import SwiftUI

struct DuplicatesView: View {
    @Environment(AppState.self) private var state
    @State private var confirmTrash = false

    private var totalReclaimable: Int64 {
        state.duplicateGroups.reduce(0) { $0 + $1.reclaimableSize }
    }

    var body: some View {
        @Bindable var bindableState = state

        VStack(spacing: 0) {
            ScreenHeader(.duplicates, note: L("Самая новая копия не отмечается.", "The newest copy is never selected.")) {
                Button {
                    Task { await state.scanDuplicates() }
                } label: {
                    Label(L("Сканировать", "Scan"), systemImage: "arrow.clockwise")
                }
                .disabled(state.isScanningDuplicates)

                Button(L("В Корзину (\(ByteFormatter.string(totalReclaimable)))", "To Trash (\(ByteFormatter.string(totalReclaimable)))")) {
                    confirmTrash = true
                }
                .buttonStyle(PrimaryButtonStyle())
                .disabled(totalReclaimable == 0)
            }
            .headerInsets()

            Divider()

            if state.duplicateGroups.isEmpty {
                EmptyScanView(
                    icon: "doc.on.doc",
                    title: L("Дубликатов нет или поиск ещё не запускался", "No duplicates, or no search yet"),
                    message: L("Сравнивает содержимое файлов в Загрузках, Документах, Фильмах, Изображениях и на Рабочем столе.", "Compares file contents in Downloads, Documents, Movies, Pictures and on the Desktop."),
                    actionTitle: L("Найти", "Find"),
                    isLoading: state.isScanningDuplicates
                ) {
                    Task { await state.scanDuplicates() }
                }
            } else {
                ScrollView {
                    LazyVStack(spacing: 12) {
                        ForEach($bindableState.duplicateGroups) { $group in
                            DashboardCard(padding: 14) {
                                VStack(alignment: .leading, spacing: 8) {
                                    HStack {
                                        Text(L("Копий: \(group.files.count), по \(ByteFormatter.string(group.fileSize))", "Copies: \(group.files.count), \(ByteFormatter.string(group.fileSize)) each"))
                                            .font(.headline)
                                        Spacer()
                                        Text(L("Освободится: \(ByteFormatter.string(group.reclaimableSize))", "Will free: \(ByteFormatter.string(group.reclaimableSize))"))
                                            .font(.subheadline.monospacedDigit())
                                            .foregroundStyle(.secondary)
                                    }

                                    if group.files.allSatisfy(\.isSelectedForTrash) {
                                        Text(L("Отмечены все копии. Группа будет пропущена.", "All copies are selected. The group will be skipped."))
                                            .font(.caption)
                                            .foregroundStyle(AppTheme.amber)
                                    }

                                    Divider()

                                    ForEach($group.files) { $file in
                                        HStack(spacing: 10) {
                                            Toggle("", isOn: $file.isSelectedForTrash)
                                                .labelsHidden()

                                            VStack(alignment: .leading, spacing: 1) {
                                                HStack(spacing: 8) {
                                                    Text(file.name)
                                                        .font(.subheadline.weight(.medium))
                                                    if file.isOriginal {
                                                        BadgePill(text: L("Оригинал", "Original"), color: AppTheme.green)
                                                    }
                                                }
                                                Text(file.path)
                                                    .font(.caption2)
                                                    .foregroundStyle(.secondary)
                                                    .lineLimit(1)
                                                    .truncationMode(.middle)
                                            }

                                            Spacer()

                                            Text(file.modifiedDate.formatted(date: .abbreviated, time: .shortened))
                                                .font(.caption)
                                                .foregroundStyle(.secondary)

                                            RevealButton(path: file.path)
                                        }
                                    }
                                }
                            }
                        }
                    }
                    .padding(24)
                }
            }
        }
        .confirmationDialog(
            L("Перенести в Корзину (\(ByteFormatter.string(totalReclaimable)))?", "Move to Trash (\(ByteFormatter.string(totalReclaimable)))?"),
            isPresented: $confirmTrash,
            titleVisibility: .visible
        ) {
            Button(L("Перенести в Корзину", "Move to Trash"), role: .destructive) {
                Task { await state.trashSelectedDuplicates() }
            }
            Button(L("Отмена", "Cancel"), role: .cancel) {}
        }
    }
}
