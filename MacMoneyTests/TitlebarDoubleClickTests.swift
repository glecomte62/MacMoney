import XCTest
@testable import MacMoney

final class TitlebarDoubleClickTests: XCTestCase {
    func testDefaultIsZoom() {
        XCTAssertEqual(TitlebarDoubleClickAction.from(actionSetting: nil, legacyMinimize: false), .zoom)
    }

    func testSettings() {
        XCTAssertEqual(TitlebarDoubleClickAction.from(actionSetting: "Maximize", legacyMinimize: false), .zoom)
        XCTAssertEqual(TitlebarDoubleClickAction.from(actionSetting: "Fill", legacyMinimize: false), .zoom)
        XCTAssertEqual(TitlebarDoubleClickAction.from(actionSetting: "Minimize", legacyMinimize: false), .minimize)
        XCTAssertEqual(TitlebarDoubleClickAction.from(actionSetting: "None", legacyMinimize: true), .none)
    }

    func testLegacyMinimizeKey() {
        XCTAssertEqual(TitlebarDoubleClickAction.from(actionSetting: nil, legacyMinimize: true), .minimize)
    }
}
