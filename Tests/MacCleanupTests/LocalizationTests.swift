import XCTest
@testable import MacCleanup

final class LocalizationTests: XCTestCase {
    func testSystemChoiceFollowsFirstSystemLanguage() {
        XCTAssertFalse(AppLanguage.resolveIsEnglish(.system, preferred: ["ru-RU", "en-US"]))
        XCTAssertTrue(AppLanguage.resolveIsEnglish(.system, preferred: ["en-US", "ru-RU"]))
        XCTAssertTrue(AppLanguage.resolveIsEnglish(.system, preferred: ["de-DE"]))
    }

    func testManualChoiceOverridesSystem() {
        XCTAssertTrue(AppLanguage.resolveIsEnglish(.en, preferred: ["ru-RU"]))
        XCTAssertFalse(AppLanguage.resolveIsEnglish(.ru, preferred: ["en-US"]))
    }

    func testEverySectionHasEnglishTitle() {
        for section in SidebarSection.allCases {
            XCTAssertNotNil(EnumTitles.english[section.rawValue], section.rawValue)
        }
    }
}
