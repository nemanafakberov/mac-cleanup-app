import Foundation
import XCTest
@testable import MacCleanup

final class MacCleanupTests: XCTestCase {
    func testSafetyGuardBlocksProtectedPaths() {
        let home = SafetyGuard.homePath
        let forbidden = [
            "/",
            "/System",
            home,
            "\(home)/Documents",
            "\(home)/.ssh"
        ]

        for path in forbidden {
            XCTAssertThrowsError(try SafetyGuard.validatePath(path, policy: .trash), "Должен блокировать \(path)")
            XCTAssertThrowsError(try SafetyGuard.validatePath(path, policy: .permanent), "Должен блокировать permanent \(path)")
        }
    }

    func testSafetyGuardBlocksPermanentDeleteOutsideCacheRoots() throws {
        let tmpDir = FileManager.default.temporaryDirectory.appendingPathComponent("maccleanup-test-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: tmpDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tmpDir) }

        let file = tmpDir.appendingPathComponent("sample.txt")
        try "hello".write(to: file, atomically: true, encoding: .utf8)

        // В Корзину — разрешено
        XCTAssertNoThrow(try SafetyGuard.validatePath(file.path, policy: .trash))
        // Навсегда вне разрешённых кэш-корней — запрещено
        XCTAssertThrowsError(try SafetyGuard.validatePath(file.path, policy: .permanent))
    }

    func testSafetyGuardBlocksSymlinks() throws {
        let tmpDir = FileManager.default.temporaryDirectory.appendingPathComponent("maccleanup-sym-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: tmpDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tmpDir) }

        let target = tmpDir.appendingPathComponent("real.txt")
        let link = tmpDir.appendingPathComponent("link.txt")
        try "data".write(to: target, atomically: true, encoding: .utf8)
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: target)

        XCTAssertThrowsError(try SafetyGuard.validatePath(link.path, policy: .trash))
    }

    func testDuplicateScannerMatchesByContent() async throws {
        let tmpDir = FileManager.default.temporaryDirectory.appendingPathComponent("maccleanup-dup-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: tmpDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tmpDir) }

        let payloadA = Data(repeating: 0x41, count: 4096)
        let payloadB = Data(repeating: 0x42, count: 4096)

        try payloadA.write(to: tmpDir.appendingPathComponent("copy1.bin"))
        try payloadA.write(to: tmpDir.appendingPathComponent("copy2.bin"))
        try payloadB.write(to: tmpDir.appendingPathComponent("different_same_size.bin"))

        let groups = await DuplicateScanner.scan(roots: [tmpDir.path], minSizeBytes: 1024)
        XCTAssertEqual(groups.count, 1)
        XCTAssertEqual(groups.first?.files.count, 2)
        XCTAssertEqual(groups.first?.reclaimableSize, 4096)
    }

    func testSnapshotDiffDetectsChanges() {
        let older = DiskSnapshot(rootPath: "/Users/test", totalBytes: 500_000_000, folderSizes: [
            "/Users/test/A": 100_000_000,
            "/Users/test/B": 200_000_000,
            "/Users/test/Removed": 50_000_000
        ])
        let newer = DiskSnapshot(rootPath: "/Users/test", totalBytes: 600_000_000, folderSizes: [
            "/Users/test/A": 250_000_000,
            "/Users/test/B": 150_000_000,
            "/Users/test/Added": 80_000_000
        ])

        let diffs = SnapshotAndHistoryStore.diff(older: older, newer: newer, minDeltaBytes: 1_000_000)
        XCTAssertEqual(diffs.count, 4)
        XCTAssertEqual(diffs.first?.path, "/Users/test/A")
        XCTAssertEqual(diffs.first?.kind, .grew)
        XCTAssertEqual(diffs.first?.deltaBytes, 150_000_000)
    }

    func testAIAssistantParsesMarkdownWrappedJSON() throws {
        let raw = """
        Вот результат анализа:
        ```json
        {
          "summary": "Основные источники мусора — Xcode и Docker.",
          "items": [
            {
              "title": "Xcode DerivedData",
              "path": "/Users/test/Library/Developer/Xcode/DerivedData",
              "sizeBytes": 14000000000,
              "verdict": "safe",
              "reason": "Временные артефакты сборки Xcode."
            }
          ]
        }
        ```
        """
        let result = AIAssistantEngine.parseResponse(raw)
        switch result {
        case .success(let summary):
            XCTAssertEqual(summary.verdicts.count, 1)
            XCTAssertEqual(summary.verdicts.first?.riskLevel, .safe)
        case .failure(let err):
            XCTFail("Неожиданная ошибка парсинга: \(err)")
        }
    }

    func testItemSizeDoesNotSkipSiblingsAfterSymlink() throws {
        let tmpDir = FileManager.default.temporaryDirectory.appendingPathComponent("maccleanup-sz-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: tmpDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tmpDir) }

        let target = tmpDir.appendingPathComponent("z_payload.bin")
        let link = tmpDir.appendingPathComponent("a_link")
        try Data(repeating: 0x55, count: 65_536).write(to: target)
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: target)

        let measured = DiskScanner.itemSize(at: tmpDir)
        XCTAssertGreaterThanOrEqual(measured, 65_536)
    }

    func testTreemapLayoutFillsBounds() {
        let nodes = [
            DiskNode(name: "A", path: "/a", size: 500, isDirectory: true),
            DiskNode(name: "B", path: "/b", size: 300, isDirectory: true),
            DiskNode(name: "C", path: "/c", size: 200, isDirectory: true)
        ]
        let bounds = CGRect(x: 0, y: 0, width: 1000, height: 500)
        let tiles = TreemapLayout.compute(nodes: nodes, in: bounds)
        XCTAssertEqual(tiles.count, 3)
        let totalArea = tiles.reduce(0.0) { $0 + Double($1.rect.width * $1.rect.height) }
        XCTAssertEqual(totalArea, 500_000, accuracy: 1.0)
    }
}
