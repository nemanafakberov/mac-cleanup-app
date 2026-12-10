import SwiftUI

struct SettingsView: View {
    @State private var language = AppLanguage.selected
    @State private var isAskingRestart = false
    @Environment(AppState.self) private var state
    @Environment(\.colorScheme) private var scheme
    @State private var isTestingAI = false
    @State private var aiTestResult: String?
    @State private var aiTestIsError = false
    @State private var showCustomCLIPath = false

    var body: some View {
        @Bindable var bindableState = state

        VStack(spacing: 0) {
            ScreenHeader(.settings)
                .headerInsets()

            Divider()

            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    settingsSection(title: L("Оформление", "Appearance")) {
                        VStack(spacing: 0) {
                            settingsRow(icon: "circle.lefthalf.filled", title: L("Тема", "Theme")) {
                                HStack(spacing: 6) {
                                    themeButton(L("Системная", "System"), tag: 0, icon: "circle.lefthalf.filled")
                                    themeButton(L("Светлая", "Light"), tag: 1, icon: "sun.max")
                                    themeButton(L("Тёмная", "Dark"), tag: 2, icon: "moon")
                                }
                            }

                            Divider().opacity(0.35).padding(.vertical, 10)

                            settingsRow(icon: "globe", title: L("Язык", "Language")) {
                                Picker("", selection: $language) {
                                    Text(L("Как в системе", "System")).tag(AppLanguage.system)
                                    Text("Русский").tag(AppLanguage.ru)
                                    Text("English").tag(AppLanguage.en)
                                }
                                .labelsHidden()
                                .fixedSize()
                                .onChange(of: language) { _, choice in
                                    AppLanguage.select(choice)
                                    // A restart is needed only if the visible language actually changes
                                    let willBeEnglish = AppLanguage.resolveIsEnglish(
                                        choice, preferred: AppLanguage.systemLanguages
                                    )
                                    isAskingRestart = willBeEnglish != AppLanguage.isEnglish
                                }
                                .alert(L("Перезапустить MacCleanup?", "Restart MacCleanup?"), isPresented: $isAskingRestart) {
                                    Button(L("Перезапустить", "Restart")) { AppLanguage.restartApp() }
                                    Button(L("Позже", "Later"), role: .cancel) {}
                                } message: {
                                    Text(L("Язык сменится после перезапуска.", "The language changes after a restart."))
                                }
                            }
                        }
                    }

                    settingsSection(title: L("Сканирование", "Scanning")) {
                        VStack(spacing: 0) {
                            settingsRow(
                                icon: "arrow.down.circle",
                                title: L("Старые загрузки", "Old downloads"),
                                subtitle: L("Файлы в ~/Downloads старше этого срока", "Files in ~/Downloads older than this")
                            ) {
                                HStack(spacing: 8) {
                                    Text(L("\(state.oldDownloadsDays) дн.", "\(state.oldDownloadsDays) days"))
                                        .font(.subheadline.weight(.semibold).monospacedDigit())
                                        .frame(width: 58, alignment: .trailing)
                                    Stepper("", value: $bindableState.oldDownloadsDays, in: 7...365, step: 7)
                                        .labelsHidden()
                                }
                            }

                            Divider().opacity(0.35).padding(.vertical, 10)

                            settingsRow(
                                icon: "doc.badge.clock",
                                title: L("Крупные файлы", "Large files"),
                                subtitle: L("Минимальный размер", "Minimum size")
                            ) {
                                HStack(spacing: 8) {
                                    Text(L("\(state.largeFilesMinMB) МБ", "\(state.largeFilesMinMB) MB"))
                                        .font(.subheadline.weight(.semibold).monospacedDigit())
                                        .frame(width: 68, alignment: .trailing)
                                    Stepper("", value: $bindableState.largeFilesMinMB, in: 10...2000, step: 10)
                                        .labelsHidden()
                                }
                            }

                            Divider().opacity(0.35).padding(.vertical, 10)

                            settingsRow(
                                icon: "doc.on.doc",
                                title: L("Дубликаты", "Duplicates"),
                                subtitle: L("Минимальный размер", "Minimum size")
                            ) {
                                HStack(spacing: 8) {
                                    Text(L("\(state.duplicateMinMB) МБ", "\(state.duplicateMinMB) MB"))
                                        .font(.subheadline.weight(.semibold).monospacedDigit())
                                        .frame(width: 58, alignment: .trailing)
                                    Stepper("", value: $bindableState.duplicateMinMB, in: 1...500, step: 1)
                                        .labelsHidden()
                                }
                            }
                        }
                    }

                    settingsSection(title: L("ИИ-ассистент", "AI Assistant")) {
                        VStack(alignment: .leading, spacing: 12) {
                            ForEach(AIProviderCLI.allCases) { provider in
                                let detectedPath = state.detectedProviders[provider]
                                let isSelected = state.selectedAIProvider == provider
                                let installCmd = installCommand(for: provider)

                                HStack(spacing: 12) {
                                    Button {
                                        state.selectedAIProvider = provider
                                        aiTestResult = nil
                                    } label: {
                                        HStack(spacing: 10) {
                                            Image(systemName: isSelected ? "largecircle.fill.circle" : "circle")
                                                .foregroundStyle(isSelected ? AppTheme.brand(scheme) : .secondary)

                                            VStack(alignment: .leading, spacing: 2) {
                                                HStack(spacing: 8) {
                                                    Text(provider.rawValue)
                                                        .font(.subheadline.weight(.semibold))
                                                        .foregroundStyle(.primary)
                                                    if detectedPath != nil {
                                                        BadgePill(text: L("Установлен", "Installed"), color: AppTheme.green)
                                                    } else {
                                                        BadgePill(text: L("Не установлен", "Not installed"))
                                                    }
                                                }
                                                if let path = detectedPath {
                                                    Text(path)
                                                        .font(.caption2.monospaced())
                                                        .foregroundStyle(.secondary)
                                                } else {
                                                    Text(L("Установка: \(installCmd)", "Install: \(installCmd)"))
                                                        .font(.caption2.monospaced())
                                                        .foregroundStyle(.secondary)
                                                        .lineLimit(1)
                                                        .truncationMode(.tail)
                                                }
                                            }
                                            Spacer()
                                        }
                                        .contentShape(Rectangle())
                                    }
                                    .buttonStyle(.plain)

                                    if detectedPath != nil {
                                        if isSelected {
                                            Button {
                                                testAIConnection(provider: provider, path: detectedPath!)
                                            } label: {
                                                if isTestingAI {
                                                    ProgressView().controlSize(.small)
                                                } else {
                                                    Text(L("Проверить связь", "Test connection"))
                                                }
                                            }
                                            .controlSize(.small)
                                            .disabled(isTestingAI)
                                        }
                                    } else {
                                        Button(L("Копировать команду", "Copy command")) {
                                            NSPasteboard.general.clearContents()
                                            NSPasteboard.general.setString(installCmd, forType: .string)
                                            state.showToast(L("Команда скопирована", "Command copied"))
                                        }
                                        .controlSize(.small)
                                    }
                                }
                                .padding(10)
                                .background(
                                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                                        .fill(isSelected ? AppTheme.sidebarActive(scheme) : AppTheme.surface(scheme))
                                )
                            }

                            if let testMsg = aiTestResult {
                                HStack(spacing: 6) {
                                    Image(systemName: aiTestIsError ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                                        .foregroundStyle(aiTestIsError ? AppTheme.amber : AppTheme.green)
                                    Text(testMsg)
                                        .font(.caption)
                                        .foregroundStyle(aiTestIsError ? AppTheme.amber : AppTheme.green)
                                }
                            }

                            HStack {
                                DisclosureGroup(L("Путь к CLI вручную", "Set CLI path manually"), isExpanded: $showCustomCLIPath) {
                                    HStack(spacing: 8) {
                                        TextField("/Users/.../.local/bin/claude", text: $bindableState.customCLIPath)
                                            .textFieldStyle(.roundedBorder)
                                        Button(L("Обновить PATH", "Refresh PATH")) {
                                            state.refreshDiskAndPermissions()
                                            state.showToast(L("Список CLI обновлён", "CLI list updated"))
                                        }
                                    }
                                    .padding(.top, 6)
                                }
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            }
                        }
                    }

                    settingsSection(title: L("Доступ и история", "Access and history")) {
                        VStack(spacing: 0) {
                            settingsRow(
                                icon: "lock.shield",
                                title: L("Полный доступ к диску", "Full Disk Access"),
                                subtitle: L("Без него часть кэшей и остатков не видна", "Without it some caches and leftovers stay hidden")
                            ) {
                                HStack(spacing: 8) {
                                    BadgePill(
                                        text: state.hasFullDiskAccess ? L("Выдан", "Granted") : L("Не выдан", "Not granted"),
                                        color: state.hasFullDiskAccess ? AppTheme.green : AppTheme.amber
                                    )
                                    Button(L("Показать .app", "Show .app")) {
                                        SafetyGuard.revealCurrentAppInFinder()
                                    }
                                    Button(L("Системные настройки", "System Settings")) {
                                        SafetyGuard.openFullDiskAccessSettings()
                                    }
                                }
                            }

                            Divider().opacity(0.35).padding(.vertical, 10)

                            settingsRow(
                                icon: "clock.arrow.circlepath",
                                title: L("История очисток", "Cleanup history"),
                                subtitle: L("Записей: \(state.cleanupHistory.count)", "Entries: \(state.cleanupHistory.count)")
                            ) {
                                Button(L("Открыть", "Open")) {
                                    state.showHistorySheet = true
                                }
                            }
                        }
                    }
                }
                .padding(24)
            }
        }
    }

    private func settingsSection<Content: View>(title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
                .padding(.leading, 4)

            DashboardCard(padding: 16) {
                content()
            }
        }
    }

    private func settingsRow<Trailing: View>(
        icon: String,
        title: String,
        subtitle: String? = nil,
        @ViewBuilder trailing: () -> Trailing
    ) -> some View {
        HStack(spacing: 14) {
            Image(systemName: icon)
                .font(.system(size: 16))
                .foregroundStyle(.secondary)
                .frame(width: 22)

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.subheadline.weight(.medium))
                if let subtitle {
                    Text(subtitle)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            Spacer()

            trailing()
        }
    }

    private func installCommand(for provider: AIProviderCLI) -> String {
        switch provider {
        case .claude: return "curl -fsSL https://claude.ai/install.sh | bash"
        case .codex: return "npm i -g @openai/codex"
        case .gemini: return "npm i -g @google/gemini-cli"
        }
    }

    private func testAIConnection(provider: AIProviderCLI, path: String) {
        isTestingAI = true
        aiTestResult = nil
        Task {
            let res = await AIAssistantEngine.run(provider, at: path, prompt: L("Ответь одним словом: OK", "Reply with one word: OK"), timeoutSeconds: 35)

            isTestingAI = false
            if res.exitCode == 0 {
                aiTestIsError = false
                aiTestResult = L("\(provider.rawValue) отвечает", "\(provider.rawValue) is responding")
            } else {
                aiTestIsError = true
                let rawErr = res.stderr.trimmingCharacters(in: .whitespacesAndNewlines)
                let cleanErr = rawErr.replacingOccurrences(of: #"\u{001B}\[[0-9;]*[a-zA-Z]"#, with: "", options: .regularExpression)
                if cleanErr.contains("503") || res.exitCode == -2 {
                    aiTestResult = L("\(provider.rawValue) не отвечает (503 или таймаут). Попробуйте позже.", "\(provider.rawValue) is not responding (503 or timeout). Try again later.")
                } else {
                    aiTestResult = cleanErr.isEmpty ? L("Войдите в аккаунт: запустите \(provider.binaryName) в Терминале", "Sign in: run \(provider.binaryName) in Terminal") : String(cleanErr.prefix(180))
                }
            }
        }
    }

    private func themeButton(_ title: String, tag: Int, icon: String) -> some View {
        let active = state.appearancePreference == tag
        return Button {
            state.appearancePreference = tag
        } label: {
            HStack(spacing: 5) {
                Image(systemName: icon)
                    .font(.caption)
                Text(title)
                    .font(.caption.weight(active ? .semibold : .regular))
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(active ? AppTheme.brand(scheme) : AppTheme.muted(scheme))
            )
            .foregroundStyle(active ? AppTheme.brandForeground(scheme) : Color.primary)
        }
        .buttonStyle(.plain)
    }
}

struct HistorySheetView: View {
    @Environment(AppState.self) private var state
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text(L("История очисток", "Cleanup history"))
                    .font(.title2.weight(.semibold))
                Spacer()
                Button(L("Закрыть", "Close")) { dismiss() }
                    .keyboardShortcut(.cancelAction)
            }

            Divider()

            if state.cleanupHistory.isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: "clock")
                        .font(.largeTitle)
                        .foregroundStyle(.secondary)
                    Text(L("История пока пуста", "History is empty"))
                        .font(.headline)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                List(state.cleanupHistory) { rec in
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text(rec.actionTitle)
                                .font(.subheadline.weight(.semibold))
                            BadgePill(text: rec.policy.title, color: rec.policy.color)
                            Spacer()
                            Text(ByteFormatter.string(rec.freedBytes))
                                .font(.subheadline.weight(.bold).monospacedDigit())
                        }
                        Text(L("\(rec.date.formatted(date: .abbreviated, time: .shortened)) · объектов: \(rec.itemCount)", "\(rec.date.formatted(date: .abbreviated, time: .shortened)) · items: \(rec.itemCount)"))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 3)
                }
                .listStyle(.inset)
            }
        }
        .padding(20)
        .frame(width: 540, height: 420)
    }
}
