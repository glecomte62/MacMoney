import XCTest
@testable import Comptes95

final class MoneyTests: XCTestCase {
    func testFormat() {
        XCTAssertEqual(Money.format(0), "0,00")
        XCTAssertEqual(Money.format(8420), "84,20")
        XCTAssertEqual(Money.format(-31250), "-312,50")
        XCTAssertEqual(Money.format(123456789), "1\u{00A0}234\u{00A0}567,89")
        XCTAssertEqual(Money.format(-5), "-0,05")
    }

    func testFormatWithCurrency() {
        XCTAssertEqual(Money.format(245000, currency: true), "2\u{00A0}450,00\u{00A0}€")
    }

    func testParseUserInput() {
        XCTAssertEqual(Money.parse("84,20"), 8420)
        XCTAssertEqual(Money.parse("84.20"), 8420)
        XCTAssertEqual(Money.parse(" 1 234,5 "), 123450)
        XCTAssertEqual(Money.parse("1\u{00A0}234,56"), 123456)
        XCTAssertEqual(Money.parse("1.234,56"), 123456)
        XCTAssertEqual(Money.parse("1,234.56"), 123456)
        XCTAssertEqual(Money.parse("-12"), -1200)
        XCTAssertEqual(Money.parse("12 €"), 1200)
        XCTAssertNil(Money.parse(""))
        XCTAssertNil(Money.parse("abc"))
        XCTAssertNil(Money.parse("1,2,3"))
    }

    func testParseDecimalString() {
        // format stocké par iCompta : point décimal, signe éventuel
        XCTAssertEqual(Money.cents(decimalString: "-9.99"), -999)
        XCTAssertEqual(Money.cents(decimalString: "12345"), 1234500)
        XCTAssertEqual(Money.cents(decimalString: "0.005"), 1)     // arrondi bancaire au plus proche
        XCTAssertEqual(Money.cents(decimalString: "-0.005"), -1)
        XCTAssertNil(Money.cents(decimalString: nil))
        XCTAssertNil(Money.cents(decimalString: ""))
        XCTAssertNil(Money.cents(decimalString: "x"))
    }
}
