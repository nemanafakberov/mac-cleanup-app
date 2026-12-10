import Foundation
import XCTest
@testable import MacCleanup

final class StartupTests: XCTestCase {
    private let item = StartupItem(
        id: "/tmp/test.plist",
        label: "test.agent",
        program: "/bin/true",
        missingPath: nil,
        plistPath: "/tmp/test.plist",
        scope: .userAgent,
        isEnabled: true,
        isLoaded: true,
        canToggleWithoutSudo: true
    )

    /// Подставной launchctl: настоящие службы тесты не трогают
    private func runner(loaded: Bool, toggleFails: Bool = false) -> StartupManager.Runner {
        { _, args in
            switch args.first {
            case "print": return ShellOutput(exitCode: loaded ? 0 : 113, stdout: "", stderr: "")
            case "enable", "disable": return ShellOutput(exitCode: toggleFails ? 1 : 0, stdout: "", stderr: "")
            default: return ShellOutput(exitCode: 0, stdout: "", stderr: "")
            }
        }
    }

    func testShowsScriptBehindInterpreter() {
        let command = StartupManager.command(from: ["ProgramArguments": ["/bin/bash", "/tmp/sync.sh"]])
        XCTAssertEqual(command.display, "/bin/bash /tmp/sync.sh")
        XCTAssertEqual(command.files, ["/bin/bash", "/tmp/sync.sh"])
    }

    func testInlineCommandIsNotTreatedAsFile() {
        let command = StartupManager.command(from: ["ProgramArguments": ["/bin/sh", "-c", "/tmp/a && /tmp/b"]])
        XCTAssertEqual(command.files, ["/bin/sh"])
    }

    func testEmptyPlistHasNoFiles() {
        XCTAssertTrue(StartupManager.command(from: [:]).files.isEmpty)
    }

    func testDisableSucceedsWhenServiceIsUnloaded() async {
        let result = await StartupManager.setEnabled(false, for: item, run: runner(loaded: false))
        XCTAssertNoThrow(try result.get())
    }

    func testDisableFailsWhenServiceStaysLoaded() async {
        let result = await StartupManager.setEnabled(false, for: item, run: runner(loaded: true))
        XCTAssertThrowsError(try result.get())
    }

    func testEnableFailsWhenServiceDoesNotLoad() async {
        let result = await StartupManager.setEnabled(true, for: item, run: runner(loaded: false))
        XCTAssertThrowsError(try result.get())
    }

    func testFailsWhenLaunchctlRefuses() async {
        let result = await StartupManager.setEnabled(false, for: item, run: runner(loaded: false, toggleFails: true))
        XCTAssertThrowsError(try result.get())
    }
}
