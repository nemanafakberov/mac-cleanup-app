import SwiftUI

struct AIAssistantView: View {
    @Environment(AppState.self) private var state
    @State private var pendingTrash: AIVerdictItem?

    var body: some View {
        @Bindable var bindableState = state

        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 12) {
                ScreenHeader(.aiAssistant, note: L("ИИ получает пути, имена и размеры файлов. Их содержимое приложение не отправляет.", "The AI receives file paths, names and sizes. The app doesn’t send their contents.")) {
                    Picker("", selection: $bindableState.selectedAIProvider) {
                        ForEach(AIProviderCLI.allCases) { p in
                            let found = state.detectedProviders[p] != nil
                            Text(found ? p.rawValue : L("\(p.rawValue) (не найден)", "\(p.rawValue) (not found)"))
                                .tag(p)
                        }
                    }
                    .labelsHidden()
                    .frame(width: 220)
                }

                HStack(spacing: 10) {
                    TextField(
                        L("Вопрос, например: куда делись 70 ГБ?", "Question, e.g. where did 70 GB go?"),
                        text: $bindableState.aiQuestion
                    )
                    .textFieldStyle(.roundedBorder)
                    .onSubmit {
                        Task { await state.runAIAnalysis() }
                    }

                    Button {
                        Task { await state.runAIAnalysis() }
                    } label: {
                        if state.isRunningAI {
                            HStack(spacing: 6) {
                                ProgressView().controlSize(.small)
                                Text(L("Анализ…", "Analyzing…"))
                            }
                        } else {
                            Text(L("Анализировать", "Analyze"))
                        }
                    }
                    .buttonStyle(PrimaryButtonStyle())
                    .disabled(state.isRunningAI)
                }
            }
            .headerInsets()

            Divider()

            if let error = state.aiError {
                VStack(spacing: 12) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.largeTitle)
                        .foregroundStyle(AppTheme.amber)
                    Text(L("Не удалось выполнить анализ", "Analysis failed"))
                        .font(.headline)
                    Text(error)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: 480)
                    HStack {
                        Button(L("Повторить", "Retry")) {
                            Task { await state.runAIAnalysis() }
                        }
                        .buttonStyle(PrimaryButtonStyle())
                        Button(L("Настройки", "Settings")) {
                            state.selectedSection = .settings
                        }
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(32)
            } else if state.aiVerdicts.isEmpty && state.aiSummaryText.isEmpty {
                EmptyScanView(
                    icon: "bubble.left",
                    title: L("Анализ ещё не запускался", "No analysis yet"),
                    message: L("ИИ разберёт самые большие папки и подскажет, что можно удалить.", "The AI will look at the largest folders and suggest what can be deleted."),
                    actionTitle: L("Анализировать", "Analyze"),
                    isLoading: state.isRunningAI
                ) {
                    Task { await state.runAIAnalysis() }
                }
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        if !state.aiSummaryText.isEmpty {
                            Text(state.aiSummaryText)
                                .textSelection(.enabled)
                        }

                        ForEach(state.aiVerdicts) { item in
                            DashboardCard {
                                HStack(alignment: .top, spacing: 14) {
                                    VStack(alignment: .leading, spacing: 4) {
                                        HStack(spacing: 8) {
                                            Text(item.title)
                                                .font(.headline)
                                            BadgePill(text: item.riskLevel.title, color: item.riskLevel.color)
                                            if item.isHandled {
                                                BadgePill(text: L("В Корзине", "In Trash"))
                                            }
                                        }
                                        Text(item.path)
                                            .font(.caption.monospaced())
                                            .foregroundStyle(.secondary)
                                            .textSelection(.enabled)
                                        Text(item.reason)
                                            .font(.subheadline)
                                            .foregroundStyle(.primary.opacity(0.85))
                                            .padding(.top, 2)
                                    }

                                    Spacer()

                                    VStack(alignment: .trailing, spacing: 8) {
                                        if item.sizeBytes > 0 {
                                            Text(ByteFormatter.string(item.sizeBytes))
                                                .font(.headline.monospacedDigit())
                                        }
                                        HStack(spacing: 6) {
                                            RevealButton(path: item.path)

                                            if !item.isHandled && item.canTrash && item.riskLevel != .keep {
                                                Button(L("В Корзину", "To Trash")) {
                                                    pendingTrash = item
                                                }
                                                .controlSize(.small)
                                            }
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
            L("Перенести в Корзину?", "Move to Trash?"),
            isPresented: Binding(get: { pendingTrash != nil }, set: { if !$0 { pendingTrash = nil } }),
            titleVisibility: .visible,
            presenting: pendingTrash
        ) { item in
            Button(L("Перенести в Корзину", "Move to Trash"), role: .destructive) {
                Task { await state.trashAIVerdictItem(item) }
            }
            Button(L("Отмена", "Cancel"), role: .cancel) {}
        } message: { item in
            Text(item.path)
        }
        .alert(L("Отправить данные в \(state.selectedAIProvider.rawValue)?", "Send data to \(state.selectedAIProvider.rawValue)?"), isPresented: $bindableState.isAskingAIConsent) {
            Button(L("Разрешить", "Allow")) {
                Task { await state.allowAIAndRun() }
            }
            Button(L("Отмена", "Cancel"), role: .cancel) {}
        } message: {
            Text(L("Пути, имена и размеры файлов и папок, а также ваш вопрос уйдут на серверы разработчика этого CLI. Имена могут содержать личные сведения. Содержимое файлов приложение не отправляет.", "File and folder paths, names and sizes, plus your question, will be sent to the servers of this CLI’s developer. Names may contain personal information. The app doesn’t send file contents."))
        }
    }
}
