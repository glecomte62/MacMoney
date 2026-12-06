import XCTest
@testable import Comptes95

final class PayeeCompleterTests: XCTestCase {
    let names: [(String, Int)] = [("Supermarché du coin", 40), ("Superette", 3), ("Garage Martin", 5),
                                  ("Pharmacie centrale", 9), ("Le Super Café", 12)]

    func testPrefixFirstThenContains() {
        XCTAssertEqual(PayeeCompleter.suggestions("sup", in: names),
                       ["Supermarché du coin", "Superette", "Le Super Café"])
    }

    func testAccentAndCaseInsensitive() {
        XCTAssertEqual(PayeeCompleter.suggestions("PHARMA", in: names), ["Pharmacie centrale"])
        XCTAssertEqual(PayeeCompleter.suggestions("supermarche", in: names), ["Supermarché du coin"])
    }

    func testEmptyAndLimit() {
        XCTAssertEqual(PayeeCompleter.suggestions("", in: names), [])
        XCTAssertEqual(PayeeCompleter.suggestions("e", in: names, limit: 2).count, 2)
    }

    func testTieBrokenByName() {
        let n: [(String, Int)] = [("Bravo", 1), ("Alpha", 1)]
        XCTAssertEqual(PayeeCompleter.suggestions("a", in: n), ["Alpha", "Bravo"])
    }
}
