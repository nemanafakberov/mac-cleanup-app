import SwiftUI

struct CommandPaletteView: View {
    @Environment(AppState.self) private var state
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""
    @FocusState private var isFocused: Bool

    private struct PaletteAction: Identifiable {
        let id: String
        let title: String
        let subtitle: String
        let icon: String
        let perform: @MainActor () -> Void
    }

    private var actions: [PaletteAction] {
        var list: [PaletteAction] = SidebarSection.allCases.map { section in
            PaletteAction(
                id: "nav_\(section.id)",
                title: section.title,
                subtitle: section.subtitle,
                icon: section.icon
            ) {
                state.selectedSection = section
            }
        }

        list.append(contentsOf: [
            PaletteAction(
                id: "act_smart_scan",
                title: L("Проверить Mac", "Scan Mac"),
                subtitle: L("Кэши, остатки, автозагрузка, защита", "Caches, leftovers, startup items, protection"),
                icon: "magnifyingglass"
            ) {
                state.selectedSection = .smartScan
                Task { await state.runSmartScan() }
            },
            PaletteAction(
                id: "act_space_map",
                title: L("Построить карту диска", "Build disk map"),
                subtitle: L("Сканировать домашнюю папку", "Scan the home folder"),
                icon: "chart.pie"
            ) {
                state.selectedSection = .spaceMap
                Task { await state.scanSpaceMap() }
            },
            PaletteAction(
                id: "act_ai",
                title: L("Разобрать диск с ИИ", "Analyze disk with AI"),
                subtitle: state.selectedAIProvider.rawValue,
                icon: "bubble.left"
            ) {
                state.selectedSection = .aiAssistant
                Task { await state.runAIAnalysis() }
            },
            PaletteAction(
                id: "act_history",
                title: L("История очисток", "Cleanup history"),
                subtitle: L("Что и когда удалялось", "What was deleted and when"),
                icon: "clock.arrow.circlepath"
            ) {
                state.showHistorySheet = true
            }
        ])

        guard !query.isEmpty else { return list }
        return list.filter {
            $0.title.localizedCaseInsensitiveContains(query)
            || $0.subtitle.localizedCaseInsensitiveContains(query)
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Image(systemName: "magnifyingglass")
                    .font(.title3)
                    .foregroundStyle(.secondary)
                TextField(L("Раздел или действие…", "Section or action…"), text: $query)
                    .textFieldStyle(.plain)
                    .font(.title3)
                    .focused($isFocused)
                    .onSubmit {
                        if let first = actions.first {
                            first.perform()
                            dismiss()
                        }
                    }
                Button("Esc") { dismiss() }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .keyboardShortcut(.cancelAction)
            }
            .padding(16)

            Divider()

            List(actions) { action in
                Button {
                    action.perform()
                    dismiss()
                } label: {
                    HStack(spacing: 12) {
                        Image(systemName: action.icon)
                            .foregroundStyle(.secondary)
                            .frame(width: 22)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(action.title)
                                .font(.subheadline.weight(.medium))
                            Text(action.subtitle)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .padding(.vertical, 3)
            }
            .listStyle(.inset)
        }
        .frame(width: 520, height: 380)
        .onAppear { isFocused = true }
    }
}
