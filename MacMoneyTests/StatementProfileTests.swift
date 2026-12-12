import XCTest
@testable import MacMoney

final class StatementProfileTests: XCTestCase {
    let header = ["Numéro de séquence", "Date d'exécution", "Date valeur", "Montant", "Devise du compte",
                  "Nom de la contrepartie contient", "Contrepartie", "Communication"]

    func testGuessFromHeaders() {
        let p = StatementProfile.guess([header, ["2026-0001", "05/12/2026", "05/12/2026", "-6,40", "EUR",
                                                 "BOULANGERIE FICTIVE", "BE00 0000 0000 0000", "Pain"]], separator: ";")
        XCTAssertTrue(p.hasHeader)
        XCTAssertEqual(p.separator, ";")
        XCTAssertEqual(p.dateColumn, 1)
        XCTAssertEqual(p.amountColumn, 3)
        XCTAssertEqual(p.payeeColumns, [5])
        XCTAssertEqual(p.memoColumns, [7])
        XCTAssertEqual(p.referenceColumn, 0)
    }

    func testGuessDebitCredit() {
        let p = StatementProfile.guess([["Date", "Libellé", "Débit", "Crédit"], ["05/12/2026", "Café fictif", "2,50", ""]], separator: ";")
        XCTAssertNil(p.amountColumn)
        XCTAssertEqual(p.debitColumn, 2)
        XCTAssertEqual(p.creditColumn, 3)
        XCTAssertEqual(p.payeeColumns, [1])
        XCTAssertEqual(p.dateColumn, 0)
    }

    func testGuessDutchHeaders() {
        let p = StatementProfile.guess([["Volgnummer", "Uitvoeringsdatum", "Bedrag", "Naam tegenpartij", "Mededeling"]], separator: ";")
        XCTAssertEqual(p.dateColumn, 1)
        XCTAssertEqual(p.amountColumn, 2)
        XCTAssertEqual(p.payeeColumns, [3])
        XCTAssertEqual(p.memoColumns, [4])
        XCTAssertEqual(p.referenceColumn, 0)
    }

    func testGuessWithoutHeader() {
        let rows = [["05/12/2026", "Boulangerie fictive du coin", "-6,40"], ["06/12/2026", "Salaire fictif", "1.500,00"]]
        let p = StatementProfile.guess(rows, separator: ";")
        XCTAssertFalse(p.hasHeader)
        XCTAssertEqual(p.dateColumn, 0)
        XCTAssertEqual(p.amountColumn, 2)
        XCTAssertEqual(p.payeeColumns, [1])
    }

    func testLines() {
        var p = StatementProfile.guess([header], separator: ";")
        let rows = [header,
                    ["2026-0001", "05/12/2026", "", "-6,40", "EUR", "BOULANGERIE  FICTIVE", "", "Pain"],
                    ["2026-0002", "pas une date", "", "1,00", "EUR", "X", "", ""],
                    ["2026-0003", "06/12/26", "", "1.500,00 EUR", "EUR", "Employeur fictif", "", "Salaire"],
                    ["2026-0004", "07/12/2026", "", "0,00", "EUR", "Nul", "", ""]]
        let r = StatementProfile.lines(rows, profile: p)
        XCTAssertEqual(r.skipped, 2)
        XCTAssertEqual(r.lines, [
            ImportLine(date: Day.make(2026, 12, 5), amountCents: -640, payee: "BOULANGERIE FICTIVE", memo: "Pain", reference: "2026-0001"),
            ImportLine(date: Day.make(2026, 12, 6), amountCents: 150_000, payee: "Employeur fictif", memo: "Salaire", reference: "2026-0003"),
        ])
        p.amountColumn = nil
        p.debitColumn = 3
        XCTAssertEqual(StatementProfile.lines(rows, profile: p).lines.first?.amountCents, -640)
    }

    func testDates() {
        XCTAssertEqual(StatementProfile.parseDate("2026-12-05", order: .dayMonthYear), Day.make(2026, 12, 5))
        XCTAssertEqual(StatementProfile.parseDate("2026-12-05T10:00:00", order: .dayMonthYear), Day.make(2026, 12, 5))
        XCTAssertEqual(StatementProfile.parseDate("05.12.2026", order: .dayMonthYear), Day.make(2026, 12, 5))
        XCTAssertEqual(StatementProfile.parseDate("12/05/2026", order: .monthDayYear), Day.make(2026, 12, 5))
        XCTAssertNil(StatementProfile.parseDate("31/02/2026", order: .dayMonthYear))
        XCTAssertNil(StatementProfile.parseDate("", order: .dayMonthYear))
        XCTAssertNil(StatementProfile.parseDate("-6,40", order: .dayMonthYear))
    }

    func testSaveLoad() {
        let d = UserDefaults(suiteName: "mm-profile-\(UUID().uuidString)")!
        var p = StatementProfile()
        p.dateColumn = 3
        p.save(forAccount: "k1", defaults: d)
        XCTAssertEqual(StatementProfile.load(forAccount: "k1", defaults: d), p)
        XCTAssertNil(StatementProfile.load(forAccount: "k2", defaults: d))
    }
}
