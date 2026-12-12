import AppKit
import XCTest
@testable import MacMoney

final class CategoryIconsTests: XCTestCase {
    func testCommonNames() {
        XCTAssertEqual(CategoryIcons.symbol(forName: "Alimentation"), "cart.fill")
        XCTAssertEqual(CategoryIcons.symbol(forName: "Électricité"), "bolt.fill")
        XCTAssertEqual(CategoryIcons.symbol(forName: "Impôts"), "building.columns.fill")
        XCTAssertEqual(CategoryIcons.symbol(forName: "ULM"), "airplane")
        XCTAssertEqual(CategoryIcons.symbol(forName: "Salaire"), "banknote.fill")
        XCTAssertEqual(CategoryIcons.symbol(forName: "Divers"), "square.grid.2x2.fill")
    }

    func testAccentsAndCaseAreIgnored() {
        XCTAssertEqual(CategoryIcons.symbol(forName: "SUPERMARCHÉ"), "cart.fill")
        XCTAssertEqual(CategoryIcons.symbol(forName: "electricite"), "bolt.fill")
        XCTAssertEqual(CategoryIcons.symbol(forName: "Péage"), "road.lanes")
    }

    func testPluralsMatch() {
        XCTAssertEqual(CategoryIcons.symbol(forName: "Restaurants"), "fork.knife")
        XCTAssertEqual(CategoryIcons.symbol(forName: "Cadeaux"), "gift.fill")
        XCTAssertEqual(CategoryIcons.symbol(forName: "Travaux"), "hammer.fill")
    }

    func testWholeWordsOnly() {
        XCTAssertNil(CategoryIcons.symbol(forName: "Gazette"))     // pas « gaz »
        XCTAssertNil(CategoryIcons.symbol(forName: "Barbecue"))    // pas « bar »
        XCTAssertNil(CategoryIcons.symbol(forName: "Xyzzy"))
        XCTAssertNil(CategoryIcons.symbol(forName: ""))
    }

    func testTableOrderDecides() {
        XCTAssertEqual(CategoryIcons.symbol(forName: "Frais de carburant"), "fuelpump.fill")
        XCTAssertEqual(CategoryIcons.symbol(forName: "Frais bancaires"), "building.columns")
        XCTAssertEqual(CategoryIcons.symbol(forName: "Assurance voiture"), "shield.lefthalf.filled")
        XCTAssertEqual(CategoryIcons.symbol(forName: "Voiture : entretien"), "wrench.and.screwdriver.fill")
    }

    func testWords() {
        XCTAssertEqual(CategoryIcons.words("Frais d'Électricité"), ["frai", "d", "electricite"])
        XCTAssertEqual(CategoryIcons.words("Bus"), ["bus"])
    }

    func testEverySymbolExists() {
        XCTAssertGreaterThanOrEqual(CategoryIcons.keywords.count, 100)
        for (keyword, symbol) in CategoryIcons.keywords {
            XCTAssertNotNil(NSImage(systemSymbolName: symbol, accessibilityDescription: nil), "\(keyword) → \(symbol)")
        }
        XCTAssertNotNil(NSImage(systemSymbolName: CategoryIcons.neutral, accessibilityDescription: nil))
    }
}
