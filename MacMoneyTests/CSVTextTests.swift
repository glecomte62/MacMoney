import XCTest
@testable import MacMoney

final class CSVTextTests: XCTestCase {
    func testParseQuotesAndNewlines() {
        let text = "Date;Libellé;Montant\r\n05/12/2026;\"Boulangerie; fictive\";-6,40\r\n\r\n06/12/2026;\"Dit \"\"bonjour\"\"\nsur deux lignes\";12,00\n"
        let rows = CSVText.parse(text, separator: ";")
        XCTAssertEqual(rows.count, 3)
        XCTAssertEqual(rows[0], ["Date", "Libellé", "Montant"])
        XCTAssertEqual(rows[1], ["05/12/2026", "Boulangerie; fictive", "-6,40"])
        XCTAssertEqual(rows[2][1], "Dit \"bonjour\"\nsur deux lignes")
        XCTAssertEqual(rows[2][2], "12,00")
    }

    func testLastLineWithoutNewlineAndSpaces() {
        XCTAssertEqual(CSVText.parse("a ; b\n1 ;2", separator: ";"), [["a", "b"], ["1", "2"]])
    }

    func testGuessSeparator() {
        XCTAssertEqual(CSVText.guessSeparator("a;b;c\n1;2,5;3\n4;5,5;6"), ";")
        XCTAssertEqual(CSVText.guessSeparator("a,b,c\n1,2,3"), ",")
        XCTAssertEqual(CSVText.guessSeparator("a\tb\tc\n1\t2\t3"), "\t")
    }

    func testDecode() {
        XCTAssertEqual(CSVText.decode(Data([0xEF, 0xBB, 0xBF] + Array("Café".utf8))), "Café")
        XCTAssertEqual(CSVText.decode(Data([0x43, 0x61, 0x66, 0xE9])), "Café")   // Windows-1252
    }
}
