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
        XCTAssertEqual(Money.cents(decimalString: "0.005"), 1)     // arrondi au plus proche, 0,5 loin de zéro
        XCTAssertEqual(Money.cents(decimalString: "-0.005"), -1)
        XCTAssertNil(Money.cents(decimalString: nil))
        XCTAssertNil(Money.cents(decimalString: ""))
        XCTAssertNil(Money.cents(decimalString: "x"))
    }

    func testParseRejectsOverflowAndZeroGroups() {
        XCTAssertNil(Money.parse("99999999999999999999"))
        XCTAssertNil(Money.parse("92233720368547759,00"))
        XCTAssertNil(Money.parse("0.125"))
        XCTAssertNil(Money.parse("01.234"))
        XCTAssertEqual(Money.parse("0,5"), 50)
    }

    func testCentsRejectsInvalidAndHuge() {
        XCTAssertNil(Money.cents(decimalString: "1-2"))
        XCTAssertNil(Money.cents(decimalString: "1.2.3"))
        XCTAssertNil(Money.cents(decimalString: "."))
        XCTAssertNil(Money.cents(decimalString: "99999999999999999999"))
        XCTAssertNil(Money.cents(decimalString: "-99999999999999999999.5"))
        XCTAssertEqual(Money.cents(decimalString: "+1.50"), 150)
        XCTAssertNil(Money.cents(decimalString: "1.5\n2"))
        XCTAssertEqual(Money.cents(decimalString: "1.50\n"), 150)
    }
}
