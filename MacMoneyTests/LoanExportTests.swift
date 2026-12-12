import XCTest
@testable import MacMoney

final class LoanExportTests: XCTestCase {
    func testCSV() {
        let p = LoanParameters(principalCents: 300_000, annualRateMillis: 12_000, months: 3,
                               firstDueDate: Day.make(2027, 1, 15), offerPaymentCents: 102_007,
                               insuranceMode: .fixed, insuranceValue: 2_500)
        let rows = Amortization.schedule(p).installments
        let expected = "\u{FEFF}N°;Date;Mensualité;Capital;Intérêts;Assurance;Total;Capital restant dû\n"
            + "1;15/01/2027;1020,07;990,07;30,00;25,00;1045,07;2009,93\n"
            + "2;15/02/2027;1020,07;999,97;20,10;25,00;1045,07;1009,96\n"
            + "3;15/03/2027;1020,06;1009,96;10,10;25,00;1045,06;0,00\n"
        XCTAssertEqual(LoanExport.csv(rows), expected)
    }

    func testPlainAmounts() {
        XCTAssertEqual(LoanExport.plain(0), "0,00")
        XCTAssertEqual(LoanExport.plain(5), "0,05")
        XCTAssertEqual(LoanExport.plain(123_456_789), "1234567,89")
        XCTAssertEqual(LoanExport.plain(-1_050), "-10,50")
    }
}
