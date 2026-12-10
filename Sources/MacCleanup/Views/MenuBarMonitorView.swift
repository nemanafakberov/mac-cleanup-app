import AppKit
import Charts
import SwiftUI

struct MenuBarMonitorView: View {
    @Environment(AppState.self) private var state
    @State private var tab: MonitorTab = .overview

    private enum MonitorTab: String, CaseIterable, Identifiable {
        case overview = "Обзор"
        case cpu = "CPU"
        case gpu = "GPU"
        case memory = "Память"
        case disk = "Диск"
        case network = "Сеть"
        case power = "Питание"
        var id: String { rawValue }
    }

    private var m: LiveSystemMetrics { state.monitor.metrics }
    private var hw: HardwareInfo { state.monitor.hardware }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 2) {
                ForEach(MonitorTab.allCases) { t in
                    FilterChip(title: t.title, isActive: tab == t) {
                        tab = t
                    }
                    .lineLimit(1)
                    .fixedSize()
                }
            }
            .padding(.horizontal, 8)
            .padding(.top, 10)
            .padding(.bottom, 8)

            Divider().opacity(0.4)

            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    switch tab {
                    case .overview: overviewTab
                    case .cpu: cpuTab
                    case .gpu: gpuTab
                    case .memory: memoryTab
                    case .disk: diskTab
                    case .network: networkTab
                    case .power: powerTab
                    }
                }
                .padding(12)
            }
            .frame(height: 360)

            Divider().opacity(0.4)

            HStack {
                Button {
                    NSApplication.shared.activate(ignoringOtherApps: true)
                    state.selectedSection = .settings
                } label: {
                    Image(systemName: "gearshape")
                }
                .buttonStyle(.plain)
                .foregroundStyle(.secondary)

                Spacer()

                Button(L("Открыть MacCleanup", "Open MacCleanup")) {
                    NSApplication.shared.activate(ignoringOtherApps: true)
                }
                .buttonStyle(.plain)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.primary)

                Spacer()

                Button(L("Выйти", "Quit")) {
                    NSApplication.shared.terminate(nil)
                }
                .buttonStyle(.plain)
                .font(.caption)
                .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 9)
        }
        .frame(width: 386)
    }

    private var overviewTab: some View {
        VStack(spacing: 10) {
            HStack(spacing: 10) {
                miniCard {
                    HStack {
                        Text("CPU").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                        Spacer()
                        Text("\(Int(m.cpuPercent.rounded()))%").font(.headline.monospacedDigit())
                    }
                    sparkline(values: m.cpuHistory, color: .secondary)
                    HStack {
                        Text(hw.cpuBrand).font(.caption2).foregroundStyle(.secondary).lineLimit(1)
                        Spacer()
                        if let t = m.cpuTemperatureC {
                            Text("\(Int(t.rounded()))°C").font(.caption2.monospacedDigit()).foregroundStyle(.secondary)
                        }
                    }
                }

                miniCard {
                    HStack {
                        Text("GPU").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                        Spacer()
                        Text("\(Int(m.gpuPercent.rounded()))%").font(.headline.monospacedDigit())
                    }
                    sparkline(values: m.gpuHistory, color: .secondary)
                    Text(hw.gpuName).font(.caption2).foregroundStyle(.secondary).lineLimit(1)
                }
            }

            miniCard {
                HStack {
                    Text(L("Память", "Memory")).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                    Spacer()
                    Text("\(Int(m.memoryPercent.rounded()))%").font(.headline.monospacedDigit())
                }
                progressBar(m.memoryPercent / 100.0, color: m.memoryPercent > 80 ? AppTheme.amber : .secondary)
                HStack {
                    Text(String(format: L("%.1f ГБ / %.0f ГБ", "%.1f GB / %.0f GB"), m.memoryUsedGB, Double(hw.memoryBytes) / 1_073_741_824.0))
                        .font(.caption2.monospacedDigit()).foregroundStyle(.secondary)
                    Spacer()
                    if m.memoryPercent > 85 {
                        Text(L("Высокая нагрузка", "High load"))
                            .font(.caption2).foregroundStyle(AppTheme.amber)
                    }
                }
            }

            miniCard {
                HStack {
                    Text(L("Диск · Macintosh HD", "Disk · Macintosh HD")).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                    Spacer()
                    Text("\(Int(state.diskUsage.usedFraction * 100))%").font(.headline.monospacedDigit())
                }
                progressBar(state.diskUsage.usedFraction, color: .secondary)
                HStack {
                    Text(L("Свободно \(ByteFormatter.string(state.diskUsage.freeBytes)) / \(ByteFormatter.string(state.diskUsage.totalBytes))", "Free \(ByteFormatter.string(state.diskUsage.freeBytes)) / \(ByteFormatter.string(state.diskUsage.totalBytes))"))
                        .font(.caption2.monospacedDigit()).foregroundStyle(.secondary)
                    Spacer()
                }
            }

            miniCard {
                HStack {
                    Text(L("Сеть", "Network")).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                    Spacer()
                    Text("↑ \(RateFormatter.string(m.netUpBytesPerSec))  ↓ \(RateFormatter.string(m.netDownBytesPerSec))")
                        .font(.caption2.weight(.semibold).monospacedDigit())
                }
                sparkline(values: m.netDownHistory, color: .secondary)
            }
        }
    }

    private var cpuTab: some View {
        VStack(spacing: 10) {
            miniCard {
                HStack {
                    Text(L("Загрузка CPU", "CPU load")).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                    Spacer()
                    Text("\(Int(m.cpuPercent.rounded()))%").font(.title3.bold().monospacedDigit())
                }
                sparkline(values: m.cpuHistory, color: .secondary, height: 42)
                HStack {
                    Text(L("\(hw.cpuBrand) · \(hw.physicalCores) ядер", "\(hw.cpuBrand) · \(hw.physicalCores) cores")).font(.caption2).foregroundStyle(.secondary)
                    Spacer()
                    if let t = m.cpuTemperatureC {
                        Text(L("Темп: \(Int(t.rounded()))°C", "Temp: \(Int(t.rounded()))°C")).font(.caption2.weight(.semibold).monospacedDigit())
                    }
                }
            }

            miniCard {
                Text(L("Больше всего CPU", "Top CPU usage")).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                ForEach(m.topCPUProcesses) { p in
                    processRow(p, trailing: String(format: "%.1f%%", p.cpuPercent))
                }
            }
        }
    }

    private var gpuTab: some View {
        VStack(spacing: 10) {
            miniCard {
                HStack {
                    Text(L("Загрузка GPU", "GPU load")).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                    Spacer()
                    Text("\(Int(m.gpuPercent.rounded()))%").font(.title3.bold().monospacedDigit())
                }
                sparkline(values: m.gpuHistory, color: .secondary, height: 48)
                Text(hw.gpuName).font(.caption2).foregroundStyle(.secondary)
            }

            miniCard {
                rowKV("Renderer", "\(Int(m.gpuRendererPercent.rounded()))%")
                progressBar(m.gpuRendererPercent / 100.0, color: .secondary)
                rowKV("Tiler", "\(Int(m.gpuTilerPercent.rounded()))%")
                progressBar(m.gpuTilerPercent / 100.0, color: .secondary)
            }
        }
    }

    private var memoryTab: some View {
        VStack(spacing: 10) {
            miniCard {
                HStack {
                    Text(L("Оперативная память", "Memory")).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                    Spacer()
                    Text("\(Int(m.memoryPercent.rounded()))%").font(.title3.bold().monospacedDigit())
                }
                progressBar(m.memoryPercent / 100.0, color: m.memoryPercent > 80 ? AppTheme.amber : .secondary)
                Text(String(format: L("Занято %.1f ГБ из %.0f ГБ", "%.1f GB of %.0f GB used"), m.memoryUsedGB, Double(hw.memoryBytes) / 1_073_741_824.0))
                    .font(.caption2.monospacedDigit()).foregroundStyle(.secondary)
            }

            miniCard {
                Text(L("Больше всего памяти", "Top memory usage")).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                ForEach(m.topMemProcesses) { p in
                    processRow(p, trailing: ByteFormatter.string(p.memoryBytes))
                }
            }
        }
    }

    private var diskTab: some View {
        VStack(spacing: 10) {
            miniCard {
                HStack {
                    Text("Macintosh HD").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                    Spacer()
                    Text("\(Int(state.diskUsage.usedFraction * 100))%").font(.title3.bold().monospacedDigit())
                }
                progressBar(state.diskUsage.usedFraction, color: .secondary)
                rowKV(L("Свободно", "Free"), ByteFormatter.string(state.diskUsage.freeBytes))
                rowKV(L("Занято", "Used"), ByteFormatter.string(state.diskUsage.usedBytes))
                rowKV(L("Всего", "Total"), ByteFormatter.string(state.diskUsage.totalBytes))
            }

            miniCard {
                Text(L("Активность диска", "Disk activity")).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                rowKV(L("Чтение", "Read"), RateFormatter.string(m.diskReadBytesPerSec))
                rowKV(L("Запись", "Write"), RateFormatter.string(m.diskWriteBytesPerSec))
            }

            if m.smart.available {
                miniCard {
                    HStack {
                        Text(L("Состояние SSD (SMART)", "SSD health (SMART)")).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                        Spacer()
                        Text(m.smart.hasCriticalWarning ? L("Предупреждение", "Warning") : L("Исправен", "Healthy"))
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(m.smart.hasCriticalWarning ? AppTheme.red : AppTheme.green)
                    }
                    rowKV(L("Ресурс", "Life used"), "\(m.smart.healthPercent)%")
                    rowKV(L("Всего записано", "Total written"), String(format: L("%.1f ТБ", "%.1f TB"), m.smart.totalWrittenTB))
                    rowKV(L("Всего прочитано", "Total read"), String(format: L("%.1f ТБ", "%.1f TB"), m.smart.totalReadTB))
                    if let t = m.smart.temperatureC {
                        rowKV(L("Температура SSD", "SSD temperature"), "\(t) °C")
                    }
                    rowKV(L("Время работы", "Power-on time"), L("\(m.smart.powerOnHours) ч", "\(m.smart.powerOnHours) h"))
                    rowKV(L("Циклы питания", "Power cycles"), "\(m.smart.powerCycles)")
                    rowKV(L("Ошибки носителя", "Media errors"), "\(m.smart.mediaErrors)")
                }
            }
        }
    }

    private var networkTab: some View {
        VStack(spacing: 10) {
            miniCard {
                HStack {
                    VStack(alignment: .leading) {
                        Text(L("↓ Получение", "↓ Download")).font(.caption2).foregroundStyle(.secondary)
                        Text(RateFormatter.string(m.netDownBytesPerSec)).font(.headline.monospacedDigit())
                    }
                    Spacer()
                    VStack(alignment: .trailing) {
                        Text(L("↑ Отправка", "↑ Upload")).font(.caption2).foregroundStyle(.secondary)
                        Text(RateFormatter.string(m.netUpBytesPerSec)).font(.headline.monospacedDigit())
                    }
                }
                sparkline(values: m.netDownHistory, color: .secondary, height: 44)
            }

            miniCard {
                Text(L("За сеанс", "This session")).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                rowKV(L("Получено", "Received"), ByteFormatter.string(Int64(m.sessionNetDownBytes)))
                rowKV(L("Отправлено", "Sent"), ByteFormatter.string(Int64(m.sessionNetUpBytes)))
                rowKV(L("Локальный IPv4", "Local IPv4"), m.localIPv4)
            }
        }
    }

    private var powerTab: some View {
        let b = m.battery
        return VStack(spacing: 10) {
            miniCard {
                HStack(spacing: 10) {
                    Image(systemName: b.isCharging ? "battery.100.bolt" : (b.externalConnected ? "powerplug.fill" : "battery.75"))
                        .font(.title2)
                        .foregroundStyle(.secondary)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("\(b.percent)%")
                            .font(.title2.bold().monospacedDigit())
                        Text(b.isCharging ? L("Заряжается", "Charging") : (b.externalConnected ? L("От адаптера, не заряжается", "On adapter, not charging") : L("От аккумулятора", "On battery")))
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    if b.systemPowerW > 0 {
                        Text(String(format: "%.1f W", b.systemPowerW))
                            .font(.subheadline.weight(.semibold).monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                }
            }

            miniCard {
                Text(L("Аккумулятор", "Battery")).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                if let cond = b.officialCondition {
                    rowKV(L("Состояние", "Condition"), cond)
                }
                if let h = b.healthPercent {
                    rowKV(L("Максимальная ёмкость", "Maximum capacity"), "\(h)%")
                }
                rowKV(L("Циклы перезарядки", "Charge cycles"), "\(b.cycleCount)")
                if let t = b.temperatureC {
                    rowKV(L("Температура", "Temperature"), String(format: "%.1f °C", t))
                }
                rowKV(L("Напряжение", "Voltage"), String(format: "%.2f V", b.voltageV))
                rowKV(L("Ток", "Current"), "\(b.amperageMA) mA")
                if b.fullChargeCapacity > 0 && b.designCapacity > 0 {
                    rowKV(L("Ёмкость", "Capacity"), "\(b.fullChargeCapacity) / \(b.designCapacity) mAh")
                }
            }

            if b.externalConnected && b.adapterWatts > 0 {
                miniCard {
                    Text(L("Адаптер питания", "Power adapter")).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                    rowKV(L("Мощность адаптера", "Adapter wattage"), "\(b.adapterWatts) W")
                    if b.adapterVoltageV > 0 {
                        rowKV(L("Напряжение адаптера", "Adapter voltage"), "\(b.adapterVoltageV) V")
                    }
                }
            }
        }
    }

    // MARK: - Helpers

    private func miniCard<C: View>(@ViewBuilder content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            content()
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.07), lineWidth: 1)
        )
    }

    private func processRow(_ p: ProcessStat, trailing: String) -> some View {
        HStack(spacing: 8) {
            if let appPath = p.appBundlePath, FileManager.default.fileExists(atPath: appPath) {
                Image(nsImage: NSWorkspace.shared.icon(forFile: appPath))
                    .resizable()
                    .frame(width: 16, height: 16)
            } else {
                Image(systemName: "gearshape.2")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .frame(width: 16, height: 16)
            }

            Text(p.name)
                .font(.caption)
                .lineLimit(1)

            if p.processCount > 1 {
                Text("(\(p.processCount))")
                    .font(.caption2.monospacedDigit())
                    .foregroundStyle(.secondary)
            }

            Spacer()

            Text(trailing)
                .font(.caption.weight(.semibold).monospacedDigit())
        }
    }

    private func rowKV(_ k: String, _ v: String) -> some View {
        HStack {
            Text(k).font(.caption2).foregroundStyle(.secondary)
            Spacer()
            Text(v).font(.caption2.weight(.semibold).monospacedDigit())
        }
    }

    private func progressBar(_ fraction: Double, color: Color) -> some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(Color.primary.opacity(0.10))
                Capsule().fill(color)
                    .frame(width: max(4, geo.size.width * min(1, max(0, fraction))))
            }
        }
        .frame(height: 5)
    }

    private func sparkline(values: [Double], color: Color, height: CGFloat = 28) -> some View {
        let indexed = Array(values.enumerated())
        return Chart(indexed, id: \.offset) { idx, val in
            LineMark(
                x: .value("T", idx),
                y: .value("V", val)
            )
            .foregroundStyle(color)
            .interpolationMethod(.catmullRom)
            AreaMark(
                x: .value("T", idx),
                y: .value("V", val)
            )
            .foregroundStyle(color.opacity(0.16))
            .interpolationMethod(.catmullRom)
        }
        .chartXAxis(.hidden)
        .chartYAxis(.hidden)
        .frame(height: height)
    }
}
