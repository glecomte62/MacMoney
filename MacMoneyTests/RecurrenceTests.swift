import XCTest
@testable import MacMoney

final class RecurrenceTests: XCTestCase {
    func testMonthlyKeepsEndOfMonth() {
        let r = Recurrence(first: Day.make(2026, 1, 31), unit: .month, every: 1, count: nil)
        XCTAssertEqual(r.date(at: 1), Day.make(2026, 2, 28))
        XCTAssertEqual(r.date(at: 2), Day.make(2026, 3, 31))
        XCTAssertEqual(r.date(at: 12), Day.make(2027, 1, 31))
    }

    func testOtherUnits() {
        XCTAssertEqual(Recurrence(first: Day.make(2026, 3, 1), unit: .week, every: 2, count: nil).date(at: 1), Day.make(2026, 3, 15))
        XCTAssertEqual(Recurrence(first: Day.make(2026, 3, 1), unit: .day, every: 10, count: nil).date(at: 3), Day.make(2026, 3, 31))
        XCTAssertEqual(Recurrence(first: Day.make(2024, 2, 29), unit: .year, every: 1, count: nil).date(at: 1), Day.make(2025, 2, 28))
        XCTAssertEqual(Recurrence(first: Day.make(2026, 1, 15), unit: .month, every: 3, count: nil).date(at: 2), Day.make(2026, 7, 15))
    }

    func testIndicesAndCount() {
        let r = Recurrence(first: Day.make(2026, 1, 10), unit: .month, every: 1, count: 4)
        XCTAssertEqual(r.indices(from: 1, through: Day.make(2026, 12, 31)), [1, 2, 3])
        XCTAssertEqual(r.indices(from: 0, through: Day.make(2026, 2, 9)), [0])
        XCTAssertTrue(r.isFinished(next: 4))
        XCTAssertEqual(r.remainingLabel(next: 1), "3 restantes")
        XCTAssertEqual(r.remainingLabel(next: 3), "1 restante")
        XCTAssertEqual(r.remainingLabel(next: 4), "terminée")
    }

    func testOnce() {
        let r = Recurrence(first: Day.make(2026, 5, 2), unit: .month, every: 0, count: nil)
        XCTAssertEqual(r.indices(from: 0, through: Day.make(2027, 1, 1)), [0])
        XCTAssertTrue(r.isFinished(next: 1))
        XCTAssertEqual(r.label, "Une fois")
        XCTAssertEqual(r.firstIndex(onOrAfter: Day.make(2026, 6, 1)), 1)
    }

    func testFirstIndexOnOrAfter() {
        let r = Recurrence(first: Day.make(2020, 1, 5), unit: .month, every: 1, count: nil)
        XCTAssertEqual(r.firstIndex(onOrAfter: Day.make(2020, 1, 5)), 0)
        XCTAssertEqual(r.firstIndex(onOrAfter: Day.make(2026, 12, 12)), 84)   // 5 janv. 2027
        XCTAssertEqual(r.date(at: 84), Day.make(2027, 1, 5))
    }

    func testLabels() {
        XCTAssertEqual(Recurrence(first: Date(), unit: .month, every: 1, count: nil).label, "Tous les mois")
        XCTAssertEqual(Recurrence(first: Date(), unit: .week, every: 2, count: nil).label, "Toutes les 2 semaines")
        XCTAssertEqual(Recurrence(first: Date(), unit: .year, every: 1, count: nil).label, "Tous les ans")
        XCTAssertEqual(RecurrenceUnit(iCompta: 2), .month)
        XCTAssertNil(RecurrenceUnit(iCompta: 9))
    }
}
