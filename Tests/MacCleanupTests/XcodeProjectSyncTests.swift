import Foundation
import XCTest

/// The app is built from MacCleanup.xcodeproj, while tests run through Package.swift.
/// A new file added in only one of the two places is caught here.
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
        XCTAssertEqual(missing, [], "Add these files to MacCleanup.xcodeproj")
    }
}
