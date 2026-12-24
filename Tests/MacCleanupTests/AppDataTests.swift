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

    func testDoesNotMatchForeignGroupContainers() {
        let telegram = AppsScanner.matchTokens(appName: "Telegram", bundleID: "ru.keepcoder.Telegram")
        XCTAssertFalse(AppsScanner.entryMatches(entryLowerName: "6n38vws5bx.ru.keepcoder.telegrambeta", tokens: telegram))
        XCTAssertFalse(AppsScanner.entryMatches(entryLowerName: "com.apple.ru.keepcoder.telegram", tokens: telegram))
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

    func testMatchesGroupAndTeamIDContainers() {
        let duet = AppsScanner.matchTokens(appName: "Claude Duet", bundleID: "com.anthropic.aibo.macOS")
        XCTAssertTrue(AppsScanner.entryMatches(entryLowerName: "q6l2sf6ydw.com.anthropic.aibo.macos.v2", tokens: duet))
        XCTAssertTrue(AppsScanner.entryMatches(entryLowerName: "q6l2sf6ydw.com.anthropic.aibo.macos.artifacts", tokens: duet))
        XCTAssertTrue(AppsScanner.entryMatches(entryLowerName: "com.anthropic.aibo.macos.widget", tokens: duet))

        let claude = AppsScanner.matchTokens(appName: "Claude", bundleID: "com.anthropic.claudefordesktop")
        XCTAssertTrue(AppsScanner.entryMatches(entryLowerName: "claude-3p", tokens: claude))
        XCTAssertFalse(AppsScanner.entryMatches(entryLowerName: "claude duet", tokens: claude))
        XCTAssertFalse(AppsScanner.entryMatches(entryLowerName: "q6l2sf6ydw.com.anthropic.aibo.macos.v2", tokens: claude))

        let telegram = AppsScanner.matchTokens(appName: "Telegram", bundleID: "ru.keepcoder.Telegram")
        XCTAssertTrue(AppsScanner.entryMatches(entryLowerName: "6n38vws5bx.ru.keepcoder.telegram", tokens: telegram))
        XCTAssertTrue(AppsScanner.entryMatches(entryLowerName: "6n38vws5bx.ru.keepcoder.telegram.telegramshare", tokens: telegram))

        let testFlight = AppsScanner.matchTokens(appName: "TestFlight", bundleID: "com.apple.TestFlight")
        XCTAssertTrue(AppsScanner.entryMatches(entryLowerName: "group.com.apple.testflight", tokens: testFlight))

        let developer = AppsScanner.matchTokens(appName: "Developer", bundleID: "developer.apple.wwdc-Release")
        XCTAssertTrue(AppsScanner.entryMatches(entryLowerName: "group.developer.apple.wwdc", tokens: developer))
        XCTAssertTrue(AppsScanner.entryMatches(entryLowerName: "developer.apple.wwdc-release.developer-widget", tokens: developer))

        let gemini = AppsScanner.matchTokens(appName: "Gemini", bundleID: "com.google.GeminiMacOS")
        XCTAssertTrue(AppsScanner.entryMatches(entryLowerName: "group.com.google.gemini", tokens: gemini))

        let curseForge = AppsScanner.matchTokens(appName: "CurseForge", bundleID: "com.overwolf.curseforge")
        XCTAssertTrue(AppsScanner.entryMatches(entryLowerName: "curseforge-updater", tokens: curseForge))

        let prism = AppsScanner.matchTokens(appName: "Prism Launcher", bundleID: "org.prismlauncher.PrismLauncher")
        XCTAssertTrue(AppsScanner.entryMatches(entryLowerName: "prismlauncher", tokens: prism))

        let discord = AppsScanner.matchTokens(appName: "Discord", bundleID: "com.hnc.Discord")
        XCTAssertTrue(AppsScanner.entryMatches(entryLowerName: "com.hnc.discord.binarycookies", tokens: discord))
    }

    func testNormalizesWrapperPrefixesAndSuffixes() {
        XCTAssertEqual(
            AppsScanner.normalizeLibraryEntryName("group.com.apple.testflight"),
            "com.apple.testflight"
        )
        XCTAssertEqual(
            AppsScanner.normalizeLibraryEntryName("6n38vws5bx.ru.keepcoder.telegram"),
            "ru.keepcoder.telegram"
        )
        XCTAssertEqual(
            AppsScanner.normalizeLibraryEntryName("com.hnc.discord.binarycookies"),
            "com.hnc.discord"
        )
        XCTAssertEqual(
            AppsScanner.normalizeLibraryEntryName("com.example.app.plist"),
            "com.example.app"
        )
        XCTAssertEqual(
            AppsScanner.normalizeLibraryEntryName("abcdefghij.app"),
            "abcdefghij.app"
        )
    }
}
