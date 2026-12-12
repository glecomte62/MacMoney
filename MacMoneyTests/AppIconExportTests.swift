import AppKit
import XCTest
@testable import MacMoney

@MainActor
final class AppIconExportTests: XCTestCase {
    func testPNGSizes() throws {
        for size in [16, 32, 128, 1024] {
            let data = try XCTUnwrap(AppIconExport.png(size: size), "\(size)")
            let rep = try XCTUnwrap(NSBitmapImageRep(data: data))
            XCTAssertEqual(rep.pixelsWide, size)
            XCTAssertEqual(rep.pixelsHigh, size)
        }
    }

    func testSlotsCoverTheMacSet() {
        XCTAssertEqual(AppIconExport.slots.count, 10)
        XCTAssertEqual(Set(AppIconExport.slots.map(\.file)).count, 10)
        XCTAssertEqual(AppIconExport.slots.map(\.pixels).max(), 1024)
    }

    /// Lancé par scripts/make-icon.sh (variable MM_ICON_OUT) ; ignoré sinon.
    func testExport() throws {
        guard let out = ProcessInfo.processInfo.environment["MM_ICON_OUT"] else { throw XCTSkip("MM_ICON_OUT non défini") }
        try AppIconExport.write(to: URL(fileURLWithPath: out))
    }
}
