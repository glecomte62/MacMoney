import SwiftData
import XCTest
@testable import MacMoney

@MainActor
final class LoanOutlookTests: XCTestCase {
    var ctx: ModelContext!

    override func setUp() async throws {
        let container = try ModelContainer(for: Schema(SchemaModels.all),
                                           configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        ctx = ModelContext(container)
    }

    func add(_ a: Account, _ cents: Int, _ date: Date, planned: Bool = false) {
        let t = Transaction(account: a, date: date, payee: "Fictif"); ctx.insert(t)
        t.setSplits([(cents, nil, "")])
        t.isPlanned = planned
    }

    func testEstimatedFromLastSixMonthsOfRepayments() throws {
        let a = Account(name: "Prêt fictif", kind: .loan); ctx.insert(a)
        a.openingBalanceCents = -100_000
        // 3 mois de remboursements de 10 000 (le mois d'octobre en a deux de 5 000), plus une vieille et une prévue.
        add(a, 10_000, Day.make(2026, 9, 5))
        add(a, 5_000, Day.make(2026, 10, 5)); add(a, 5_000, Day.make(2026, 10, 20))
        add(a, 10_000, Day.make(2026, 11, 5))
        add(a, 99_000, Day.make(2025, 1, 5))           // hors des 6 mois : compte dans le solde, pas dans l'estimation
        add(a, 10_000, Day.make(2026, 12, 20), planned: true)
        // Solde : -100 000 + 30 000 + 99 000 = 29 000 positif → plus rien dû.
        XCTAssertNil(LoanOutlook.project(a, today: Day.make(2026, 12, 13)))

        a.openingBalanceCents = -200_000                 // reste dû : 71 000
        let p = try XCTUnwrap(LoanOutlook.project(a, today: Day.make(2026, 12, 13)))
        XCTAssertTrue(p.isEstimated)
        XCTAssertEqual(p.remainingCents, 71_000)
        XCTAssertEqual(p.monthlyCents, 10_000)
        XCTAssertEqual(p.monthsLeft, 8)                  // 7 × 10 000 + 1 000
        XCTAssertEqual(p.points.first?.month, Day.make(2027, 1, 1))
        XCTAssertEqual(p.points.last?.paymentCents, 1_000)
        XCTAssertEqual(p.points.last?.remainingCents, 0)
        XCTAssertEqual(p.endMonth, Day.make(2027, 8, 1))
    }

    func testNoHistoryGivesNoDuration() throws {
        let a = Account(name: "Prêt fictif", kind: .loan); ctx.insert(a)
        a.openingBalanceCents = -50_000
        let p = try XCTUnwrap(LoanOutlook.project(a, today: Day.make(2026, 12, 13)))
        XCTAssertEqual(p.monthlyCents, 0)
        XCTAssertNil(p.endMonth)
        XCTAssertTrue(p.points.isEmpty)
    }

    func testExactWithLoanTerms() throws {
        let a = Account(name: "Prêt fictif", kind: .loan); ctx.insert(a)
        let terms = LoanParameters(principalCents: 300_000, annualRateMillis: 12_000, months: 3,
                                   firstDueDate: Day.make(2027, 1, 15), offerPaymentCents: 102_007)
        ctx.insert(LoanTerms(account: a, parameters: terms))
        let p = try XCTUnwrap(LoanOutlook.project(a, today: Day.make(2027, 1, 20)))
        XCTAssertFalse(p.isEstimated)
        XCTAssertEqual(p.monthsLeft, 2)
        XCTAssertEqual(p.monthlyCents, 102_007)
        XCTAssertEqual(p.remainingCents, 300_000 - (102_007 - 3_000))
        XCTAssertEqual(p.endMonth, Day.make(2027, 3, 1))
        XCTAssertEqual(p.points.last?.remainingCents, 0)
    }

    func testProjectionsKeepOrderColorsAndChargeCells() {
        let a = Account(name: "B prêt", kind: .loan); ctx.insert(a); a.order = 1; a.openingBalanceCents = -20_000
        let b = Account(name: "A prêt", kind: .loan); ctx.insert(b); b.order = 0; b.openingBalanceCents = -10_000
        let hidden = Account(name: "Caché", kind: .loan); ctx.insert(hidden); hidden.hidden = true; hidden.openingBalanceCents = -1
        let courant = Account(name: "Courant", kind: .checking); ctx.insert(courant); courant.openingBalanceCents = -5
        add(a, 10_000, Day.make(2026, 12, 1))   // a : reste 10 000 → 1 mois
        add(b, 5_000, Day.make(2026, 12, 1))    // b : reste 5 000 → 1 mois
        let list = LoanOutlook.projections([a, b, hidden, courant], today: Day.make(2026, 12, 13))
        XCTAssertEqual(list.map(\.name), ["A prêt", "B prêt"])
        XCTAssertEqual(list.map(\.colorIndex), [0, 1])
        let cells = LoanOutlook.charge(list)
        XCTAssertEqual(cells.count, 2)
        XCTAssertEqual(cells.reduce(0) { $0 + $1.paymentCents }, 15_000)
    }

    func testEndMonthSpreadsRemainingEvenly() throws {
        let a = Account(name: "Prêt fictif", kind: .loan); ctx.insert(a)
        a.openingBalanceCents = -100_001
        add(a, 10_000, Day.make(2026, 11, 5))            // l'historique serait 10 000/mois : la fin saisie l'emporte
        a.loanEndMonth = Day.make(2027, 3, 1)            // janv., févr., mars → 3 mois pour 90 001
        let p = try XCTUnwrap(LoanOutlook.project(a, today: Day.make(2026, 12, 13)))
        XCTAssertTrue(p.isEstimated)
        XCTAssertTrue(p.hasEndMonth)
        XCTAssertEqual(p.monthsLeft, 3)
        XCTAssertEqual(p.monthlyCents, 30_000)
        XCTAssertEqual(p.points.map(\.paymentCents), [30_000, 30_000, 30_001])
        XCTAssertEqual(p.points.last?.remainingCents, 0)
        XCTAssertEqual(p.endMonth, Day.make(2027, 3, 1))

        a.loanEndMonth = Day.make(2026, 12, 1)           // fin passée ou ce mois-ci : retour à l'estimation
        let q = try XCTUnwrap(LoanOutlook.project(a, today: Day.make(2026, 12, 13)))
        XCTAssertFalse(q.hasEndMonth)
        XCTAssertEqual(q.monthlyCents, 10_000)
    }

    func testEndMonthWithoutHistory() throws {
        let a = Account(name: "Prêt fictif", kind: .loan); ctx.insert(a)
        a.openingBalanceCents = -24_000
        a.loanEndMonth = Day.make(2028, 12, 1)
        let p = try XCTUnwrap(LoanOutlook.project(a, today: Day.make(2026, 12, 13)))
        XCTAssertEqual(p.monthsLeft, 24)
        XCTAssertEqual(p.monthlyCents, 1_000)
    }
}
