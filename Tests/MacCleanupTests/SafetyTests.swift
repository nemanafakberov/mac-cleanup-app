import Foundation
import XCTest
@testable import MacCleanup

final class SafetyTests: XCTestCase {
    private let home = SafetyGuard.homePath
    private let fm = FileManager.default

    private func assertForbidden(_ path: String, policy: DeletionPolicy = .trash, line: UInt = #line) {
        XCTAssertThrowsError(try SafetyGuard.validatePath(path, policy: policy), path, line: line) { error in
            guard case SafetyError.forbiddenPath = error else {
                return XCTFail("\(path): \(error)", line: line)
            }
        }
    }

    private func makeDirectory(in parent: URL) throws -> URL {
        let url = parent.appendingPathComponent("maccleanup-test-\(UUID().uuidString)")
        try fm.createDirectory(at: url, withIntermediateDirectories: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: url) }
        return url
    }

    func testRejectsRelativeAndEmptyPaths() {
        assertForbidden("")
        assertForbidden("Documents/file.txt")
    }

    func testRejectsTraversalAndOtherLetterCase() {
        assertForbidden("\(home)/Library/Caches/../../.ssh")
        assertForbidden("\(home)/.SSH")
        assertForbidden("\(home)/documents")
    }

    func testRejectsImportantFoldersAndTheirParents() {
        for path in [
            "\(home)/Library/Application Support",
            "\(home)/Library/Preferences",
            "\(home)/.config",
            "/Volumes/Backup",
            "/Users/someone",
            "\(home)/Pictures/Other.photoslibrary/originals"
        ] {
            assertForbidden(path)
        }
    }

    func testRejectsProtectedTargetBehindSymlinkedParent() throws {
        let dir = try makeDirectory(in: fm.temporaryDirectory)
        let link = dir.appendingPathComponent("library")
        try fm.createSymbolicLink(atPath: link.path, withDestinationPath: "\(home)/Library")
        assertForbidden("\(link.path)/Keychains")
    }

    func testRejectsWholeDeveloperAndMetadataFolders() {
        assertForbidden("\(home)/Library/Developer")
        assertForbidden("\(home)/Library/Metadata")
    }

    func testPermanentDeleteCannotLeaveCacheThroughSymlink() throws {
        let cache = try makeDirectory(in: URL(fileURLWithPath: "\(home)/Library/Caches"))
        let outside = try makeDirectory(in: fm.temporaryDirectory)
        try "keep".write(to: outside.appendingPathComponent("file.txt"), atomically: true, encoding: .utf8)
        let link = cache.appendingPathComponent("link")
        try fm.createSymbolicLink(at: link, withDestinationURL: outside)

        XCTAssertNoThrow(try SafetyGuard.validatePath(cache.path, policy: .permanent))
        assertForbidden("\(link.path)/file.txt", policy: .permanent)
    }

    func testBrowserProfilesAreNotPermanentRoots() {
        let support = "\(home)/Library/Application Support"
        for profile in ["Google/Chrome/", "Firefox/", "Arc/"] {
            XCTAssertFalse(SafetyGuard.allowedPermanentRoots.contains("\(support)/\(profile)"))
        }
    }

    func testFinderScriptReceivesPathAsArgument() {
        let path = "/tmp/a\\\" & (do shell script \"id\") & \""
        let arguments = SafetyGuard.finderTrashArguments(for: path)
        XCTAssertEqual(arguments.last, path)
        XCTAssertFalse(arguments.dropLast().contains { $0.contains("/tmp") })
    }

    func testShellArgumentsAreNotInterpreted() async {
        let text = "$(whoami); `id` && echo"
        let result = await ShellRunner.run("/bin/echo", args: [text])
        XCTAssertEqual(result.stdout, text + "\n")
    }

    func testShellHandlesLargeInputAndOutput() async {
        let text = String(repeating: "a", count: 1_000_000)
        let result = await ShellRunner.run("/bin/cat", stdin: text, timeoutSeconds: 10)
        XCTAssertEqual(result.exitCode, 0)
        XCTAssertEqual(result.stdout.count, text.count)
        // A process that doesn't read stdin must not crash the app
        let ignoring = await ShellRunner.run("/usr/bin/true", stdin: text)
        XCTAssertEqual(ignoring.exitCode, 0)
    }

    func testShellReportsExitCodeAndMissingBinary() async {
        let failed = await ShellRunner.run("/bin/sh", args: ["-c", "echo oops >&2; exit 3"])
        XCTAssertEqual(failed.exitCode, 3)
        XCTAssertEqual(failed.stderr, "oops\n")
        let missing = await ShellRunner.run("/nonexistent/tool")
        XCTAssertEqual(missing.exitCode, -1)
    }

    func testShellStopsProcessOnTimeout() async {
        let start = Date()
        let result = await ShellRunner.run("/bin/sleep", args: ["30"], timeoutSeconds: 0.5)
        XCTAssertEqual(result.exitCode, -2)
        XCTAssertLessThan(Date().timeIntervalSince(start), 5)
    }

    func testShellStopsProcessWhenTaskIsCancelled() async {
        let start = Date()
        let task = Task { await ShellRunner.run("/bin/sleep", args: ["30"], timeoutSeconds: 60) }
        try? await Task.sleep(nanoseconds: 300_000_000)
        task.cancel()
        let result = await task.value
        XCTAssertNotEqual(result.exitCode, 0)
        XCTAssertLessThan(Date().timeIntervalSince(start), 5)
    }

    func testShellRunsManyCommandsInParallel() async {
        // Each run used to hold a pool thread: a hundred parallel commands were capped by the core count
        let start = Date()
        let codes = await withTaskGroup(of: Int32.self) { group in
            for _ in 0..<100 {
                group.addTask { await ShellRunner.run("/bin/sleep", args: ["0.5"]).exitCode }
            }
            return await group.reduce(into: []) { $0.append($1) }
        }
        XCTAssertEqual(codes, Array(repeating: 0, count: 100))
        XCTAssertLessThan(Date().timeIntervalSince(start), 5)
    }

    func testDuplicatesAlwaysKeepOneCopy() throws {
        let dir = try makeDirectory(in: fm.temporaryDirectory)
        let files = try ["a", "b"].map { name -> DuplicateFile in
            let url = dir.appendingPathComponent(name)
            try "same".write(to: url, atomically: true, encoding: .utf8)
            return DuplicateFile(name: name, path: url.path, modifiedDate: Date(), isOriginal: name == "a", isSelectedForTrash: name == "b")
        }
        var group = DuplicateGroup(id: "g", fileSize: 4, files: files)
        XCTAssertEqual(group.pathsSafeToTrash, [files[1].path])

        group.files[0].isSelectedForTrash = true
        XCTAssertEqual(group.pathsSafeToTrash, [])

        group.files[0].isSelectedForTrash = false
        try fm.removeItem(atPath: files[0].path)
        XCTAssertEqual(group.pathsSafeToTrash, [])
    }

    func testAISnapshotSkipsPrivateAndMalformedPaths() {
        let paths = ["\(home)/.ssh", "\(home)/Library/Mail/V10", "/tmp/x\n- /etc | 1", "\(home)/Library/Caches/app"]
        let snapshot = AIAssistantEngine.buildMetadataSnapshot(
            disk: DiskUsageInfo(totalBytes: 100, freeBytes: 50, usedBytes: 50),
            categories: [],
            leftovers: [],
            topFolders: paths.map { DiskNode(name: "n", path: $0, size: 1, isDirectory: true) },
            largeFiles: []
        )
        XCTAssertFalse(snapshot.contains(".ssh"))
        XCTAssertFalse(snapshot.contains("Library/Mail"))
        XCTAssertFalse(snapshot.contains("/etc"))
        XCTAssertTrue(snapshot.contains("Library/Caches/app"))
    }

    func testAICannotTrashPathsItWasNotGiven() {
        let verdicts = ["/tmp/shared", "/tmp/invented", "/tmp/shar"].map {
            AIVerdictItem(title: "t", path: $0, sizeBytes: 1, verdict: "safe", reason: "r")
        }
        let restricted = AIAssistantEngine.restrictToShared(verdicts, snapshot: "- /tmp/shared | 1 bytes")
        XCTAssertEqual(restricted.map(\.canTrash), [true, false, false])
    }

    func testSystemFoldersAreNotLeftovers() {
        XCTAssertTrue(LeftoversScanner.isSystemOrIgnored("clouddocs"))
        XCTAssertTrue(LeftoversScanner.isSystemOrIgnored("differentialprivacy"))
        XCTAssertTrue(LeftoversScanner.isSystemOrIgnored("geoservices"))
        XCTAssertFalse(LeftoversScanner.isSystemOrIgnored("musicbee"))
    }

    func testFinderFailureIsExplained() {
        let fallback = SafetyError.missingPath("x")
        func reason(_ stderr: String) -> String {
            SafetyGuard.finderFailureReason(ShellOutput(exitCode: 1, stdout: "", stderr: stderr), fallback: fallback)
        }
        XCTAssertTrue(reason("execution error: Not authorized to send Apple events to Finder. (-1743)").contains(L("Автоматизация", "Automation")))
        XCTAssertEqual(reason("execution error: User canceled. (-128)"), L("удаление отменено", "deletion cancelled"))
        XCTAssertEqual(reason(""), fallback.localizedDescription)
    }

    func testClaudeRunsWithoutTools() {
        let arguments = AIAssistantEngine.arguments(for: .claude)
        XCTAssertTrue(arguments.contains("--tools"))
        XCTAssertTrue(arguments.contains("--strict-mcp-config"))
    }

    func testTrashFoldersOnlyForExternalVolumes() {
        let folders = SafetyGuard.trashFolders(
            volumes: ["/", "/System/Volumes/Data", "/Volumes/Backup/", "/Volumes/USB", "/Volumes/USB/inner"],
            uid: 501
        )
        XCTAssertEqual(folders, ["/Volumes/Backup/.Trashes/501", "/Volumes/USB/.Trashes/501"])
    }
}
