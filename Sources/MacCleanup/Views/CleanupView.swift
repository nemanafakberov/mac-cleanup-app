import SwiftUI

struct CleanupView: View {
    @Environment(AppState.self) private var state
    @State private var expandedCategories: Set<String> = ["user_caches", "dev_caches"]
    @State private var showConfirm = false

    var body: some View {
        @Bindable var bindableState = state

        VStack(spacing: 0) {
            ScreenHeader(.cleanup) {
                Button {
                    Task { await state.scanCleanup() }
                } label: {
                    Label(L("Сканировать", "Scan"), systemImage: "arrow.clockwise")
                }
                .disabled(state.isScanningCleanup)

                Button(L("Очистить (\(ByteFormatter.string(state.selectedCleanupBytes)))", "Clean (\(ByteFormatter.string(state.selectedCleanupBytes)))")) {
                    showConfirm = true
                }
                .buttonStyle(PrimaryButtonStyle())
                .disabled(state.selectedCleanupBytes == 0 || state.isScanningCleanup)
            }
            .headerInsets()

            Divider()

            if state.cleanupCategories.isEmpty {
                EmptyScanView(
                    icon: "paintbrush",
                    title: L("Кэши ещё не проверены", "Caches haven’t been checked yet"),
                    actionTitle: L("Проверить", "Check"),
                    isLoading: state.isScanningCleanup
                ) {
                    Task { await state.scanCleanup() }
                }
            } else {
                ScrollView {
                    LazyVStack(spacing: 12) {
                        ForEach($bindableState.cleanupCategories) { $category in
                            categoryCard(category: $category)
                        }
                    }
                    .padding(24)
                }
            }
        }
        .confirmationDialog(
            L("Очистить выбранное (\(ByteFormatter.string(state.selectedCleanupBytes)))?", "Clean selection (\(ByteFormatter.string(state.selectedCleanupBytes)))?"),
            isPresented: $showConfirm,
            titleVisibility: .visible
        ) {
            Button(L("Очистить", "Clean"), role: .destructive) {
                Task { await state.executeSelectedCleanup() }
            }
            Button(L("Отмена", "Cancel"), role: .cancel) {}
        } message: {
            Text(L("Кэши, логи и содержимое Корзины удаляются навсегда. Загрузки переносятся в Корзину.", "Caches, logs and Trash contents are deleted permanently. Downloads are moved to Trash."))
        }
    }

    private func categoryCard(category: Binding<CleanupCategory>) -> some View {
        let cat = category.wrappedValue
        let isExpanded = expandedCategories.contains(cat.id)

        return DashboardCard(padding: 0) {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 12) {
                    Button {
                        if isExpanded {
                            expandedCategories.remove(cat.id)
                        } else {
                            expandedCategories.insert(cat.id)
                        }
                    } label: {
                        Image(systemName: isExpanded ? "chevron.down" : "chevron.right")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(.secondary)
                            .frame(width: 16)
                    }
                    .buttonStyle(.plain)

                    Toggle("", isOn: Binding(
                        get: { cat.selectedCount > 0 },
                        set: { newVal in
                            for i in category.entries.indices {
                                category.entries[i].wrappedValue.isSelected = newVal
                            }
                        }
                    ))
                    .labelsHidden()

                    Image(systemName: cat.icon)
                        .font(.title3)
                        .foregroundStyle(.secondary)
                        .frame(width: 24)

                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 8) {
                            Text(cat.title)
                                .font(.headline)
                            if cat.risk == .review {
                                BadgePill(text: cat.risk.title, color: cat.risk.color)
                            }
                            BadgePill(text: cat.policy.title, color: cat.policy.color)
                        }
                        Text(cat.subtitle)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }

                    Spacer()

                    VStack(alignment: .trailing, spacing: 2) {
                        Text(ByteFormatter.string(cat.totalSize))
                            .font(.headline.monospacedDigit())
                        Text(L("выбрано: \(ByteFormatter.string(cat.selectedSize))", "selected: \(ByteFormatter.string(cat.selectedSize))"))
                            .font(.caption2.monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(14)

                if isExpanded {
                    Divider()
                    VStack(spacing: 0) {
                        ForEach(category.entries) { $entry in
                            HStack(spacing: 10) {
                                Toggle("", isOn: $entry.isSelected)
                                    .labelsHidden()

                                VStack(alignment: .leading, spacing: 2) {
                                    Text(entry.name)
                                        .font(.subheadline.weight(.medium))
                                        .lineLimit(1)
                                    Text(entry.path)
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                        .lineLimit(1)
                                        .truncationMode(.middle)
                                }

                                Spacer()

                                ExplainButton(path: entry.path, size: entry.size)
                                RevealButton(path: entry.path)

                                Text(ByteFormatter.string(entry.size))
                                    .font(.subheadline.monospacedDigit())
                                    .frame(width: 82, alignment: .trailing)
                            }
                            .padding(.horizontal, 16)
                            .padding(.vertical, 8)
                            Divider().padding(.leading, 40)
                        }
                    }
                }
            }
        }
    }
}
