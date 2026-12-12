import SwiftData
import SwiftUI
import XCTest
@testable import MacMoney

@MainActor
final class AccountAppearanceTests: XCTestCase {
    var ctx: ModelContext!

    override func setUp() async throws {
        let container = try ModelContainer(for: Schema(SchemaModels.all),
                                           configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        ctx = ModelContext(container)
    }

    func testNewAccountHasUniqueKey() {
        let a = Account(name: "A fictif", kind: .checking)
        let b = Account(name: "B fictif", kind: .checking)
        XCTAssertFalse(a.key.isEmpty)
        XCTAssertNotEqual(a.key, b.key)
    }

    func testAssignMissingKeys() throws {
        let a = Account(name: "A fictif", kind: .checking); ctx.insert(a)
        let b = Account(name: "B fictif", kind: .savings); ctx.insert(b)
        a.key = ""; b.key = ""
        try ctx.save()
        XCTAssertEqual(try AccountStore.assignMissingKeys(context: ctx), 2)
        XCTAssertFalse(a.key.isEmpty)
        XCTAssertNotEqual(a.key, b.key)
        XCTAssertEqual(try AccountStore.assignMissingKeys(context: ctx), 0)
    }

    func testDisplaySymbolAndColor() {
        let a = Account(name: "A fictif", kind: .savings, order: 1)
        XCTAssertEqual(a.displaySymbol, AccountKind.savings.symbol)
        XCTAssertEqual(a.displayColorHex, AccountPalette.defaults[1])
        a.symbolName = "car.fill"
        a.colorHex = "C0392B"
        XCTAssertEqual(a.displaySymbol, "car.fill")
        XCTAssertEqual(a.displayColorHex, 0xC0392B)
        a.colorHex = "pas une couleur"
        XCTAssertEqual(a.displayColorHex, AccountPalette.defaults[1])
    }

    func testHexParseAndFormat() {
        XCTAssertEqual(Hex.parse("2E86DE"), 0x2E86DE)
        XCTAssertEqual(Hex.parse("#2e86de"), 0x2E86DE)
        XCTAssertNil(Hex.parse("2E86D"))
        XCTAssertNil(Hex.parse("GG0000"))
        XCTAssertEqual(Hex.format(0x00A0FF), "00A0FF")
    }

    func testHexFromColorRoundTrip() {
        XCTAssertEqual(Hex.from(Color(hex: 0x2E86DE)), 0x2E86DE)
    }
}
