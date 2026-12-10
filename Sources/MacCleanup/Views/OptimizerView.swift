import SwiftUI

struct OptimizerView: View {
    @Environment(AppState.self) private var state
    @Environment(\.colorScheme) private var scheme
    @State private var selectedCategory: OptimizerCategory = .all
    @State private var searchText = ""
    @State private var onlyPending = false

    private var pendingCount: Int {
        state.optimizerTweaks.filter(\.isPending).count
    }

    private var filteredItems: [SystemTweakState] {
        state.optimizerTweaks.filter { item in
            if onlyPending && !item.isPending { return false }
            if selectedCategory != .all && item.tweak.category != selectedCategory { return false }
            if !searchText.isEmpty {
                return item.tweak.title.localizedCaseInsensitiveContains(searchText)
                    || item.tweak.subtitle.localizedCaseInsensitiveContains(searchText)
            }
            return true
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 12) {
                ScreenHeader(.optimizer) {
                    Button {
                        Task { await state.loadOptimizerTweaks() }
                    } label: {
                        Label(L("Перечитать", "Reload"), systemImage: "arrow.clockwise")
                    }
                    .disabled(state.isLoadingOptimizer)
                }

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        FilterChip(title: L("Изменённые \(pendingCount)", "Changed \(pendingCount)"), isActive: onlyPending) {
                            onlyPending.toggle()
                        }

                        ForEach(OptimizerCategory.allCases) { cat in
                            let count = cat == .all
                                ? state.optimizerTweaks.count
                                : state.optimizerTweaks.filter { $0.tweak.category == cat }.count
                            FilterChip(title: "\(cat.title) \(count)", isActive: !onlyPending && selectedCategory == cat) {
                                onlyPending = false
                                selectedCategory = cat
                            }
                        }

                        Spacer()
                    }
                }

                TextField(L("Поиск…", "Search…"), text: $searchText)
                    .textFieldStyle(.roundedBorder)
            }
            .headerInsets()

            Divider()

            if state.optimizerTweaks.isEmpty {
                EmptyScanView(
                    icon: "slider.horizontal.3",
                    title: L("Настройки ещё не прочитаны", "Settings haven’t been read yet"),
                    actionTitle: L("Прочитать", "Read"),
                    isLoading: state.isLoadingOptimizer
                ) {
                    Task { await state.loadOptimizerTweaks() }
                }
            } else {
                ScrollView {
                    LazyVStack(spacing: 8) {
                        ForEach(filteredItems) { item in
                            DashboardCard(padding: 14) {
                                HStack(spacing: 14) {
                                    VStack(alignment: .leading, spacing: 3) {
                                        HStack(spacing: 8) {
                                            Text(item.tweak.title)
                                                .font(.subheadline.weight(.semibold))
                                            if item.tweak.isCaution {
                                                BadgePill(text: L("Осторожно", "Caution"), color: AppTheme.amber)
                                            }
                                            if item.isPending {
                                                BadgePill(text: L("Изменено", "Changed"))
                                            }
                                        }
                                        Text(item.tweak.subtitle)
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                    }

                                    Spacer()

                                    Toggle("", isOn: state.flagBinding(\.optimizerTweaks, id: item.id, \.desiredEnabled))
                                        .toggleStyle(.switch)
                                        .labelsHidden()
                                }
                            }
                        }
                    }
                    .padding(24)
                }
            }

            Divider()
            HStack(spacing: 12) {
                Text(L("Изменений: \(pendingCount)", "Changes: \(pendingCount)"))
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(pendingCount > 0 ? Color.primary : Color.secondary)

                Spacer()

                if pendingCount > 0 {
                    Button(L("Сбросить", "Reset")) {
                        for idx in state.optimizerTweaks.indices {
                            state.optimizerTweaks[idx].desiredEnabled = state.optimizerTweaks[idx].currentEnabled
                        }
                    }
                }

                Button {
                    Task { await state.applyOptimizerChanges() }
                } label: {
                    if state.isApplyingOptimizer {
                        HStack(spacing: 6) {
                            ProgressView().controlSize(.small)
                            Text(L("Применение…", "Applying…"))
                        }
                    } else {
                        Text(L("Применить", "Apply"))
                    }
                }
                .buttonStyle(PrimaryButtonStyle())
                .disabled(pendingCount == 0 || state.isApplyingOptimizer)
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 12)
            .background(AppTheme.surface(scheme))
        }
        .task {
            if state.optimizerTweaks.isEmpty {
                await state.loadOptimizerTweaks()
            }
        }
    }
}
