import AppKit
import XCTest
@testable import MacMoney

final class SymbolCatalogTests: XCTestCase {
    func testEverySymbolExistsOnce() {
        let symbols = SymbolCatalog.entries.map(\.symbol)
        XCTAssertGreaterThanOrEqual(symbols.count, 180)
        XCTAssertEqual(Set(symbols).count, symbols.count, "doublons")
        for s in symbols { XCTAssertNotNil(NSImage(systemSymbolName: s, accessibilityDescription: nil), s) }
    }

    func testKeywordSymbolsAreOffered() {
        let offered = Set(SymbolCatalog.entries.map(\.symbol))
        for (_, s) in CategoryIcons.keywords { XCTAssertTrue(offered.contains(s), s) }
        XCTAssertTrue(offered.contains(CategoryIcons.neutral))
    }

    func testEmptySearchGivesAll() {
        XCTAssertEqual(SymbolCatalog.search(""), SymbolCatalog.entries.map(\.symbol))
        XCTAssertEqual(SymbolCatalog.search("   "), SymbolCatalog.entries.map(\.symbol))
    }

    func testSearchInFrench() {
        XCTAssertTrue(SymbolCatalog.search("voiture").contains("car.fill"))
        XCTAssertTrue(SymbolCatalog.search("ÉNERGIE").contains("bolt.fill"))
        XCTAssertTrue(SymbolCatalog.search("avion").contains("airplane"))
        XCTAssertTrue(SymbolCatalog.search("fuelpump").contains("fuelpump.fill"))   // nom du symbole
        XCTAssertTrue(SymbolCatalog.search("xyzzy").isEmpty)
    }

    func testAllWordsMustMatch() {
        let r = SymbolCatalog.search("chien animal")
        XCTAssertTrue(r.contains("dog.fill"))
        XCTAssertFalse(r.contains("cat.fill"))
    }
}
