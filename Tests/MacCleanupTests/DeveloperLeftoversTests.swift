import Foundation
import XCTest
@testable import MacCleanup

final class DeveloperLeftoversTests: XCTestCase {
    private let fm = FileManager.default
    private var home = ""

    override func setUpWithError() throws {
        let url = fm.temporaryDirectory.appendingPathComponent("maccleanup-dev-\(UUID().uuidString)")
        try fm.createDirectory(at: url, withIntermediateDirectories: true)
        home = url.resolvingSymlinksInPath().path
    }

    override func tearDown() {
        try? fm.removeItem(atPath: home)
    }

    private func make(_ path: String) throws {
        try fm.createDirectory(atPath: "\(home)/\(path)", withIntermediateDirectories: true)
    }

    private var found: Set<String> {
        Set(CleanupScanner.developerLeftovers(home: home).map { String($0.path.dropFirst(home.count + 1)) })
    }

    func testKeepsNewestAgentVersion() throws {
        let base = "Library/Developer/Xcode/CodingAssistant/Agents/claude"
        for version in ["2.1.9", "2.1.30", "2.1.100"] { try make("\(base)/\(version)") }
        XCTAssertEqual(found, ["\(base)/2.1.9", "\(base)/2.1.30"])
    }

    func testFindsBuildFolderOnlyNextToPackage() throws {
        try make("Xcode/App/.build")
        fm.createFile(atPath: "\(home)/Xcode/App/Package.swift", contents: Data())
        try make("Xcode/Other/.build")
        XCTAssertEqual(found, ["Xcode/App/.build"])
    }

    func testFreshDockerInstallIsLeftAlone() throws {
        let path = "Library/Application Support/com.docker.install/in_progress"
        try make(path)
        XCTAssertTrue(found.isEmpty)
        let later = Date().addingTimeInterval(2 * 86_400)
        XCTAssertEqual(CleanupScanner.developerLeftovers(home: home, now: later).count, 1)
    }
}
