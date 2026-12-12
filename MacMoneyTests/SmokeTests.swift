import XCTest
@testable import MacMoney

final class SmokeTests: XCTestCase {
    func testRunsUnderTests() {
        XCTAssertTrue(MacMoneyApp.isRunningTests)
    }
}
