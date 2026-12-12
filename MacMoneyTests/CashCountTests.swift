import SwiftData
import XCTest
@testable import MacMoney

@MainActor
final class CashCountTests: XCTestCase {
    func testStoredWithAccountAndLatest() throws {
        let container = try ModelContainer(for: Schema(SchemaModels.all),
                                           configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        let ctx = ModelContext(container)
        let cash = Account(name: "Portefeuille fictif", kind: .cash); ctx.insert(cash)
        ctx.insert(CashCount(account: cash, date: Day.make(2027, 1, 5), counts: [2_000: 1], balanceCents: 2_500))
        let last = CashCount(account: cash, date: Day.make(2027, 2, 5), counts: [2_000: 2, 200: 1], balanceCents: 4_000)
        ctx.insert(last)
        try ctx.save()
        XCTAssertEqual(cash.cashCounts.count, 2)
        XCTAssertEqual(cash.latestCashCount?.date, Day.make(2027, 2, 5))
        XCTAssertEqual(last.counts, [2_000: 2, 200: 1])
        XCTAssertEqual(last.totalCents, 4_200)
        XCTAssertEqual(last.differenceCents, 200)
        ctx.delete(cash)
        try ctx.save()
        XCTAssertEqual(try ctx.fetchCount(FetchDescriptor<CashCount>()), 0)
    }

    func testCashSymbol() {
        XCTAssertEqual(AccountKind.cash.symbol, "banknote.fill")
        XCTAssertEqual(AccountKind.savings.symbol, "dollarsign.circle.fill")
    }
}
