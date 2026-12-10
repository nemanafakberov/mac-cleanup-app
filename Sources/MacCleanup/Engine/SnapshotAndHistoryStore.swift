import Foundation

// MARK: - Disk Snapshots

struct DiskSnapshot: Identifiable, Codable, Sendable {
    let id: UUID
    let date: Date
    let rootPath: String
    let totalBytes: Int64
    let folderSizes: [String: Int64] // path -> size

    init(id: UUID = UUID(), date: Date = Date(), rootPath: String, totalBytes: Int64, folderSizes: [String: Int64]) {
        self.id = id
        self.date = date
        self.rootPath = rootPath
        self.totalBytes = totalBytes
        self.folderSizes = folderSizes
    }
}

enum DiskDiffKind: String, Sendable {
    case grew = "Выросло"
    case shrank = "Уменьшилось"
    case added = "Новое"
    case removed = "Удалено"
}

struct DiskDiffItem: Identifiable, Hashable, Sendable {
    let id: String
    let path: String
    let name: String
    let deltaBytes: Int64
    let kind: DiskDiffKind
}

// MARK: - Cleanup History

struct CleanupHistoryRecord: Identifiable, Codable, Sendable {
    let id: UUID
    let date: Date
    let actionTitle: String
    let policy: DeletionPolicy
    let itemCount: Int
    let freedBytes: Int64
    let samplePaths: [String]

    init(
        id: UUID = UUID(),
        date: Date = Date(),
        actionTitle: String,
        policy: DeletionPolicy,
        itemCount: Int,
        freedBytes: Int64,
        samplePaths: [String]
    ) {
        self.id = id
        self.date = date
        self.actionTitle = actionTitle
        self.policy = policy
        self.itemCount = itemCount
        self.freedBytes = freedBytes
        self.samplePaths = Array(samplePaths.prefix(15))
    }
}

// MARK: - Persistent Store

actor SnapshotAndHistoryStore {
    static let shared = SnapshotAndHistoryStore()

    private let snapshotsURL: URL
    private let historyURL: URL

    init() {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
            .appendingPathComponent("MacCleanup", isDirectory: true)
        try? FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)
        self.snapshotsURL = base.appendingPathComponent("snapshots.json")
        self.historyURL = base.appendingPathComponent("history.json")
    }

    func loadSnapshots() -> [DiskSnapshot] {
        guard let data = try? Data(contentsOf: snapshotsURL),
              let items = try? JSONDecoder().decode([DiskSnapshot].self, from: data) else {
            return []
        }
        return items.sorted { $0.date > $1.date }
    }

    func saveSnapshot(from root: DiskNode) -> DiskSnapshot {
        var map: [String: Int64] = [:]
        func collect(_ node: DiskNode) {
            for child in node.children {
                map[child.path] = child.size
                for grand in child.children {
                    map[grand.path] = grand.size
                }
            }
        }
        collect(root)

        let snap = DiskSnapshot(rootPath: root.path, totalBytes: root.size, folderSizes: map)
        var all = loadSnapshots()
        all.insert(snap, at: 0)
        if all.count > 20 { all = Array(all.prefix(20)) }
        if let data = try? JSONEncoder().encode(all) {
            try? data.write(to: snapshotsURL, options: .atomic)
        }
        return snap
    }

    static func diff(older: DiskSnapshot, newer: DiskSnapshot, minDeltaBytes: Int64 = 1_048_576) -> [DiskDiffItem] {
        let allPaths = Set(older.folderSizes.keys).union(newer.folderSizes.keys)
        var items: [DiskDiffItem] = []

        for path in allPaths {
            let oldSz = older.folderSizes[path] ?? 0
            let newSz = newer.folderSizes[path] ?? 0
            let delta = newSz - oldSz
            guard abs(delta) >= minDeltaBytes else { continue }

            let kind: DiskDiffKind
            if oldSz == 0 {
                kind = .added
            } else if newSz == 0 {
                kind = .removed
            } else if delta > 0 {
                kind = .grew
            } else {
                kind = .shrank
            }

            let name = URL(fileURLWithPath: path).lastPathComponent
            items.append(DiskDiffItem(
                id: path,
                path: path,
                name: name,
                deltaBytes: delta,
                kind: kind
            ))
        }

        return items.sorted { abs($0.deltaBytes) > abs($1.deltaBytes) }
    }

    func loadHistory() -> [CleanupHistoryRecord] {
        guard let data = try? Data(contentsOf: historyURL),
              let items = try? JSONDecoder().decode([CleanupHistoryRecord].self, from: data) else {
            return []
        }
        return items.sorted { $0.date > $1.date }
    }

    func appendHistory(_ record: CleanupHistoryRecord) {
        var all = loadHistory()
        all.insert(record, at: 0)
        if all.count > 100 { all = Array(all.prefix(100)) }
        if let data = try? JSONEncoder().encode(all) {
            try? data.write(to: historyURL, options: .atomic)
        }
    }
}
