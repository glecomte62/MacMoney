import XCTest
@testable import Comptes95

final class SmokeTests: XCTestCase {
    func testRunsUnderTests() {
        XCTAssertTrue(Comptes95App.isRunningTests)
    }
}
