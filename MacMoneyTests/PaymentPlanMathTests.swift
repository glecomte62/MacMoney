import XCTest
@testable import MacMoney

final class PaymentPlanMathTests: XCTestCase {
    typealias M = PaymentPlanMath

    func testSplitPutsRoundingOnLast() {
        XCTAssertEqual(M.split(totalCents: 118_506, count: 7), [16_929, 16_929, 16_929, 16_929, 16_929, 16_929, 16_932])
        XCTAssertEqual(M.split(totalCents: 1_000, count: 1), [1_000])
        XCTAssertEqual(M.split(totalCents: 0, count: 3), [0, 0, 0])
        XCTAssertEqual(M.split(totalCents: 500, count: 0), [])
    }

    func testMonthlyDatesKeepDayOrMonthEnd() {
        XCTAssertEqual(M.monthlyDates(first: Day.make(2027, 1, 15), count: 3),
                       [Day.make(2027, 1, 15), Day.make(2027, 2, 15), Day.make(2027, 3, 15)])
        XCTAssertEqual(M.monthlyDates(first: Day.make(2027, 1, 31), count: 3),
                       [Day.make(2027, 1, 31), Day.make(2027, 2, 28), Day.make(2027, 3, 31)])
    }

    func testRebalanceSpreadsRestOnFollowingFreeRows() throws {
        let amounts = [16_929, 16_929, 16_929, 16_929]
        // 1re payée (verrouillée), la 2e passe à 30 000 : reste 67 716 − 16 929 − 30 000 = 20 787 sur 2 lignes.
        let r = try M.rebalance(amounts: amounts, locked: [0], changed: 1, newAmount: 30_000, totalCents: 67_716)
        XCTAssertEqual(r, [16_929, 30_000, 10_393, 10_394])
        XCTAssertThrowsError(try M.rebalance(amounts: amounts, locked: [0], changed: 1, newAmount: 60_000, totalCents: 67_716)) {
            XCTAssertEqual($0 as? M.RebalanceError, .exceedsRemaining)
        }
        // Dernière ligne : rien à répartir, le montant est pris tel quel.
        XCTAssertEqual(try M.rebalance(amounts: amounts, locked: [], changed: 3, newAmount: 1, totalCents: 67_716),
                       [16_929, 16_929, 16_929, 1])
    }

    func testStatus() {
        let today = Day.make(2027, 2, 1)
        XCTAssertEqual(M.status(isCancelled: true, exists: true, isPlanned: true, date: today, today: today), .cancelled)
        XCTAssertEqual(M.status(isCancelled: false, exists: false, isPlanned: false, date: today, today: today), .missing)
        XCTAssertEqual(M.status(isCancelled: false, exists: true, isPlanned: false, date: today, today: today), .paid)
        XCTAssertEqual(M.status(isCancelled: false, exists: true, isPlanned: true, date: Day.make(2027, 1, 15), today: today), .late)
        XCTAssertEqual(M.status(isCancelled: false, exists: true, isPlanned: true, date: today, today: today), .planned)
    }
}
