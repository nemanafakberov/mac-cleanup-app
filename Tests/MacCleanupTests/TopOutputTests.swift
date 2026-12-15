import XCTest
@testable import MacCleanup

/// System process memory comes from top; these lock down how its output is read.
final class TopOutputTests: XCTestCase {
    func testParsesSizeUnits() {
        XCTAssertEqual(SystemFootprintCache.parseTopSize("512B"), 512)
        XCTAssertEqual(SystemFootprintCache.parseTopSize("40K"), 40 * 1024)
        XCTAssertEqual(SystemFootprintCache.parseTopSize("849M"), 849 * 1024 * 1024)
        XCTAssertEqual(SystemFootprintCache.parseTopSize("2G"), 2 * 1024 * 1024 * 1024)
        XCTAssertEqual(SystemFootprintCache.parseTopSize("1.5G"), 1536 * 1024 * 1024)
    }

    func testIgnoresChangeMarkers() {
        XCTAssertEqual(SystemFootprintCache.parseTopSize("1467M+"), 1467 * 1024 * 1024)
        XCTAssertEqual(SystemFootprintCache.parseTopSize("12K-"), 12 * 1024)
    }

    func testRejectsGarbage() {
        XCTAssertNil(SystemFootprintCache.parseTopSize("MEM"))
        XCTAssertNil(SystemFootprintCache.parseTopSize(""))
        XCTAssertNil(SystemFootprintCache.parseTopSize("abcM"))
    }

    func testReadsRowsAndSkipsSummary() {
        let output = """
        Processes: 555 total, 3 running, 552 sleeping, 2814 threads
        2026/12/15 05:04:34
        Load Avg: 2.10, 2.35, 2.40
        PhysMem: 15G used (2010M wired, 590M compressor), 214M unused.

        PID    MEM
        413    849M
        512    40M+
        1      12K
        """
        let mb: Int64 = 1024 * 1024
        let expected: [Int32: Int64] = [413: 849 * mb, 512: 40 * mb, 1: 12 * 1024]
        XCTAssertEqual(SystemFootprintCache.parseTopOutput(output), expected)
    }
}
