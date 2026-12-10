import XCTest
@testable import MacCleanup

final class ScanExclusionTests: XCTestCase {
    func testLargeFilesSkipTrashAndInternalStorage() async throws {
        let fm = FileManager.default
        let root = URL(fileURLWithPath: "\(SafetyGuard.homePath)/Library/Caches/MacCleanupTests-\(UUID().uuidString)")
        defer { try? fm.removeItem(at: root) }
        let files = [
            "keep.bin",
            ".Trash/deleted.bin",
            "repo/.git/objects/pack/data.pack",
            "Library/Metadata/index.journal",
            "Library/Group Containers/X.ru.keepcoder.Telegram/account/postbox/db/db_sqlite",
            "Library/Group Containers/X.ru.keepcoder.Telegram/account/postbox/media/video.mp4"
        ]
        for file in files {
            let url = root.appendingPathComponent(file)
            try fm.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Data(count: 1024).write(to: url)
        }

        let found = await DiskScanner.scanLargeFiles(minSizeMB: 0, rootPath: root.path)

        XCTAssertEqual(Set(found.map(\.name)), ["keep.bin", "video.mp4"])
    }

    func testCacheWithOwnCategoryIsNotCountedTwice() {
        func category(_ id: String, _ paths: [String]) -> CleanupCategory {
            CleanupCategory(
                id: id, title: id, subtitle: "", icon: "", risk: .safe, policy: .permanent,
                entries: paths.map { CleanupEntry(name: $0, path: $0, size: 1, isSelected: true) }
            )
        }

        let result = CleanupScanner.removingOverlaps([
            category("user_caches", ["/c/Homebrew", "/c/Google", "/c/Other", "/c/pip-tools"]),
            category("browser_caches", ["/c/Google/Chrome"]),
            category("dev_caches", ["/c/Homebrew", "/c/pip"])
        ])

        XCTAssertEqual(result.first?.entries.map(\.path), ["/c/Other", "/c/pip-tools"])
    }
}
