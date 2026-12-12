import SwiftData
import XCTest
@testable import MacMoney

@MainActor
final class CategoryAppearanceTests: XCTestCase {
    var ctx: ModelContext!

    override func setUp() async throws {
        let container = try ModelContainer(for: Schema(SchemaModels.all),
                                           configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        ctx = ModelContext(container)
    }

    func testNameGivesTheSymbol() {
        let c = MacMoney.Category(name: "Carburant"); ctx.insert(c)
        XCTAssertEqual(c.displaySymbol, "fuelpump.fill")
        XCTAssertTrue(c.isSymbolAutomatic)
    }

    func testUserChoiceWins() {
        let c = MacMoney.Category(name: "Carburant"); ctx.insert(c)
        c.symbolName = "car.fill"
        XCTAssertEqual(c.displaySymbol, "car.fill")
        XCTAssertFalse(c.isSymbolAutomatic)
    }

    func testInheritsFromParent() {
        let parent = MacMoney.Category(name: "Maison"); ctx.insert(parent)
        let child = MacMoney.Category(name: "Xyzzy", parent: parent); ctx.insert(child)
        XCTAssertEqual(child.displaySymbol, "house.fill")
        parent.symbolName = "building.fill"
        XCTAssertEqual(child.displaySymbol, "building.fill")
    }

    func testNeutralWhenNothingMatches() {
        let c = MacMoney.Category(name: "Xyzzy"); ctx.insert(c)
        XCTAssertEqual(c.displaySymbol, CategoryIcons.neutral)
    }

    func testColorIsInherited() {
        let parent = MacMoney.Category(name: "Maison"); ctx.insert(parent)
        let child = MacMoney.Category(name: "Énergie", parent: parent); ctx.insert(child)
        XCTAssertNil(child.displayColorHex)
        parent.colorHex = "27AE60"
        XCTAssertEqual(child.displayColorHex, 0x27AE60)
        child.colorHex = "C0392B"
        XCTAssertEqual(child.displayColorHex, 0xC0392B)
        child.colorHex = "pas une couleur"
        XCTAssertEqual(child.displayColorHex, 0x27AE60)
    }

    func testStored() throws {
        let c = MacMoney.Category(name: "Fictive"); ctx.insert(c)
        c.symbolName = "star.fill"
        c.colorHex = "2E86DE"
        try ctx.save()
        let fetched = try XCTUnwrap(try ctx.fetch(FetchDescriptor<MacMoney.Category>()).first)
        XCTAssertEqual(fetched.symbolName, "star.fill")
        XCTAssertEqual(fetched.colorHex, "2E86DE")
    }
}
