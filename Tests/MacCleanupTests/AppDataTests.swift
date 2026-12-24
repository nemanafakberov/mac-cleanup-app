import Foundation
import XCTest
@testable import MacCleanup

final class AppDataTests: XCTestCase {
    private let fm = FileManager.default

    private func makeHome() throws -> String {
        let url = fm.temporaryDirectory.appendingPathComponent("maccleanup-home-\(UUID().uuidString)")
        try fm.createDirectory(at: url, withIntermediateDirectories: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: url) }
        return url.resolvingSymlinksInPath().path
    }

    private func makeDirectory(_ path: String) throws {
        try fm.createDirectory(atPath: path, withIntermediateDirectories: true)
    }

    func testFindsOnlyOwnJetBrainsFolders() throws {
        let home = try makeHome()
        let app = "\(home)/IDE.app"
        try makeDirectory("\(app)/Contents/Resources")
        try #"{"dataDirectoryName":"IntelliJIdea2026.3"}"#
            .write(toFile: "\(app)/Contents/Resources/product-info.json", atomically: true, encoding: .utf8)
        let support = "\(home)/Library/Application Support/JetBrains"
        for name in ["IntelliJIdea2026.3", "IntelliJIdea2025.1", "PyCharm2026.3", "Daemon"] {
            try makeDirectory("\(support)/\(name)")
        }

        let found = AppsScanner.extraData(bundleID: "com.jetbrains.intellij", appURL: URL(fileURLWithPath: app), home: home)
        XCTAssertEqual(Set(found.map(\.path)), ["\(support)/IntelliJIdea2026.3", "\(support)/IntelliJIdea2025.1"])
    }

    func testFollowsLinkedLauncherFolder() throws {
        let home = try makeHome()
        try makeDirectory("\(home)/PrismLauncher/instances")
        try Data(repeating: 1, count: 65_536).write(to: URL(fileURLWithPath: "\(home)/PrismLauncher/instances/world"))
        try makeDirectory("\(home)/Library/Application Support")
        try fm.createSymbolicLink(
            atPath: "\(home)/Library/Application Support/PrismLauncher",
            withDestinationPath: "\(home)/PrismLauncher"
        )

        let found = AppsScanner.extraData(bundleID: "org.prismlauncher.PrismLauncher", appURL: URL(fileURLWithPath: home), home: home)
        XCTAssertEqual(found.map(\.path), ["\(home)/PrismLauncher"])
        XCTAssertGreaterThanOrEqual(found.first?.size ?? 0, 65_536)
        XCTAssertEqual(found.first?.selectsWithApp, false)
    }

    func testMatchesOnlyOwnGroupContainers() {
        let id = "ru.keepcoder.Telegram"
        XCTAssertTrue(AppsScanner.isGroupContainer("6N38VWS5BX.ru.keepcoder.Telegram", of: id))
        XCTAssertTrue(AppsScanner.isGroupContainer("6N38VWS5BX.ru.keepcoder.Telegram.TelegramShare", of: id))
        XCTAssertTrue(AppsScanner.isGroupContainer("group.ru.keepcoder.telegram", of: id))
        XCTAssertFalse(AppsScanner.isGroupContainer("6N38VWS5BX.ru.keepcoder.TelegramBeta", of: id))
        XCTAssertFalse(AppsScanner.isGroupContainer("com.apple.ru.keepcoder.Telegram", of: id))
    }

    func testUnreadableFolderIsReportedAsDenied() throws {
        let home = try makeHome()
        let locked = "\(home)/data/locked"
        try makeDirectory(locked)
        try fm.setAttributes([.posixPermissions: 0], ofItemAtPath: locked)
        addTeardownBlock { try? FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: locked) }

        XCTAssertTrue(DiskScanner.measure(at: URL(fileURLWithPath: locked)).isAccessDenied)
        XCTAssertTrue(DiskScanner.measure(at: URL(fileURLWithPath: "\(home)/data")).isAccessDenied)
        XCTAssertFalse(DiskScanner.measure(at: URL(fileURLWithPath: "\(home)/missing")).isAccessDenied)
    }

    func testAppCheckboxLeavesExtraDataUnselected() {
        var app = InstalledApp(
            id: "a", name: "a", bundleID: nil, version: nil, path: "/a", size: 1,
            architecture: .unknown, isRunning: false, requiresAdmin: false, isAppSelected: false,
            relatedFiles: [
                RelatedAppFile(path: "/cache", kind: "k", size: 10, isSelected: false),
                RelatedAppFile(path: "/worlds", kind: "k", size: 100, isSelected: false, selectsWithApp: false)
            ]
        )
        app.setSelectedWithData(true)
        XCTAssertEqual(app.selectedRemovalSize, 11)

        app.relatedFiles[1].isSelected = true
        app.setSelectedWithData(false)
        XCTAssertEqual(app.selectedRemovalSize, 0)
    }
}
