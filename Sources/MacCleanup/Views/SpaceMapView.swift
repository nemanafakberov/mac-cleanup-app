import SwiftUI

struct SpaceMapView: View {
    @Environment(AppState.self) private var state
    @State private var selectedTab: Int = 0 // 0 is the map, 1 is snapshot comparison
    @State private var hoveredNode: DiskNode?
    @State private var olderSnapID: UUID?
    @State private var newerSnapID: UUID?
    @State private var otherUsage: [OtherUsageItem]?
    @State private var isMeasuringOther = false
    @State private var pendingItem: OtherUsageItem?
    @State private var runningItemID: String?

    private var currentNode: DiskNode? {
        state.spaceMapStack.last ?? state.spaceMapRoot
    }

    var body: some View {
        VStack(spacing: 0) {
            ScreenHeader(.spaceMap) {
                Picker("", selection: $selectedTab) {
                    Text(L("Папки", "Folders")).tag(0)
                    Text(L("Вне приложений", "Outside apps")).tag(2)
                    Text(L("Изменения (\(state.diskSnapshots.count))", "Changes (\(state.diskSnapshots.count))")).tag(1)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(width: 320)

                if state.spaceMapRoot != nil {
                    Button {
                        Task { await state.saveCurrentSpaceSnapshot() }
                    } label: {
                        Label(L("Снимок", "Snapshot"), systemImage: "camera")
                    }
                    .help(L("Сохранить размеры папок, чтобы сравнить позже", "Save folder sizes to compare later"))
                }

                Button {
                    if selectedTab == 2 {
                        measureOtherUsage()
                    } else {
                        Task { await state.scanSpaceMap() }
                    }
                } label: {
                    Label(L("Сканировать", "Scan"), systemImage: "arrow.clockwise")
                }
                .buttonStyle(PrimaryButtonStyle())
                .disabled(selectedTab == 2 ? isMeasuringOther : state.isScanningSpaceMap)
            }
            .headerInsets()

            Divider()

            if selectedTab == 0 {
                treemapTab
            } else if selectedTab == 2 {
                otherUsageTab
            } else {
                snapshotsDiffTab
            }
        }
    }

    @ViewBuilder
    private var treemapTab: some View {
        if let current = currentNode {
            VStack(spacing: 0) {
                HStack(spacing: 6) {
                    ForEach(Array(state.spaceMapStack.enumerated()), id: \.offset) { idx, node in
                        if idx > 0 {
                            Image(systemName: "chevron.right")
                                .font(.caption2)
                                .foregroundStyle(.tertiary)
                        }
                        Button(node.name) {
                            state.spaceMapStack = Array(state.spaceMapStack.prefix(idx + 1))
                        }
                        .buttonStyle(.borderless)
                        .font(.subheadline.weight(idx == state.spaceMapStack.count - 1 ? .semibold : .regular))
                    }
                    Spacer()
                    Text(L("Всего: \(sizeLabel(current.size, isAccessDenied: current.isAccessDenied))", "Total: \(sizeLabel(current.size, isAccessDenied: current.isAccessDenied))"))
                        .font(.subheadline.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
                .padding(.horizontal, 24)
                .padding(.vertical, 10)
                .background(Color.primary.opacity(0.05))

                VSplitView {
                    GeometryReader { geo in
                        let rects = TreemapLayout.compute(
                            nodes: Array(current.children.prefix(24)),
                            in: CGRect(origin: .zero, size: geo.size)
                        )
                        ZStack(alignment: .topLeading) {
                            ForEach(rects) { tile in
                                treemapTile(tile)
                            }
                        }
                    }
                    .frame(minHeight: 260)
                    .padding(16)

                    List(current.children) { child in
                        HStack(spacing: 10) {
                            Image(systemName: child.isDirectory ? "folder.fill" : "doc.fill")
                                .foregroundStyle(child.isLikelyCache ? AppTheme.amber : .secondary)

                            VStack(alignment: .leading, spacing: 2) {
                                HStack(spacing: 6) {
                                    Text(child.name)
                                        .font(.subheadline.weight(.medium))
                                    if child.isLikelyCache {
                                        BadgePill(text: L("Возможно, кэш", "Possibly cache"), color: AppTheme.amber)
                                    }
                                }
                                Text(child.path)
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                                    .truncationMode(.middle)
                            }

                            Spacer()

                            if child.isDirectory {
                                Button(L("Открыть", "Open")) {
                                    Task { await state.drillIntoSpaceMap(node: child) }
                                }
                                .controlSize(.small)
                            }

                            ExplainButton(path: child.path, size: child.size)
                            RevealButton(path: child.path)

                            Text(sizeLabel(child.size, isAccessDenied: child.isAccessDenied))
                                .font(.subheadline.monospacedDigit())
                                .frame(width: 96, alignment: .trailing)
                        }
                    }
                    .listStyle(.inset)
                }
            }
        } else {
            EmptyScanView(
                icon: "chart.pie",
                title: L("Карта диска ещё не построена", "No disk map yet"),
                message: L("Чем больше плитка, тем больше места занимает папка. Жёлтым отмечены вероятные кэши.", "The bigger the tile, the more space the folder takes. Likely caches are marked yellow."),
                actionTitle: L("Построить", "Build"),
                isLoading: state.isScanningSpaceMap
            ) {
                Task { await state.scanSpaceMap() }
            }
        }
    }

    private func treemapTile(_ tile: TreemapTile) -> some View {
        let isHovered = hoveredNode?.id == tile.node.id
        let baseColor: Color = tile.node.isLikelyCache ? AppTheme.amber : .primary
        let fillOpacity: Double = isHovered ? 0.22 : 0.10

        return ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(baseColor.opacity(fillOpacity))
                .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .strokeBorder(tile.node.isLikelyCache ? AppTheme.amber.opacity(0.8) : Color.primary.opacity(0.14), lineWidth: 1)
                )

            if tile.rect.width > 70 && tile.rect.height > 38 {
                VStack(alignment: .leading, spacing: 2) {
                    Text(tile.node.name)
                        .font(.caption.weight(.semibold))
                        .lineLimit(1)
                    Text(ByteFormatter.string(tile.node.size))
                        .font(.caption2.monospacedDigit())
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                .padding(8)
            }
        }
        .frame(width: max(0, tile.rect.width - 4), height: max(0, tile.rect.height - 4))
        .offset(x: tile.rect.minX + 2, y: tile.rect.minY + 2)
        .onHover { hovering in
            hoveredNode = hovering ? tile.node : nil
        }
        .onTapGesture {
            if tile.node.isDirectory {
                Task { await state.drillIntoSpaceMap(node: tile.node) }
            } else {
                SafetyGuard.revealInFinder(tile.node.path)
            }
        }
        .help("\(tile.node.path) — \(ByteFormatter.string(tile.node.size))")
    }

    private func measureOtherUsage() {
        isMeasuringOther = true
        Task {
            otherUsage = await DiskScanner.scanOtherUsage()
            isMeasuringOther = false
        }
    }

    private func buttonTitle(_ action: OtherUsageAction) -> String {
        switch action {
        case .trashSpotlightIndex: return L("В Корзину", "Move to Trash")
        case .brewCleanup: return L("Очистить", "Clean up")
        case .deleteSimulatorRuntimes: return L("Удалить все", "Delete all")
        case .openXcode: return L("Открыть Xcode", "Open Xcode")
        }
    }

    private func warning(_ action: OtherUsageAction) -> String {
        switch action {
        case .trashSpotlightIndex:
            return L("После этого перезагрузите Mac. Пока индекс строится заново, поиск может находить не всё. Место освободится после очистки Корзины.", "Restart your Mac afterwards. Search may miss results while the index is rebuilt. Space is freed once you empty the Trash.")
        case .brewCleanup:
            return L("Будет выполнена команда brew cleanup. Отменить её нельзя.", "Runs brew cleanup. This can’t be undone.")
        case .deleteSimulatorRuntimes:
            return L("Будут удалены все системы симуляторов, запущенные симуляторы закроются. Чтобы пользоваться ими снова, придётся скачать их в Xcode.", "Deletes every simulator runtime and shuts down running simulators. You will have to download them again in Xcode.")
        case .openXcode:
            return ""
        }
    }

    private func run(_ item: OtherUsageItem) {
        guard let action = item.action, runningItemID == nil else { return }
        runningItemID = item.id
        Task {
            let failure = await DiskScanner.perform(action, on: item)
            runningItemID = nil
            if let failure {
                state.showToast(failure, isError: true)
            } else if action != .openXcode {
                state.showToast(L("Готово: \(item.title)", "Done: \(item.title)"))
                measureOtherUsage()
            }
        }
    }

    @ViewBuilder
    private var otherUsageTab: some View {
        if let items = otherUsage {
            List(items) { item in
                HStack(spacing: 10) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(item.title).font(.subheadline.weight(.medium))
                        Text(item.hint).font(.caption).foregroundStyle(.secondary)
                        Text(item.path).font(.caption2).foregroundStyle(.tertiary).lineLimit(1).truncationMode(.middle)
                    }
                    Spacer()
                    if runningItemID == item.id {
                        ProgressView().controlSize(.small)
                    } else if let action = item.action {
                        Button(buttonTitle(action)) {
                            if action == .openXcode {
                                run(item)
                            } else {
                                pendingItem = item
                            }
                        }
                        .controlSize(.small)
                        .disabled(runningItemID != nil)
                    }
                    RevealButton(path: item.path)
                    Text(sizeLabel(item.size, isAccessDenied: item.isAccessDenied))
                        .font(.subheadline.monospacedDigit())
                        .frame(width: 96, alignment: .trailing)
                }
            }
            .listStyle(.inset)
            .confirmationDialog(
                pendingItem.map { "\($0.title): \(sizeLabel($0.size, isAccessDenied: $0.isAccessDenied))" } ?? "",
                isPresented: Binding(get: { pendingItem != nil }, set: { if !$0 { pendingItem = nil } }),
                titleVisibility: .visible,
                presenting: pendingItem
            ) { item in
                Button(item.action.map(buttonTitle) ?? "", role: .destructive) { run(item) }
                Button(L("Отмена", "Cancel"), role: .cancel) {}
            } message: { item in
                Text(item.action.map(warning) ?? "")
            }
        } else {
            EmptyScanView(
                icon: "tray.full",
                title: L("Что занимает место кроме приложений", "What takes space besides apps"),
                message: L("Homebrew, симуляторы, кэши инструментов и проекты.", "Homebrew, simulators, tool caches and projects."),
                actionTitle: L("Посчитать", "Measure"),
                isLoading: isMeasuringOther
            ) {
                measureOtherUsage()
            }
        }
    }

    @ViewBuilder
    private var snapshotsDiffTab: some View {
        if state.diskSnapshots.count < 2 {
            EmptyScanView(
                icon: "clock.arrow.2.circlepath",
                title: L("Нужно два снимка", "Two snapshots needed"),
                message: L("Сохраните снимок сейчас и ещё один позже, чтобы увидеть, какие папки выросли.", "Save a snapshot now and another later to see which folders grew."),
                actionTitle: L("Сохранить снимок", "Save snapshot"),
                isLoading: state.isScanningSpaceMap
            ) {
                Task {
                    if state.spaceMapRoot == nil {
                        await state.scanSpaceMap()
                    }
                    await state.saveCurrentSpaceSnapshot()
                }
            }
        } else {
            let newer = state.diskSnapshots.first { $0.id == newerSnapID } ?? state.diskSnapshots[0]
            let older = state.diskSnapshots.first { $0.id == olderSnapID } ?? state.diskSnapshots[1]
            let diffs = SnapshotAndHistoryStore.diff(older: older, newer: newer)

            VStack(spacing: 0) {
                HStack(spacing: 16) {
                    Picker(L("Было:", "Before:"), selection: Binding(
                        get: { older.id },
                        set: { olderSnapID = $0 }
                    )) {
                        ForEach(state.diskSnapshots) { snap in
                            Text("\(snap.date.formatted(date: .abbreviated, time: .shortened)) (\(ByteFormatter.string(snap.totalBytes)))")
                                .tag(snap.id)
                        }
                    }

                    Picker(L("Стало:", "After:"), selection: Binding(
                        get: { newer.id },
                        set: { newerSnapID = $0 }
                    )) {
                        ForEach(state.diskSnapshots) { snap in
                            Text("\(snap.date.formatted(date: .abbreviated, time: .shortened)) (\(ByteFormatter.string(snap.totalBytes)))")
                                .tag(snap.id)
                        }
                    }

                    Spacer()

                    let totalDelta = newer.totalBytes - older.totalBytes
                    BadgePill(
                        text: (totalDelta >= 0 ? "+" : "−") + ByteFormatter.string(abs(totalDelta)),
                        color: totalDelta > 0 ? AppTheme.amber : AppTheme.green
                    )
                }
                .padding(.horizontal, 24)
                .padding(.vertical, 12)

                Divider()

                if diffs.isEmpty {
                    Text(L("Нет изменений больше 1 МБ.", "No changes over 1 MB."))
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    List(diffs) { item in
                        HStack(spacing: 10) {
                            BadgePill(
                                text: item.kind.title,
                                color: item.deltaBytes > 0 ? AppTheme.amber : AppTheme.green
                            )
                            VStack(alignment: .leading, spacing: 2) {
                                Text(item.name).font(.subheadline.weight(.medium))
                                Text(item.path).font(.caption2).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
                            }
                            Spacer()
                            RevealButton(path: item.path)

                            Text((item.deltaBytes >= 0 ? "+" : "−") + ByteFormatter.string(abs(item.deltaBytes)))
                                .font(.subheadline.weight(.semibold).monospacedDigit())
                                .foregroundStyle(item.deltaBytes > 0 ? AppTheme.amber : AppTheme.green)
                                .frame(width: 92, alignment: .trailing)
                        }
                    }
                    .listStyle(.inset)
                }
            }
        }
    }
}

// MARK: - Treemap Layout

struct TreemapTile: Identifiable {
    let id: String
    let node: DiskNode
    let rect: CGRect
}

enum TreemapLayout {
    static func compute(nodes: [DiskNode], in bounds: CGRect) -> [TreemapTile] {
        guard !nodes.isEmpty, bounds.width > 1, bounds.height > 1 else { return [] }
        let positive = nodes.filter { $0.size > 0 }
        let total = positive.reduce(Int64(0)) { $0 + $1.size }
        guard total > 0 else { return [] }

        var result: [TreemapTile] = []
        layoutSlice(nodes: positive, total: Double(total), rect: bounds, out: &result)
        return result
    }

    private static func layoutSlice(nodes: [DiskNode], total: Double, rect: CGRect, out: inout [TreemapTile]) {
        guard !nodes.isEmpty, total > 0, rect.width > 1, rect.height > 1 else { return }

        if nodes.count == 1 {
            out.append(TreemapTile(id: nodes[0].id, node: nodes[0], rect: rect))
            return
        }

        // Recursively split into two halves of roughly equal size
        var running: Double = 0
        let half = total / 2.0
        var splitIndex = 0
        for i in 0..<nodes.count - 1 {
            running += Double(nodes[i].size)
            splitIndex = i + 1
            if running >= half { break }
        }

        let first = Array(nodes[0..<splitIndex])
        let second = Array(nodes[splitIndex..<nodes.count])
        let firstSum = first.reduce(0.0) { $0 + Double($1.size) }
        let secondSum = total - firstSum
        let ratio = CGFloat(firstSum / total)

        let rect1: CGRect
        let rect2: CGRect

        if rect.width >= rect.height {
            let w1 = rect.width * ratio
            rect1 = CGRect(x: rect.minX, y: rect.minY, width: w1, height: rect.height)
            rect2 = CGRect(x: rect.minX + w1, y: rect.minY, width: rect.width - w1, height: rect.height)
        } else {
            let h1 = rect.height * ratio
            rect1 = CGRect(x: rect.minX, y: rect.minY, width: rect.width, height: h1)
            rect2 = CGRect(x: rect.minX, y: rect.minY + h1, width: rect.width, height: rect.height - h1)
        }

        layoutSlice(nodes: first, total: firstSum, rect: rect1, out: &out)
        layoutSlice(nodes: second, total: secondSum, rect: rect2, out: &out)
    }
}
