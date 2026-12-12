import AppKit
import SwiftData
import XCTest
@testable import MacMoney

@MainActor
final class AccountIconTests: XCTestCase {
    func png(width: Int, height: Int) -> Data {
        let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: width, pixelsHigh: height, bitsPerSample: 8,
                                   samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                                   bytesPerRow: 0, bitsPerPixel: 0)!
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        NSColor.red.setFill()
        NSRect(x: 0, y: 0, width: width, height: height).fill()
        NSGraphicsContext.restoreGraphicsState()
        return rep.representation(using: .png, properties: [:])!
    }

    func testThumbnailIsSquareAndSmall() throws {
        let big = png(width: 600, height: 300)
        let thumb = try XCTUnwrap(AccountIcon.thumbnail(from: big))
        let rep = try XCTUnwrap(NSBitmapImageRep(data: thumb))
        XCTAssertEqual(rep.pixelsWide, AccountIcon.pixels)
        XCTAssertEqual(rep.pixelsHigh, AccountIcon.pixels)
        XCTAssertLessThan(thumb.count, big.count)
        // Image plus large que haute : centrée, bandes transparentes en haut et en bas.
        XCTAssertEqual(rep.colorAt(x: AccountIcon.pixels / 2, y: 2)?.alphaComponent ?? 1, 0, accuracy: 0.01)
        XCTAssertEqual(rep.colorAt(x: AccountIcon.pixels / 2, y: AccountIcon.pixels / 2)?.alphaComponent ?? 0, 1, accuracy: 0.01)
    }

    func testUnreadableImage() {
        XCTAssertNil(AccountIcon.thumbnail(from: Data("pas une image".utf8)))
        XCTAssertNil(AccountIcon.thumbnail(from: Data()))
    }

    func testStoredOnAccount() throws {
        let container = try ModelContainer(for: Schema(SchemaModels.all), configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        let ctx = container.mainContext
        let a = Account(name: "Courant fictif", kind: .checking); ctx.insert(a)
        a.iconImageData = AccountIcon.thumbnail(from: png(width: 40, height: 40))
        try ctx.save()
        XCTAssertNotNil(a.iconImageData)
        XCTAssertTrue(a.hasIconImage)
        a.iconImageData = nil
        XCTAssertFalse(a.hasIconImage)
    }

    func testSymbolChoicesStartWithAccountSymbolsWithoutDuplicates() {
        let all = AccountIcon.symbolChoices(search: "")
        XCTAssertEqual(all.first, "building.columns.fill")
        XCTAssertEqual(Set(all).count, all.count)
        XCTAssertTrue(all.count > 150)
        XCTAssertTrue(AccountIcon.symbolChoices(search: "voiture").contains("car.fill"))
        XCTAssertTrue(AccountIcon.symbolChoices(search: "banque").contains("building.columns.fill"))
    }
}
