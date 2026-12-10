import AppKit
import Charts
import SwiftUI

struct SmartScanView: View {
    @Environment(AppState.self) private var state
    @Environment(\.colorScheme) private var scheme
    @State private var chartRangeDays: Int = 30
    @State private var confirmQuickClean = false

    private var monitor: SystemMonitor { state.monitor }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                headerBar

                if !state.hasFullDiskAccess {
                    FullDiskAccessBanner()
                }

                HStack(alignment: .top, spacing: 16) {
                    cleanupHeroCard
                        .frame(maxWidth: .infinity)
                    storageHeroCard
                        .frame(maxWidth: .infinity)
                }

                HStack(alignment: .top, spacing: 16) {
                    livePulseCard
                        .frame(maxWidth: .infinity)
                    hardwareCard
                        .frame(width: 310)
                }

                cleanupHistoryChartCard
            }
            .padding(24)
        }
        .onAppear {
            state.refreshDiskAndPermissions()
        }
        .confirmationDialog(
            L("Очистить кэши и логи (\(ByteFormatter.string(state.safeReclaimableBytes)))?", "Clean caches and logs (\(ByteFormatter.string(state.safeReclaimableBytes)))?"),
            isPresented: $confirmQuickClean,
            titleVisibility: .visible
        ) {
            Button(L("Удалить навсегда", "Delete permanently"), role: .destructive) {
                Task { await state.executeSafeQuickClean() }
            }
            Button(L("Отмена", "Cancel"), role: .cancel) {}
        } message: {
            Text(L("Личные файлы, загрузки и Корзина не затрагиваются.", "Personal files, downloads and Trash are not affected."))
        }
    }

    private var headerBar: some View {
        ScreenHeader(.smartScan) {
            Button {
                state.selectedSection = .aiAssistant
            } label: {
                Label(L("ИИ-ассистент", "AI Assistant"), systemImage: "bubble.left")
            }

            Button {
                Task { await state.runSmartScan() }
            } label: {
                if state.isSmartScanning {
                    HStack(spacing: 6) {
                        ProgressView().controlSize(.small)
                        Text(L("Сканирование…", "Scanning…"))
                    }
                } else {
                    Label(L("Проверить Mac", "Scan Mac"), systemImage: "magnifyingglass")
                }
            }
            .buttonStyle(PrimaryButtonStyle())
            .disabled(state.isSmartScanning)
        }
    }

    // MARK: - Очистка

    private var cleanupHeroCard: some View {
        DashboardCard {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Text(L("Можно очистить", "Can be cleaned"))
                        .font(.headline)
                    Spacer()
                    if let last = state.lastSmartScanDate {
                        Text(last.formatted(date: .omitted, time: .shortened))
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                }

                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Text(state.cleanupCategories.isEmpty ? "—" : ByteFormatter.string(state.safeReclaimableBytes))
                        .font(.system(size: 34, weight: .bold, design: .rounded))
                        .monospacedDigit()

                    if state.reviewReclaimableBytes > 0 {
                        Text(L("+ \(ByteFormatter.string(state.reviewReclaimableBytes)) на проверку", "+ \(ByteFormatter.string(state.reviewReclaimableBytes)) to review"))
                            .font(.caption.weight(.medium))
                            .foregroundStyle(AppTheme.amber)
                    }
                }

                Text(L("Только кэши и логи.", "Caches and logs only."))
                    .font(.caption)
                    .foregroundStyle(.secondary)

                HStack(spacing: 10) {
                    if state.safeReclaimableBytes > 0 {
                        Button(L("Очистить", "Clean")) {
                            confirmQuickClean = true
                        }
                        .buttonStyle(PrimaryButtonStyle())

                        Button(L("Выбрать вручную", "Choose manually")) {
                            state.selectedSection = .cleanup
                        }
                    } else {
                        Button(L("Проверить", "Check")) {
                            Task { await state.runSmartScan() }
                        }
                        .disabled(state.isSmartScanning)
                    }
                }
                .padding(.top, 2)
            }
        }
    }

    // MARK: - Диск

    private var storageHeroCard: some View {
        DashboardCard {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Text("Macintosh HD")
                        .font(.headline)
                    Spacer()
                    BadgePill(text: L("\(Int(state.diskUsage.usedFraction * 100))% занято", "\(Int(state.diskUsage.usedFraction * 100))% used"), color: diskColor)
                }

                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(ByteFormatter.string(state.diskUsage.freeBytes))
                        .font(.system(size: 34, weight: .bold, design: .rounded))
                        .monospacedDigit()
                    Text(L("свободно", "free"))
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }

                VStack(spacing: 6) {
                    GeometryReader { geo in
                        ZStack(alignment: .leading) {
                            Capsule().fill(.primary.opacity(0.10))
                            Capsule()
                                .fill(diskColor)
                                .frame(width: max(10, geo.size.width * state.diskUsage.usedFraction))
                        }
                    }
                    .frame(height: 9)

                    HStack {
                        Text(L("Занято \(ByteFormatter.string(state.diskUsage.usedBytes))", "Used \(ByteFormatter.string(state.diskUsage.usedBytes))"))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Spacer()
                        Text(L("Всего \(ByteFormatter.string(state.diskUsage.totalBytes))", "Total \(ByteFormatter.string(state.diskUsage.totalBytes))"))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }

                HStack(spacing: 12) {
                    Button(L("Карта диска", "Disk Map")) {
                        state.selectedSection = .spaceMap
                    }

                    Button(L("Остатки программ: \(state.leftovers.count)", "App leftovers: \(state.leftovers.count)")) {
                        state.selectedSection = .leftovers
                    }
                }
                .padding(.top, 2)
            }
        }
    }

    private var diskColor: Color {
        let f = state.diskUsage.usedFraction
        if f > 0.88 { return AppTheme.red }
        if f > 0.75 { return AppTheme.amber }
        return AppTheme.brand(scheme)
    }

    // MARK: - Нагрузка

    private var livePulseCard: some View {
        let m = monitor.metrics
        return DashboardCard {
            VStack(alignment: .leading, spacing: 16) {
                Text(L("Нагрузка", "Load"))
                    .font(.headline)

                HStack(spacing: 16) {
                    ringGauge(
                        title: "CPU",
                        valueText: "\(Int(m.cpuPercent.rounded()))%",
                        fraction: m.cpuPercent / 100.0,
                        color: gaugeColor(m.cpuPercent)
                    )
                    ringGauge(
                        title: L("Память", "Memory"),
                        valueText: "\(Int(m.memoryPercent.rounded()))%",
                        fraction: m.memoryPercent / 100.0,
                        color: gaugeColor(m.memoryPercent)
                    )
                    ringGauge(
                        title: "GPU",
                        valueText: "\(Int(m.gpuPercent.rounded()))%",
                        fraction: m.gpuPercent / 100.0,
                        color: gaugeColor(m.gpuPercent)
                    )
                    if let tempC = m.cpuTemperatureC {
                        ringGauge(
                            title: L("Темп. CPU", "CPU temp"),
                            valueText: "\(Int(tempC.rounded()))°",
                            fraction: min(1, max(0, (tempC - 25.0) / 75.0)),
                            color: tempColor(tempC)
                        )
                    } else {
                        ringGauge(
                            title: L("Нагрев", "Thermal"),
                            valueText: m.thermalLabel,
                            fraction: m.thermalIsElevated ? 0.85 : 0.35,
                            color: m.thermalIsElevated ? AppTheme.red : AppTheme.brand(scheme)
                        )
                    }
                }

                Divider().opacity(0.35)

                HStack(spacing: 18) {
                    ioPill(
                        icon: "wifi",
                        title: L("Сеть", "Network"),
                        leftLabel: "↑",
                        leftValue: RateFormatter.string(m.netUpBytesPerSec),
                        rightLabel: "↓",
                        rightValue: RateFormatter.string(m.netDownBytesPerSec)
                    )

                    ioPill(
                        icon: "internaldrive",
                        title: L("Диск", "Disk"),
                        leftLabel: L("Чт", "R"),
                        leftValue: RateFormatter.string(m.diskReadBytesPerSec),
                        rightLabel: L("Зап", "W"),
                        rightValue: RateFormatter.string(m.diskWriteBytesPerSec)
                    )
                }
            }
        }
    }

    private func ringGauge(title: String, valueText: String, fraction: Double, color: Color) -> some View {
        VStack(spacing: 8) {
            ZStack {
                Circle()
                    .stroke(Color.primary.opacity(0.09), lineWidth: 6)
                Circle()
                    .trim(from: 0, to: min(1, max(0.04, fraction)))
                    .stroke(color, style: StrokeStyle(lineWidth: 6, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .animation(.easeInOut(duration: 0.4), value: fraction)
                Text(valueText)
                    .font(.system(size: 14, weight: .bold, design: .rounded))
                    .monospacedDigit()
            }
            .frame(width: 64, height: 64)

            Text(title)
                .font(.caption.weight(.medium))
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
    }

    private func ioPill(icon: String, title: String, leftLabel: String, leftValue: String, rightLabel: String, rightValue: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: icon)
                .font(.caption)
                .foregroundStyle(.secondary)
                .frame(width: 18)
            Text(title)
                .font(.caption.weight(.medium))
                .foregroundStyle(.secondary)
            Spacer()
            HStack(spacing: 10) {
                Text("\(leftLabel) \(leftValue)")
                    .font(.caption.monospacedDigit().weight(.medium))
                Text("\(rightLabel) \(rightValue)")
                    .font(.caption.monospacedDigit().weight(.medium))
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .frame(maxWidth: .infinity)
        .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
    }

    private func gaugeColor(_ percent: Double) -> Color {
        if percent >= 85 { return AppTheme.red }
        if percent >= 65 { return AppTheme.amber }
        return AppTheme.brand(scheme)
    }

    private func tempColor(_ celsius: Double) -> Color {
        if celsius >= 82 { return AppTheme.red }
        if celsius >= 68 { return AppTheme.amber }
        return AppTheme.brand(scheme)
    }

    // MARK: - Оборудование

    private var hardwareCard: some View {
        let hw = monitor.hardware
        return DashboardCard {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text(L("Ваш Mac", "Your Mac"))
                        .font(.headline)
                    Spacer()
                    Button {
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString(hw.summaryForClipboard, forType: .string)
                        state.showToast(L("Характеристики скопированы", "Specs copied"))
                    } label: {
                        Image(systemName: "doc.on.doc")
                            .font(.caption)
                    }
                    .buttonStyle(.borderless)
                    .help(L("Скопировать характеристики", "Copy specs"))
                }

                VStack(spacing: 9) {
                    specRow(L("Модель", "Model"), hw.modelDisplayName)
                    specRow(L("Чип", "Chip"), L("\(hw.cpuBrand) (\(hw.physicalCores) ядер)", "\(hw.cpuBrand) (\(hw.physicalCores) cores)"))
                    specRow(L("Память", "Memory"), String(format: L("%.0f ГБ", "%.0f GB"), Double(hw.memoryBytes) / 1_073_741_824.0))
                    specRow(L("Графика", "Graphics"), hw.gpuName)
                    specRow(L("Система", "System"), "\(hw.osVersion) · \(hw.architecture)")
                }
            }
        }
    }

    private func specRow(_ label: String, _ value: String) -> some View {
        HStack(spacing: 8) {
            Text(label)
                .font(.caption)
                .foregroundStyle(.secondary)
                .frame(width: 64, alignment: .leading)
            Text(value)
                .font(.caption.weight(.medium))
                .lineLimit(1)
                .truncationMode(.tail)
            Spacer()
        }
    }

    // MARK: - История

    private struct DailyCleanupBar: Identifiable {
        let id: Date
        let date: Date
        let megabytes: Double
    }

    private var chartData: [DailyCleanupBar] {
        let cal = Calendar.current
        let today = cal.startOfDay(for: Date())
        let cutoff = cal.date(byAdding: .day, value: -(chartRangeDays - 1), to: today) ?? today

        var buckets: [Date: Int64] = [:]
        for offset in 0..<chartRangeDays {
            if let d = cal.date(byAdding: .day, value: offset, to: cutoff) {
                buckets[d] = 0
            }
        }

        for rec in state.cleanupHistory where rec.date >= cutoff {
            let day = cal.startOfDay(for: rec.date)
            buckets[day, default: 0] += rec.freedBytes
        }

        return buckets.keys.sorted().map { day in
            DailyCleanupBar(
                id: day,
                date: day,
                megabytes: Double(buckets[day] ?? 0) / 1_048_576.0
            )
        }
    }

    private var rangeFreedTotal: Int64 {
        let cutoff = Calendar.current.date(byAdding: .day, value: -chartRangeDays, to: Date()) ?? Date()
        return state.cleanupHistory
            .filter { $0.date >= cutoff }
            .reduce(0) { $0 + $1.freedBytes }
    }

    private var rangeCleanupCount: Int {
        let cutoff = Calendar.current.date(byAdding: .day, value: -chartRangeDays, to: Date()) ?? Date()
        return state.cleanupHistory.filter { $0.date >= cutoff }.count
    }

    private var cleanupHistoryChartCard: some View {
        DashboardCard {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(L("История очисток", "Cleanup history"))
                            .font(.headline)
                        Text(L("Освобождено \(ByteFormatter.string(rangeFreedTotal)), очисток: \(rangeCleanupCount)", "Freed \(ByteFormatter.string(rangeFreedTotal)), cleanups: \(rangeCleanupCount)"))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }

                    Spacer()

                    HStack(spacing: 4) {
                        rangePill(L("7 дней", "7 days"), days: 7)
                        rangePill(L("30 дней", "30 days"), days: 30)
                        rangePill(L("90 дней", "90 days"), days: 90)
                    }

                    Button(L("Журнал", "Log")) {
                        state.showHistorySheet = true
                    }
                    .controlSize(.small)
                    .padding(.leading, 8)
                }

                Chart(chartData) { point in
                    BarMark(
                        x: .value(L("День", "Day"), point.date, unit: .day),
                        y: .value(L("МБ", "MB"), point.megabytes)
                    )
                    .foregroundStyle(AppTheme.brand(scheme).opacity(0.7))
                    .cornerRadius(4)
                }
                .chartYAxis {
                    AxisMarks(position: .leading) { val in
                        AxisGridLine().foregroundStyle(.primary.opacity(0.08))
                        AxisValueLabel {
                            if let mb = val.as(Double.self) {
                                Text(ByteFormatter.string(Int64(mb * 1_048_576)))
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                }
                .chartXAxis {
                    AxisMarks(values: .automatic(desiredCount: 5)) { _ in
                        AxisValueLabel(format: .dateTime.month(.abbreviated).day())
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                }
                .frame(height: 135)
            }
        }
    }

    private func rangePill(_ title: String, days: Int) -> some View {
        FilterChip(title: title, isActive: chartRangeDays == days) {
            chartRangeDays = days
        }
    }
}
