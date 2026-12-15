import XCTest
@testable import MacMoney

final class DebtRatioTests: XCTestCase {
    func e(_ m: Int, _ amount: Int, _ path: [String]) -> ReportEntry {
        ReportEntry(date: Day.make(2026, m, 10), amountCents: amount, kind: .expense, root: path[0], sub: nil,
                    payee: "Fictif", account: "Courant fictif", path: path)
    }

    func testAverageOverLastThreeCompleteMonths() {
        var entries: [ReportEntry] = []
        for m in 9...11 {
            entries += [e(m, 250_000, ["SALAIRE / PENSION", "Salaire"]), e(m, 50_000, ["SALAIRE / PENSION", "Pension"]),
                        e(m, 19_178, ["FRAIS DE MISSION", "Séminaire"]), e(m, 2_810, ["Avances à récupérer"]),
                        e(m, -60_000, ["CREDITS & EMPRUNTS", "Espace"]),
                        e(m, -10_000, ["CREDITS & EMPRUNTS", "Intérêts"]), e(m, -30_000, [Reports.loanRepayment]),
                        e(m, -50_000, ["COURSES"]), e(m, 20_000, [Reports.transfers])]
        }
        entries.append(e(12, 999_999, ["SALAIRE"]))   // mois en cours : ignoré
        entries.append(e(8, -999_999, [Reports.loanRepayment]))   // trop ancien
        let r = DebtRatio.compute(entries, today: Day.make(2026, 12, 15))
        XCTAssertEqual(r.months.map(\.month), [9, 10, 11])
        XCTAssertEqual(r.paymentsCents, 100_000)
        XCTAssertEqual(r.incomeCents, 300_000)
        XCTAssertEqual(r.percent, 33)
        XCTAssertEqual(DebtRatio.level(33), .low)
        XCTAssertEqual(DebtRatio.level(38), .medium)
        XCTAssertEqual(DebtRatio.level(41), .high)
        XCTAssertNil(DebtRatio.compute([], today: Day.make(2026, 12, 15)).percent)
    }
}
