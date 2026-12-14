import XCTest
@testable import MacMoney

@MainActor
final class LoanDurationTests: XCTestCase {
    func testEndFromTotalCount() {
        XCTAssertEqual(LoanDuration.endMonth(first: Day.make(2023, 4, 15), count: 240), Day.make(2043, 3, 1))
        XCTAssertEqual(LoanDuration.endMonth(first: Day.make(2026, 1, 1), count: 1), Day.make(2026, 1, 1))
        XCTAssertNil(LoanDuration.endMonth(first: Day.make(2026, 1, 1), count: 0))
    }

    func testEndFromRemainingMatchesOutlook() throws {
        let today = Day.make(2026, 12, 14)
        let end = try XCTUnwrap(LoanDuration.endMonth(remaining: 3, today: today))
        XCTAssertEqual(end, Day.make(2027, 3, 1))
        XCTAssertEqual(LoanDuration.remaining(end: end, today: today), 3)
        XCTAssertEqual(LoanDuration.remaining(end: Day.make(2026, 12, 1), today: today), 0)
        XCTAssertEqual(LoanDuration.remaining(end: Day.make(2020, 1, 1), today: today), 0)
    }

    /// Le nombre de mensualités donne la fin utilisée par les graphiques de l'Accueil.
    func testCountDrivesProjection() throws {
        let a = Account(name: "Prêt fictif", kind: .loan)
        a.openingBalanceCents = -36_000
        a.loanInstallmentCount = 48
        a.loanFirstInstallmentMonth = Day.make(2024, 1, 1)
        a.loanEndMonth = LoanDuration.endMonth(first: Day.make(2024, 1, 1), count: 48)   // déc. 2027
        let p = try XCTUnwrap(LoanOutlook.project(a, today: Day.make(2026, 12, 14)))
        XCTAssertEqual(p.monthsLeft, 12)
        XCTAssertEqual(p.monthlyCents, 3_000)
        XCTAssertEqual(p.endMonth, Day.make(2027, 12, 1))
    }
}
