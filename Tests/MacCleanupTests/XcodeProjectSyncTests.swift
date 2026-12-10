import Foundation
import XCTest

/// Приложение собирается из MacCleanup.xcodeproj, а тесты идут через Package.swift.
/// Новый файл, добавленный только в одно из мест, ловится здесь.
final class XcodeProjectSyncTests: XCTestCase {
    private let root = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .deletingLastPathComponent()

    func testEverySwiftFileIsInXcodeProject() throws {
        let project = try String(contentsOf: root.appendingPathComponent("MacCleanup.xcodeproj/project.pbxproj"), encoding: .utf8)
        var missing: [String] = []
        for folder in ["Sources/MacCleanup", "Tests/MacCleanupTests"] {
            let enumerator = FileManager.default.enumerator(at: root.appendingPathComponent(folder), includingPropertiesForKeys: nil)
            while let url = enumerator?.nextObject() as? URL {
                if url.pathExtension == "swift", !project.contains("/* \(url.lastPathComponent) in Sources */") {
                    missing.append("\(folder)/\(url.lastPathComponent)")
                }
            }
        }
        XCTAssertEqual(missing, [], "Добавьте эти файлы в MacCleanup.xcodeproj")
    }
}
