import SwiftData
import XCTest
@testable import Comptes95

@MainActor
final class TransactionStoreTests: XCTestCase {
    var ctx: ModelContext!
    var main: Account!
    var savings: Account!
    var food: Comptes95.Category!

    override func setUp() async throws {
        let container = try ModelContainer(for: Schema(SchemaModels.all),
                                           configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        ctx = ModelContext(container)
        main = Account(name: "Courant fictif", kind: .checking); ctx.insert(main)
        savings = Account(name: "Épargne fictive", kind: .savings); ctx.insert(savings)
        food = Comptes95.Category(name: "Alimentation"); ctx.insert(food)
        try ctx.save()
    }

    func draft(_ amount: Int, category: Comptes95.Category? = nil, transferTo: Account? = nil) -> TransactionDraft {
        TransactionDraft(date: Day.make(2026, 12, 2), payee: "Supermarché", number: "", method: "CB", memo: "",
                         status: .none, splits: [.init(amountCents: amount, category: category, memo: "")],
                         transferAccount: transferTo)
    }

    func testCreateSimpleUpdatesPayee() throws {
        let t = try TransactionStore.create(draft(-8420, category: food), in: main, context: ctx)
        XCTAssertEqual(t.amountCents, -8420)
        let payees = try ctx.fetch(FetchDescriptor<Payee>())
        XCTAssertEqual(payees.map(\.name), ["Supermarché"])
        XCTAssertEqual(payees.first?.lastCategory?.persistentModelID, food.persistentModelID)
        XCTAssertEqual(payees.first?.useCount, 1)
        _ = try TransactionStore.create(draft(-100, category: food), in: main, context: ctx)
        XCTAssertEqual(try ctx.fetch(FetchDescriptor<Payee>()).first?.useCount, 2)
    }

    func testSortIndexIncreasesWithinDay() throws {
        let t1 = try TransactionStore.create(draft(-1), in: main, context: ctx)
        let t2 = try TransactionStore.create(draft(-2), in: main, context: ctx)
        XCTAssertGreaterThan(t2.sortIndex, t1.sortIndex)
    }

    func testTransferCreatesPeer() throws {
        let t = try TransactionStore.create(draft(-50000, transferTo: savings), in: main, context: ctx)
        let peer = try XCTUnwrap(TransactionStore.peer(of: t, context: ctx))
        XCTAssertEqual(peer.account?.persistentModelID, savings.persistentModelID)
        XCTAssertEqual(peer.amountCents, 50000)
        XCTAssertNotNil(t.transferGroupID)
        XCTAssertEqual(peer.transferGroupID, t.transferGroupID)
    }

    func testUpdateTransferPropagatesDateAndAmount() throws {
        let t = try TransactionStore.create(draft(-50000, transferTo: savings), in: main, context: ctx)
        var d = TransactionStore.draft(from: t, context: ctx)
        d.date = Day.make(2026, 12, 3)
        d.splits = [.init(amountCents: -60000, category: nil, memo: "")]
        try TransactionStore.update(t, with: d, context: ctx)
        let peer = try XCTUnwrap(TransactionStore.peer(of: t, context: ctx))
        XCTAssertEqual(peer.amountCents, 60000)
        XCTAssertEqual(peer.date, Day.make(2026, 12, 3))
    }

    func testDeleteTransferDeletesBoth() throws {
        let t = try TransactionStore.create(draft(-50000, transferTo: savings), in: main, context: ctx)
        try TransactionStore.delete(t, context: ctx)
        XCTAssertEqual(try ctx.fetchCount(FetchDescriptor<Transaction>()), 0)
    }

    func testToggleCleared() throws {
        let t = try TransactionStore.create(draft(-1), in: main, context: ctx)
        TransactionStore.toggleCleared(t)
        XCTAssertEqual(t.status, .cleared)
        TransactionStore.toggleCleared(t)
        XCTAssertEqual(t.status, .none)
        t.status = .reconciled
        TransactionStore.toggleCleared(t)   // une opération rapprochée ne bouge pas
        XCTAssertEqual(t.status, .reconciled)
    }
}
