import XCTest
@testable import BoardCore

final class AppVersionTests: XCTestCase {
    func testALaterVersionIsNewer() {
        XCTAssertTrue(AppVersion.isNewer("1.1", than: "1.0"))
        XCTAssertTrue(AppVersion.isNewer("2.0", than: "1.9.9"))
        XCTAssertTrue(AppVersion.isNewer("1.0.1", than: "1.0"))
    }

    func testNumbersAreComparedAsNumbersNotAsText() {
        XCTAssertTrue(AppVersion.isNewer("1.10", than: "1.9"))
        XCTAssertFalse(AppVersion.isNewer("1.9", than: "1.10"))
    }

    func testTheSameVersionIsNotNewerHoweverItIsWritten() {
        XCTAssertFalse(AppVersion.isNewer("1.0", than: "1.0"))
        XCTAssertFalse(AppVersion.isNewer("2", than: "2.0.0"))
        XCTAssertFalse(AppVersion.isNewer("2.0.0", than: "2"))
    }

    func testAnOlderVersionIsNotNewer() {
        // A build ahead of the store (a test build) is not offered the store's version.
        XCTAssertFalse(AppVersion.isNewer("1.0", than: "1.1"))
        XCTAssertFalse(AppVersion.isNewer("1.2", than: "2.0"))
    }

    func testTextThatIsNotAVersionNeverCountsAsNewer() {
        XCTAssertFalse(AppVersion.isNewer("", than: "1.0"))
        XCTAssertFalse(AppVersion.isNewer("beta", than: "1.0"))
        XCTAssertTrue(AppVersion.isNewer("1.2-beta", than: "1.1"))
        XCTAssertFalse(AppVersion.isNewer("1.2-beta", than: "1.2"))
    }
}
