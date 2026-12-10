import SwiftUI

struct PrivacyView: View {
    @Environment(AppState.self) private var state
    @Environment(\.colorScheme) private var scheme
    @State private var selectedGroup: PrivacyGroupKind = .browsers
    @State private var previewItem: PrivacyItem?
    @State private var confirmClean = false

    private var groupItems: [PrivacyItem] {
        state.privacyItems.filter { $0.group == selectedGroup }
    }

    private var selectedItems: [PrivacyItem] {
        state.privacyItems.filter(\.isSelected)
    }

    private var selectedBytes: Int64 {
        selectedItems.reduce(0) { $0 + $1.sizeBytes }
    }

    var body: some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 12) {
                ScreenHeader(.privacy, note: L("Пароли и cookies не затрагиваются.", "Passwords and cookies are not affected.")) {
                    Button {
                        Task { await state.scanPrivacy() }
                    } label: {
                        Label(L("Сканировать", "Scan"), systemImage: "arrow.clockwise")
                    }
                    .disabled(state.isScanningPrivacy)
                }

                HStack(spacing: 6) {
                    ForEach(PrivacyGroupKind.allCases) { group in
                        let count = state.privacyItems.filter { $0.group == group }.count
                        FilterChip(title: "\(group.rawValue) \(count)", isActive: selectedGroup == group) {
                            selectedGroup = group
                        }
                    }
                    Spacer()
                }
            }
            .headerInsets()

            Divider()

            if state.privacyItems.isEmpty {
                EmptyScanView(
                    icon: "hand.raised",
                    title: L("Данные ещё не проверены", "Data hasn’t been checked yet"),
                    actionTitle: L("Проверить", "Check"),
                    isLoading: state.isScanningPrivacy
                ) {
                    Task { await state.scanPrivacy() }
                }
            } else {
                ScrollView {
                    LazyVStack(spacing: 10) {
                        ForEach(groupItems) { item in
                            DashboardCard(padding: 14) {
                                HStack(spacing: 12) {
                                    Toggle("", isOn: state.flagBinding(\.privacyItems, id: item.id, \.isSelected))
                                        .labelsHidden()

                                    VStack(alignment: .leading, spacing: 3) {
                                        HStack(spacing: 8) {
                                            Text(item.title)
                                                .font(.subheadline.weight(.semibold))
                                            if !item.isLowRisk {
                                                BadgePill(text: L("Проверить", "Review"), color: AppTheme.amber)
                                            }
                                        }
                                        Text(item.subtitle)
                                            .font(.caption2)
                                            .foregroundStyle(.secondary)
                                            .lineLimit(1)
                                            .truncationMode(.middle)
                                    }

                                    Spacer()

                                    if !item.previewLines.isEmpty {
                                        Button(L("Показать", "Show")) {
                                            previewItem = item
                                        }
                                        .controlSize(.small)
                                    }

                                    VStack(alignment: .trailing, spacing: 2) {
                                        Text(ByteFormatter.string(item.sizeBytes))
                                            .font(.caption.weight(.semibold).monospacedDigit())
                                        if let commands = item.commandCount {
                                            Text(L("команд: \(commands)", "commands: \(commands)"))
                                                .font(.caption2.monospacedDigit())
                                                .foregroundStyle(.secondary)
                                        }
                                    }
                                    .frame(width: 96, alignment: .trailing)
                                }
                            }
                        }
                    }
                    .padding(24)
                }

                Divider()
                HStack {
                    Text(L("Выбрано: \(selectedItems.count) (\(ByteFormatter.string(selectedBytes)))", "Selected: \(selectedItems.count) (\(ByteFormatter.string(selectedBytes)))"))
                        .font(.subheadline.monospacedDigit())
                        .foregroundStyle(selectedItems.isEmpty ? Color.secondary : Color.primary)
                    Spacer()
                    Button(L("Очистить", "Clear")) {
                        confirmClean = true
                    }
                    .buttonStyle(PrimaryButtonStyle())
                    .disabled(selectedItems.isEmpty)
                }
                .padding(.horizontal, 24)
                .padding(.vertical, 12)
                .background(AppTheme.surface(scheme))
            }
        }
        .sheet(item: $previewItem) { item in
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Text(item.title)
                        .font(.headline)
                    Spacer()
                    Button(L("Закрыть", "Close")) { previewItem = nil }
                        .keyboardShortcut(.cancelAction)
                }
                Divider()
                List(Array(item.previewLines.enumerated()), id: \.offset) { _, line in
                    Text(line)
                        .font(.caption.monospaced())
                        .textSelection(.enabled)
                }
                .listStyle(.inset)
            }
            .padding(20)
            .frame(width: 560, height: 380)
        }
        .confirmationDialog(
            L("Очистить выбранное (\(selectedItems.count))?", "Clear selection (\(selectedItems.count))?"),
            isPresented: $confirmClean,
            titleVisibility: .visible
        ) {
            Button(L("Очистить", "Clear"), role: .destructive) {
                Task { await state.executePrivacyClean() }
            }
            Button(L("Отмена", "Cancel"), role: .cancel) {}
        } message: {
            Text(L("Файлы браузеров переносятся в Корзину, сначала закройте браузер. История терминала и буфер обмена стираются без восстановления.", "Browser files are moved to Trash, close the browser first. Terminal history and clipboard are erased for good."))
        }
        .task {
            if state.privacyItems.isEmpty {
                await state.scanPrivacy()
            }
        }
    }
}
