import SwiftData
import XCTest
@testable import MacMoney

@MainActor
final class BudgetStoreTests: XCTestCase {
    var container: ModelContainer!
    var ctx: ModelContext { container.mainContext }
    var courant: Account!
    var livret: Account!
    var food: MacMoney.Category!

    override func setUp() async throws {
        container = try ModelContainer(for: Schema(SchemaModels.all), configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        courant = Account(name: "Courant fictif", kind: .checking, order: 0); ctx.insert(courant); courant.key = "courant"
        livret = Account(name: "Livret fictif", kind: .savings, order: 1); ctx.insert(livret); livret.key = "livret"
        food = MacMoney.Category(name: "Courses fictives"); ctx.insert(food)
        try ctx.save()
    }

    func testAddCreatesSetupAndRefusesDuplicateCategory() throws {
        let e = try BudgetStore.add(category: food, capCents: 40_000, context: ctx, today: Day.make(2026, 12, 16))
        XCTAssertEqual(e.order, 0)
        let s = try BudgetStore.setup(context: ctx, today: Day.make(2027, 3, 1))
        XCTAssertEqual([s.startYear, s.startMonth], [2026, 12])
        XCTAssertEqual(s.fromAccountKey, "courant")
        XCTAssertNil(s.savingsAccountKey)
        XCTAssertThrowsError(try BudgetStore.add(category: food, capCents: 1, context: ctx)) {
            XCTAssertEqual($0 as? BudgetStore.StoreError, .duplicateCategory)
        }
    }

    func testCapsMustBePositive() throws {
        for bad in [0, -5] {
            XCTAssertThrowsError(try BudgetStore.add(category: food, capCents: bad, context: ctx)) {
                XCTAssertEqual($0 as? BudgetStore.StoreError, .invalidCap)
            }
        }
        XCTAssertTrue(try BudgetStore.envelopes(context: ctx).isEmpty)
        let e = try BudgetStore.add(category: food, capCents: 1_000, context: ctx)
        for bad in [0, -5] {
            XCTAssertThrowsError(try BudgetStore.setCap(e, cents: bad, context: ctx)) {
                XCTAssertEqual($0 as? BudgetStore.StoreError, .invalidCap)
            }
        }
        XCTAssertEqual(e.monthlyCents, 1_000)
    }

    func testMoveAndPurgeOrphans() throws {
        let other = MacMoney.Category(name: "Horeca fictif"); ctx.insert(other)
        let a = try BudgetStore.add(category: food, capCents: 1_000, context: ctx)
        let b = try BudgetStore.add(category: other, capCents: 2_000, context: ctx)
        try BudgetStore.move(from: IndexSet(integer: 1), to: 0, context: ctx)
        XCTAssertEqual(try BudgetStore.envelopes(context: ctx).map(\.uid), [b.uid, a.uid])
        ctx.delete(other); try ctx.save()
        try BudgetStore.purgeOrphans(context: ctx)
        XCTAssertEqual(try BudgetStore.envelopes(context: ctx).map(\.uid), [a.uid])
    }

    func testSaveAsideCreatesTransferAndStatus() throws {
        let nov = ReportMonth(year: 2026, month: 11)
        XCTAssertEqual(try BudgetStore.status(month: nov, context: ctx), .open)
        let t = try BudgetStore.saveAside(month: nov, amountCents: 8_420, from: courant, to: livret,
                                          date: Day.make(2026, 12, 2), context: ctx)
        XCTAssertEqual(t.amountCents, -8_420)
        XCTAssertEqual(t.account?.key, "courant")
        XCTAssertEqual(t.memo, "Épargne budget novembre 2026")
        let peer = try XCTUnwrap(TransactionStore.peer(of: t, context: ctx))
        XCTAssertEqual(peer.account?.key, "livret")
        XCTAssertEqual(peer.amountCents, 8_420)
        XCTAssertEqual(try BudgetStore.status(month: nov, context: ctx), .saved(cents: 8_420, date: Day.make(2026, 12, 2), uid: t.uid))
        try TransactionStore.delete(t, context: ctx)
        XCTAssertEqual(try BudgetStore.status(month: nov, context: ctx), .open, "virement supprimé : à refaire")
    }

    func testSaveAsideRefusesSameAccountAndZero() {
        let nov = ReportMonth(year: 2026, month: 11)
        XCTAssertThrowsError(try BudgetStore.saveAside(month: nov, amountCents: 100, from: courant, to: courant,
                                                       date: Date(), context: ctx)) {
            XCTAssertEqual($0 as? BudgetStore.StoreError, .sameAccount)
        }
        XCTAssertThrowsError(try BudgetStore.saveAside(month: nov, amountCents: 0, from: courant, to: livret,
                                                       date: Date(), context: ctx)) {
            XCTAssertEqual($0 as? BudgetStore.StoreError, .nothingToSave)
        }
    }

    func testSkipAndUnskip() throws {
        let oct = ReportMonth(year: 2026, month: 10)
        try BudgetStore.skip(month: oct, context: ctx)
        XCTAssertEqual(try BudgetStore.status(month: oct, context: ctx), .skipped)
        try BudgetStore.unskip(month: oct, context: ctx)
        XCTAssertEqual(try BudgetStore.status(month: oct, context: ctx), .open)
    }
}
