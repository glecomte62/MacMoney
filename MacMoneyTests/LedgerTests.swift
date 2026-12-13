import XCTest
@testable import MacMoney

final class LedgerTests: XCTestCase {
    typealias E = Ledger.Entry
    let a = UUID(), b = UUID(), c = UUID(), d = UUID()

    func entries() -> [E] {
        [
            E(id: c, date: Day.make(2026, 12, 5), sortIndex: 0, amountCents: -9600, status: .none),
            E(id: a, date: Day.make(2026, 12, 2), sortIndex: 1, amountCents: -8420, status: .cleared),
            E(id: b, date: Day.make(2026, 12, 2), sortIndex: 0, amountCents: 245000, status: .reconciled),
            E(id: d, date: Day.make(2027, 1, 10), sortIndex: 0, amountCents: -1000, status: .none),
        ]
    }

    func testSortedByDateThenIndex() {
        XCTAssertEqual(Ledger.sorted(entries()).map(\.id), [b, a, c, d])
    }

    func testRunningBalances() {
        let r = Ledger.runningBalances(opening: 200000, entries: entries())
        XCTAssertEqual(r[b], 445000)
        XCTAssertEqual(r[a], 436580)
        XCTAssertEqual(r[c], 426980)
        XCTAssertEqual(r[d], 425980)
    }

    func testBalances() {
        let s = Ledger.summary(opening: 200000, entries: entries(), today: Day.make(2026, 12, 6))
        XCTAssertEqual(s.final, 425980)
        XCTAssertEqual(s.today, 426980)          // l'opération de janvier est future
        XCTAssertEqual(s.cleared, 436580)        // pointées + rapprochées
        XCTAssertEqual(s.unclearedCount, 2)
    }

    func testPlannedPastExcludedFromToday() {
        var list = entries()
        list.append(E(id: UUID(), date: Day.make(2026, 12, 4), sortIndex: 0, amountCents: -5000, status: .none, isPlanned: true))
        let s = Ledger.summary(opening: 200000, entries: list, today: Day.make(2026, 12, 6))
        XCTAssertEqual(s.today, 426980)          // prévue passée non validée : hors du solde du jour
        XCTAssertEqual(s.final, 420980)          // mais dans le solde final projeté
        XCTAssertEqual(s.unclearedCount, 2)      // et pas « à pointer »
        let planned = list.last!.id
        let real = Ledger.runningBalances(opening: 200000, entries: list, includePlanned: false)
        XCTAssertEqual(real[c], 426980)          // l'échéance du 4 ne pèse pas sur le cumul réel
        XCTAssertEqual(real[planned], 436580)
        XCTAssertEqual(Ledger.runningBalances(opening: 200000, entries: list)[c], 421980)
    }

    func testEmpty() {
        let s = Ledger.summary(opening: 500, entries: [], today: Day.make(2026, 1, 1))
        XCTAssertEqual(s.final, 500); XCTAssertEqual(s.today, 500); XCTAssertEqual(s.cleared, 500)
    }
}
