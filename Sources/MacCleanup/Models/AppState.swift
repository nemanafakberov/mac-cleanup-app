import AppKit
import Foundation
import SwiftUI

@MainActor
@Observable
final class AppState {
    // Navigation & UI
    var selectedSection: SidebarSection = .smartScan
    var showCommandPalette: Bool = false
    var appearancePreference: Int {
        didSet {
            UserDefaults.standard.set(appearancePreference, forKey: "appearancePreference")
            applyAppearance()
        }
    }
    var systemIsDark: Bool = (UserDefaults.standard.string(forKey: "AppleInterfaceStyle") == "Dark")

    var effectiveColorScheme: ColorScheme {
        switch appearancePreference {
        case 1: return .light
        case 2: return .dark
        default: return systemIsDark ? .dark : .light
        }
    }

    let monitor = SystemMonitor()

    var diskUsage: DiskUsageInfo = .current()
    var hasFullDiskAccess: Bool = SafetyGuard.hasFullDiskAccess()
    var lastSmartScanDate: Date?

    var toastMessage: String?
    var toastIsError: Bool = false

    // Settings
    var oldDownloadsDays: Int = 30
    var largeFilesMinMB: Int = 50
    var duplicateMinMB: Int = 1
    var selectedAIProvider: AIProviderCLI = .claude
    var customCLIPath: String = ""
    var detectedProviders: [AIProviderCLI: String] = [:]

    // Cleanup
    var isSmartScanning: Bool = false
    var isScanningCleanup: Bool = false
    var cleanupCategories: [CleanupCategory] = []

    // Leftovers
    var isScanningLeftovers: Bool = false
    var leftovers: [LeftoverItem] = []

    // Space map
    var isScanningSpaceMap: Bool = false
    var spaceMapRoot: DiskNode?
    var spaceMapStack: [DiskNode] = []

    // Applications
    var isScanningApps: Bool = false
    var installedApps: [InstalledApp] = []

    // Large files
    var isScanningLargeFiles: Bool = false
    var largeFiles: [LargeFileItem] = []

    // Duplicates
    var isScanningDuplicates: Bool = false
    var duplicateGroups: [DuplicateGroup] = []

    // Startup
    var isScanningStartup: Bool = false
    var startupItems: [StartupItem] = []

    // Security
    var isScanningSecurity: Bool = false
    var securityChecks: [SecurityCheckItem] = []
    var chromeExtensions: [ChromeExtensionInfo] = []
    var securityDiff: SecurityDiffReport?

    // Updates
    var isScanningUpdates: Bool = false
    var updatesReport: UpdatesReport?

    // AI
    var isRunningAI: Bool = false
    var aiQuestion: String = ""
    var aiSummaryText: String = ""
    var aiVerdicts: [AIVerdictItem] = []
    var aiError: String?
    var isAskingAIConsent = false

    // Snapshots & history
    var diskSnapshots: [DiskSnapshot] = []
    var cleanupHistory: [CleanupHistoryRecord] = []
    var showHistorySheet: Bool = false

    // Optimizer
    var isLoadingOptimizer: Bool = false
    var isApplyingOptimizer: Bool = false
    var optimizerTweaks: [SystemTweakState] = []

    // Privacy
    var isScanningPrivacy: Bool = false
    var privacyItems: [PrivacyItem] = []

    init() {
        let savedAppearance = UserDefaults.standard.object(forKey: "appearancePreference") as? Int ?? 0
        self.appearancePreference = savedAppearance
        applyAppearance()

        DistributedNotificationCenter.default().addObserver(
            forName: Notification.Name("AppleInterfaceThemeChangedNotification"),
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.systemIsDark = (UserDefaults.standard.string(forKey: "AppleInterfaceStyle") == "Dark")
                self?.applyAppearance()
            }
        }

        detectedProviders = AIAssistantEngine.detectAvailableProviders()
        if detectedProviders[.claude] != nil {
            selectedAIProvider = .claude
        } else if detectedProviders[.codex] != nil {
            selectedAIProvider = .codex
        } else if detectedProviders[.gemini] != nil {
            selectedAIProvider = .gemini
        }
        Task {
            diskSnapshots = await SnapshotAndHistoryStore.shared.loadSnapshots()
            cleanupHistory = await SnapshotAndHistoryStore.shared.loadHistory()
        }
        monitor.start()
    }

    func applyAppearance() {
        systemIsDark = (UserDefaults.standard.string(forKey: "AppleInterfaceStyle") == "Dark")
        let target: NSAppearance?
        switch appearancePreference {
        case 1:
            target = NSAppearance(named: .aqua)
        case 2:
            target = NSAppearance(named: .darkAqua)
        default:
            target = nil
        }
        // Don't touch NSApp.appearance, so the menu bar popover always follows the macOS theme;
        // the theme applies only to the app's regular windows.
        NSApp?.appearance = nil
        for window in NSApp?.windows ?? [] {
            if !(window is NSPanel) && window.styleMask.contains(.titled) {
                window.appearance = target
            } else {
                window.appearance = nil
            }
        }
    }

    var safeReclaimableBytes: Int64 {
        cleanupCategories
            .filter { $0.risk == .safe }
            .reduce(0) { $0 + $1.totalSize }
    }

    var reviewReclaimableBytes: Int64 {
        let catReview = cleanupCategories
            .filter { $0.risk == .review }
            .reduce(0) { $0 + $1.totalSize }
        let left = leftovers.reduce(0) { $0 + $1.size }
        let dups = duplicateGroups.reduce(0) { $0 + $1.reclaimableSize }
        return catReview + left + dups
    }

    var selectedCleanupBytes: Int64 {
        cleanupCategories.reduce(0) { $0 + $1.selectedSize }
    }

    /// Binding to a list item's flag by its id (lists are filtered, so indexes don't work).
    func flagBinding<Item: Identifiable>(
        _ list: ReferenceWritableKeyPath<AppState, [Item]>,
        id: Item.ID,
        _ flag: WritableKeyPath<Item, Bool>
    ) -> Binding<Bool> {
        Binding(
            get: { self[keyPath: list].first { $0.id == id }?[keyPath: flag] ?? false },
            set: { value in
                if let index = self[keyPath: list].firstIndex(where: { $0.id == id }) {
                    self[keyPath: list][index][keyPath: flag] = value
                }
            }
        )
    }

    func refreshDiskAndPermissions() {
        diskUsage = .current()
        hasFullDiskAccess = SafetyGuard.hasFullDiskAccess()
        detectedProviders = AIAssistantEngine.detectAvailableProviders()
    }

    func showToast(_ message: String, isError: Bool = false) {
        toastMessage = message
        toastIsError = isError
        Task {
            // An error with an explanation needs time to be read
            try? await Task.sleep(for: .seconds(isError ? 10 : 4))
            if toastMessage == message {
                toastMessage = nil
            }
        }
    }

    // MARK: - Smart Scan

    func runSmartScan() async {
        guard !isSmartScanning else { return }
        isSmartScanning = true
        refreshDiskAndPermissions()

        async let cleanupTask = CleanupScanner.scanAll(oldDownloadsDays: oldDownloadsDays)
        async let leftoversTask = LeftoversScanner.scan()
        async let securityTask = SecurityScanner.runFullAudit()
        async let startupTask = StartupManager.scan()

        cleanupCategories = await cleanupTask
        leftovers = await leftoversTask
        let secAudit = await securityTask
        securityChecks = secAudit.checks
        chromeExtensions = secAudit.chromeExtensions
        securityDiff = secAudit.diff
        startupItems = await startupTask
        lastSmartScanDate = Date()

        isSmartScanning = false
        showToast(L("Можно очистить \(ByteFormatter.string(safeReclaimableBytes))", "You can clean \(ByteFormatter.string(safeReclaimableBytes))"))
    }

    // MARK: - Individual Scans

    func scanCleanup() async {
        guard !isScanningCleanup else { return }
        isScanningCleanup = true
        cleanupCategories = await CleanupScanner.scanAll(oldDownloadsDays: oldDownloadsDays)
        isScanningCleanup = false
    }

    func scanLeftovers() async {
        guard !isScanningLeftovers else { return }
        isScanningLeftovers = true
        leftovers = await LeftoversScanner.scan()
        isScanningLeftovers = false
    }

    func scanSpaceMap(path: String = SafetyGuard.homePath) async {
        guard !isScanningSpaceMap else { return }
        isScanningSpaceMap = true
        let root = await DiskScanner.scanSpaceMap(rootPath: path, maxDepth: 2)
        spaceMapRoot = root
        spaceMapStack = [root]
        isScanningSpaceMap = false
    }

    func drillIntoSpaceMap(node: DiskNode) async {
        guard node.isDirectory else { return }
        if !node.children.isEmpty {
            spaceMapStack.append(node)
        } else {
            isScanningSpaceMap = true
            let expanded = await DiskScanner.scanSpaceMap(rootPath: node.path, maxDepth: 2)
            spaceMapStack.append(expanded)
            isScanningSpaceMap = false
        }
    }

    func scanApplications() async {
        guard !isScanningApps else { return }
        isScanningApps = true
        installedApps = await AppsScanner.scanInstalledApps()
        isScanningApps = false
    }

    func scanLargeFiles() async {
        guard !isScanningLargeFiles else { return }
        isScanningLargeFiles = true
        largeFiles = await DiskScanner.scanLargeFiles(minSizeMB: largeFilesMinMB)
        isScanningLargeFiles = false
    }

    func scanDuplicates() async {
        guard !isScanningDuplicates else { return }
        isScanningDuplicates = true
        let home = SafetyGuard.homePath
        let roots = [
            "\(home)/Downloads",
            "\(home)/Desktop",
            "\(home)/Documents",
            "\(home)/Movies",
            "\(home)/Pictures"
        ]
        duplicateGroups = await DuplicateScanner.scan(
            roots: roots,
            minSizeBytes: Int64(duplicateMinMB) * 1_048_576
        )
        isScanningDuplicates = false
    }

    func scanStartup() async {
        guard !isScanningStartup else { return }
        isScanningStartup = true
        startupItems = await StartupManager.scan()
        isScanningStartup = false
    }

    func scanSecurity() async {
        guard !isScanningSecurity else { return }
        isScanningSecurity = true
        let audit = await SecurityScanner.runFullAudit()
        securityChecks = audit.checks
        chromeExtensions = audit.chromeExtensions
        securityDiff = audit.diff
        isScanningSecurity = false
    }

    func toggleTrustedChromeExtension(_ ext: ChromeExtensionInfo) async {
        let nextTrusted = !ext.isTrusted
        await SecurityAuditStore.shared.setTrusted(nextTrusted, extensionID: ext.extensionID)
        for idx in chromeExtensions.indices where chromeExtensions[idx].extensionID == ext.extensionID {
            chromeExtensions[idx].isTrusted = nextTrusted
        }
        showToast(nextTrusted ? L("«\(ext.name)» — доверенное", "“\(ext.name)” is trusted") : L("«\(ext.name)» больше не доверенное", "“\(ext.name)” is no longer trusted"))
    }

    func scanUpdates() async {
        guard !isScanningUpdates else { return }
        isScanningUpdates = true
        updatesReport = await UpdatesScanner.scanAll()
        isScanningUpdates = false
    }

    func saveCurrentSpaceSnapshot() async {
        guard let root = spaceMapRoot else { return }
        _ = await SnapshotAndHistoryStore.shared.saveSnapshot(from: root)
        diskSnapshots = await SnapshotAndHistoryStore.shared.loadSnapshots()
        showToast(L("Снимок диска сохранён (\(ByteFormatter.string(root.size)))", "Disk snapshot saved (\(ByteFormatter.string(root.size)))"))
    }

    func recordHistory(title: String, policy: DeletionPolicy, count: Int, freed: Int64, paths: [String]) async {
        guard count > 0 else { return }
        let rec = CleanupHistoryRecord(
            actionTitle: title,
            policy: policy,
            itemCount: count,
            freedBytes: freed,
            samplePaths: paths
        )
        await SnapshotAndHistoryStore.shared.appendHistory(rec)
        cleanupHistory = await SnapshotAndHistoryStore.shared.loadHistory()
    }

    func askAIToExplain(path: String, size: Int64) {
        selectedSection = .aiAssistant
        aiQuestion = L("Что лежит в \(path) (\(ByteFormatter.string(size))), можно ли это удалить и на что это повлияет?", "What is in \(path) (\(ByteFormatter.string(size))), can it be deleted and what would that affect?")
        Task {
            await runAIAnalysis()
        }
    }

    // MARK: - Cleanup Actions

    func executeSelectedCleanup() async {
        let result = await clean(cleanupCategories, historyTitle: L("Очистка выбранных категорий", "Cleanup of selected categories"))
        if result.failures.isEmpty {
            showToast(L("Освобождено \(ByteFormatter.string(result.freedBytes)), объектов: \(result.succeededCount)", "Freed \(ByteFormatter.string(result.freedBytes)), items: \(result.succeededCount)"))
        } else {
            showToast(L("Освобождено \(ByteFormatter.string(result.freedBytes)), ошибок: \(result.failures.count)", "Freed \(ByteFormatter.string(result.freedBytes)), errors: \(result.failures.count)"), isError: true)
        }
    }

    func executeSafeQuickClean() async {
        let result = await clean(cleanupCategories.filter { $0.risk == .safe }, historyTitle: L("Быстрая очистка кэшей", "Quick cache cleanup"))
        if result.failures.isEmpty {
            showToast(L("Освобождено \(ByteFormatter.string(result.freedBytes)), объектов: \(result.succeededCount)", "Freed \(ByteFormatter.string(result.freedBytes)), items: \(result.succeededCount)"))
        } else {
            showToast(L("Освобождено \(ByteFormatter.string(result.freedBytes)), пропущено: \(result.failures.count)", "Freed \(ByteFormatter.string(result.freedBytes)), skipped: \(result.failures.count)"), isError: result.succeededCount == 0)
        }
    }

    /// Deletes the selected category entries, writes the log and rescans.
    private func clean(_ categories: [CleanupCategory], historyTitle: String) async -> DeletionResult {
        var freed: Int64 = 0
        var count = 0
        var failures: [String] = []
        var paths: [String] = []

        for category in categories {
            let selected = category.entries.filter(\.isSelected).map { ($0.path, $0.size) }
            guard !selected.isEmpty else { continue }
            let result = await SafetyGuard.delete(paths: selected, policy: category.policy)
            freed += result.freedBytes
            count += result.succeededCount
            failures.append(contentsOf: result.failures)
            paths.append(contentsOf: selected.map(\.0))
        }

        await recordHistory(title: historyTitle, policy: .permanent, count: count, freed: freed, paths: paths)
        refreshDiskAndPermissions()
        await scanCleanup()
        return DeletionResult(freedBytes: freed, succeededCount: count, failures: failures)
    }

    func trashSelectedLeftovers() async {
        let selected = leftovers.filter(\.isSelected).map { ($0.path, $0.size) }
        guard !selected.isEmpty else { return }
        let res = await SafetyGuard.delete(paths: selected, policy: .trash)
        refreshDiskAndPermissions()
        await scanLeftovers()
        showToast(L("Перенесено в Корзину: \(res.succeededCount) (\(ByteFormatter.string(res.freedBytes)))", "Moved to Trash: \(res.succeededCount) (\(ByteFormatter.string(res.freedBytes)))"))
    }

    func keepLeftoverForever(_ item: LeftoverItem) async {
        await KeepListStore.shared.add(item.path)
        leftovers.removeAll { $0.id == item.id }
        showToast(L("«\(item.appName)» больше не будет показываться", "“\(item.appName)” will no longer be shown"))
    }

    func setAppAndRelatedSelected(appID: String, selected: Bool) {
        guard let idx = installedApps.firstIndex(where: { $0.id == appID }) else { return }
        installedApps[idx].setSelectedWithData(selected)
    }

    func setOnlyAppBundleSelected(appID: String, selected: Bool) {
        guard let idx = installedApps.firstIndex(where: { $0.id == appID }) else { return }
        installedApps[idx].isAppSelected = selected
    }

    func setRelatedFileSelected(appID: String, relatedID: UUID, selected: Bool) {
        guard let idx = installedApps.firstIndex(where: { $0.id == appID }),
              let rIdx = installedApps[idx].relatedFiles.firstIndex(where: { $0.id == relatedID }) else { return }
        installedApps[idx].relatedFiles[rIdx].isSelected = selected
    }

    func markAppStopped(appID: String) {
        guard let idx = installedApps.firstIndex(where: { $0.id == appID }) else { return }
        installedApps[idx].isRunning = false
    }

    func executeSelectedAppsUninstall() async {
        var targets: [(String, Int64)] = []
        for app in installedApps {
            if app.isAppSelected {
                targets.append((app.path, app.size))
            }
            for rel in app.relatedFiles where rel.isSelected {
                targets.append((rel.path, rel.size))
            }
        }
        guard !targets.isEmpty else { return }
        // delete runs off the main thread: Finder may wait a long time for a password
        let res = await SafetyGuard.delete(paths: targets, policy: .trash)
        await recordHistory(title: L("Удаление приложений", "App uninstall"), policy: .trash, count: res.succeededCount, freed: res.freedBytes, paths: targets.map(\.0))
        refreshDiskAndPermissions()
        await scanApplications()
        if let reason = res.failures.first {
            let more = res.failures.count > 1 ? L(" (и ещё ошибок: \(res.failures.count - 1))", " (and more errors: \(res.failures.count - 1))") : ""
            showToast(reason + more, isError: true)
        } else {
            showToast(L("Перенесено в Корзину: \(res.succeededCount) (\(ByteFormatter.string(res.freedBytes)))", "Moved to Trash: \(res.succeededCount) (\(ByteFormatter.string(res.freedBytes)))"))
        }
    }

    func loadOptimizerTweaks() async {
        guard !isLoadingOptimizer else { return }
        isLoadingOptimizer = true
        optimizerTweaks = await SystemOptimizer.loadAllStates()
        isLoadingOptimizer = false
    }

    func applyOptimizerChanges() async {
        guard !isApplyingOptimizer else { return }
        isApplyingOptimizer = true
        let res = await SystemOptimizer.apply(changes: optimizerTweaks)
        switch res {
        case .success(let count):
            optimizerTweaks = await SystemOptimizer.loadAllStates()
            showToast(L("Применено настроек: \(count)", "Settings applied: \(count)"))
        case .failure(let err):
            showToast(err.localizedDescription, isError: true)
        }
        isApplyingOptimizer = false
    }

    func scanPrivacy() async {
        guard !isScanningPrivacy else { return }
        isScanningPrivacy = true
        privacyItems = await PrivacyScanner.scan()
        isScanningPrivacy = false
    }

    func executePrivacyClean() async {
        let selected = privacyItems.filter(\.isSelected)
        guard !selected.isEmpty else { return }
        let res = PrivacyScanner.clean(items: selected)
        await recordHistory(
            title: L("Очистка конфиденциальных данных", "Privacy data cleanup"),
            policy: selected.contains { $0.id == "system_zsh_history" || $0.id == "system_clipboard" } ? .permanent : .trash,
            count: res.cleanedCount,
            freed: res.freedBytes,
            paths: selected.compactMap(\.path)
        )
        await scanPrivacy()
        if res.errors.isEmpty {
            showToast(L("Очищено: \(res.cleanedCount)", "Cleared: \(res.cleanedCount)"))
        } else {
            showToast(L("Очищено \(res.cleanedCount), ошибок: \(res.errors.count)", "Cleared \(res.cleanedCount), errors: \(res.errors.count)"), isError: true)
        }
    }

    func trashSelectedLargeFiles() async {
        let selected = largeFiles.filter(\.isSelected).map { ($0.path, $0.size) }
        guard !selected.isEmpty else { return }
        let res = await SafetyGuard.delete(paths: selected, policy: .trash)
        refreshDiskAndPermissions()
        await scanLargeFiles()
        showToast(L("Перенесено в Корзину: \(res.succeededCount) (\(ByteFormatter.string(res.freedBytes)))", "Moved to Trash: \(res.succeededCount) (\(ByteFormatter.string(res.freedBytes)))"))
    }

    func trashSelectedDuplicates() async {
        var targets: [(String, Int64)] = []
        var skippedGroups = 0
        for group in duplicateGroups where group.files.contains(where: \.isSelectedForTrash) {
            let paths = group.pathsSafeToTrash
            if paths.isEmpty { skippedGroups += 1 }
            targets.append(contentsOf: paths.map { ($0, group.fileSize) })
        }
        guard !targets.isEmpty else {
            if skippedGroups > 0 {
                showToast(L("Ничего не удалено: оставьте хотя бы одну копию", "Nothing deleted: keep at least one copy"), isError: true)
            }
            return
        }
        let res = await SafetyGuard.delete(paths: targets, policy: .trash)
        refreshDiskAndPermissions()
        await scanDuplicates()
        let skipped = skippedGroups > 0 ? L(". Пропущено групп без оставшейся копии: \(skippedGroups)", ". Groups skipped with no copy left: \(skippedGroups)") : ""
        showToast(L("Перенесено в Корзину: \(res.succeededCount) (\(ByteFormatter.string(res.freedBytes)))\(skipped)", "Moved to Trash: \(res.succeededCount) (\(ByteFormatter.string(res.freedBytes)))\(skipped)"))
    }

    func toggleStartupItem(_ item: StartupItem, enabled: Bool) async {
        let result = await StartupManager.setEnabled(enabled, for: item)
        switch result {
        case .success:
            if let idx = startupItems.firstIndex(where: { $0.id == item.id }) {
                startupItems[idx].isEnabled = enabled
            }
            showToast(L("\(item.label): \(enabled ? "включено" : "отключено")", "\(item.label): \(enabled ? "enabled" : "disabled")"))
            Task { await scanStartup() }
        case .failure(let err):
            showToast(err.localizedDescription, isError: true)
        }
    }

    // MARK: - AI

    func runAIAnalysis() async {
        guard !isRunningAI else { return }
        guard UserDefaults.standard.bool(forKey: aiConsentKey) else {
            isAskingAIConsent = true
            return
        }
        isRunningAI = true
        aiError = nil

        if cleanupCategories.isEmpty {
            cleanupCategories = await CleanupScanner.scanAll(oldDownloadsDays: oldDownloadsDays)
        }
        if spaceMapRoot == nil {
            let root = await DiskScanner.scanSpaceMap(rootPath: SafetyGuard.homePath, maxDepth: 2)
            spaceMapRoot = root
            spaceMapStack = [root]
        }

        let snapshot = AIAssistantEngine.buildMetadataSnapshot(
            disk: diskUsage,
            categories: cleanupCategories,
            leftovers: leftovers,
            topFolders: spaceMapRoot?.children ?? [],
            largeFiles: largeFiles
        )

        let provider = selectedAIProvider
        let customPath = customCLIPath.isEmpty ? nil : customCLIPath
        let question = aiQuestion

        let result = await Task.detached(priority: .userInitiated) {
            await AIAssistantEngine.analyze(
                provider: provider,
                customBinaryPath: customPath,
                userQuestion: question,
                metadataSnapshot: snapshot
            )
        }.value

        switch result {
        case .success(let summary):
            aiSummaryText = summary.summaryText
            aiVerdicts = summary.verdicts
        case .failure(let err):
            aiError = err.localizedDescription
        }

        isRunningAI = false
    }

    private var aiConsentKey: String { "aiConsent.\(selectedAIProvider.binaryName)" }

    func allowAIAndRun() async {
        UserDefaults.standard.set(true, forKey: aiConsentKey)
        await runAIAnalysis()
    }

    func trashAIVerdictItem(_ item: AIVerdictItem) async {
        guard item.canTrash else { return }
        let res = await SafetyGuard.delete(paths: [(item.path, item.sizeBytes)], policy: .trash)
        if res.succeededCount > 0 {
            if let idx = aiVerdicts.firstIndex(where: { $0.id == item.id }) {
                aiVerdicts[idx].isHandled = true
            }
            refreshDiskAndPermissions()
            showToast(L("«\(item.title)» перенесено в Корзину", "“\(item.title)” moved to Trash"))
        } else {
            showToast(res.failures.first ?? L("Не удалось переместить в Корзину", "Couldn’t move to Trash"), isError: true)
        }
    }
}
