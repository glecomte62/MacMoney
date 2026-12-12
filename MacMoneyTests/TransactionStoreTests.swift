import SwiftData
import XCTest
@testable import MacMoney

@MainActor
final class TransactionStoreTests: XCTestCase {
    var ctx: ModelContext!
    var main: Account!
    var savings: Account!
    var food: MacMoney.Category!

    override func setUp() async throws {
        let container = try ModelContainer(for: Schema(SchemaModels.all),
                                           configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        ctx = ModelContext(container)
        main = Account(name: "Courant fictif", kind: .checking); ctx.insert(main)
        savings = Account(name: "Épargne fictive", kind: .savings); ctx.insert(savings)
        food = MacMoney.Category(name: "Alimentation"); ctx.insert(food)
        try ctx.save()
    }

    func draft(_ amount: Int, category: MacMoney.Category? = nil, transferTo: Account? = nil) -> TransactionDraft {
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

    private func reconciledTransfer() throws -> (Transaction, Transaction) {
        let t = try TransactionStore.create(draft(-50000, transferTo: savings), in: main, context: ctx)
        let peer = try XCTUnwrap(TransactionStore.peer(of: t, context: ctx))
        peer.status = .reconciled
        try ctx.save()
        return (t, peer)
    }

    func testUpdateRefusedWhenPeerReconciledAndAmountOrDateChanges() throws {
        let (t, peer) = try reconciledTransfer()
        var d = TransactionStore.draft(from: t, context: ctx)
        d.splits = [.init(amountCents: -60000, category: nil, memo: "")]
        XCTAssertThrowsError(try TransactionStore.update(t, with: d, context: ctx)) {
            XCTAssertEqual($0 as? TransactionStore.StoreError, .peerReconciled)
        }
        XCTAssertEqual(t.amountCents, -50000)
        d = TransactionStore.draft(from: t, context: ctx)
        d.date = Day.make(2026, 12, 9)
        XCTAssertThrowsError(try TransactionStore.update(t, with: d, context: ctx))
        XCTAssertEqual(peer.date, Day.make(2026, 12, 2))
    }

    func testUpdateAllowedWhenPeerReconciledIfUnrelatedOrForced() throws {
        let (t, peer) = try reconciledTransfer()
        var d = TransactionStore.draft(from: t, context: ctx)
        d.memo = "juste une note"
        try TransactionStore.update(t, with: d, context: ctx)
        XCTAssertEqual(t.memo, "juste une note")
        d.splits = [.init(amountCents: -60000, category: nil, memo: "")]
        try TransactionStore.update(t, with: d, context: ctx, allowReconciledPeer: true)
        XCTAssertEqual(peer.amountCents, 60000)
    }

    func testDeleteRefusedWhenPeerReconciledUnlessForced() throws {
        let (t, _) = try reconciledTransfer()
        XCTAssertThrowsError(try TransactionStore.delete(t, context: ctx)) {
            XCTAssertEqual($0 as? TransactionStore.StoreError, .peerReconciled)
        }
        XCTAssertEqual(try ctx.fetchCount(FetchDescriptor<Transaction>()), 2)
        try TransactionStore.delete(t, context: ctx, allowReconciledPeer: true)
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

    func testFirstOperationOfDayHasIndexZero() throws {
        let t1 = try TransactionStore.create(draft(-1), in: main, context: ctx)
        XCTAssertEqual(t1.sortIndex, 0)
        let t2 = try TransactionStore.create(draft(-2), in: main, context: ctx)
        XCTAssertEqual(t2.sortIndex, 1)
    }

    func testTransferPeerSyncsMemoNumberMethod() throws {
        var d = draft(-100, transferTo: savings)
        d.memo = "note"; d.number = "N1"; d.method = "Virement"
        let t = try TransactionStore.create(d, in: main, context: ctx)
        let peer = try XCTUnwrap(TransactionStore.peer(of: t, context: ctx))
        XCTAssertEqual([peer.memo, peer.number, peer.method], ["note", "N1", "Virement"])
        XCTAssertEqual(peer.sortIndex, 0)
    }

    func testNormalBecomesTransfer() throws {
        let t = try TransactionStore.create(draft(-5000, category: food), in: main, context: ctx)
        var d = TransactionStore.draft(from: t, context: ctx)
        d.transferAccount = savings
        try TransactionStore.update(t, with: d, context: ctx)
        let peer = try XCTUnwrap(TransactionStore.peer(of: t, context: ctx))
        XCTAssertEqual(peer.amountCents, 5000)
        XCTAssertNotNil(t.transferGroupID)
        XCTAssertNil(t.orderedSplits.first?.category)
    }

    func testTransferBecomesNormal() throws {
        let t = try TransactionStore.create(draft(-5000, transferTo: savings), in: main, context: ctx)
        var d = TransactionStore.draft(from: t, context: ctx)
        d.transferAccount = nil
        try TransactionStore.update(t, with: d, context: ctx)
        XCTAssertEqual(try ctx.fetchCount(FetchDescriptor<Transaction>()), 1)
        XCTAssertNil(t.transferGroupID)
    }

    func testRetargetTransfer() throws {
        let other = Account(name: "Autre fictif", kind: .savings); ctx.insert(other)
        let t = try TransactionStore.create(draft(-5000, transferTo: savings), in: main, context: ctx)
        var d = TransactionStore.draft(from: t, context: ctx)
        d.transferAccount = other
        try TransactionStore.update(t, with: d, context: ctx)
        let peer = try XCTUnwrap(TransactionStore.peer(of: t, context: ctx))
        XCTAssertEqual(peer.account?.persistentModelID, other.persistentModelID)
        XCTAssertEqual(try ctx.fetchCount(FetchDescriptor<Transaction>()), 2)
    }

    func testTransferToSameAccountThrows() throws {
        XCTAssertThrowsError(try TransactionStore.create(draft(-1, transferTo: main), in: main, context: ctx)) {
            XCTAssertEqual($0 as? TransactionStore.StoreError, .transferToSelf)
        }
        XCTAssertEqual(try ctx.fetchCount(FetchDescriptor<Transaction>()), 0)
        let t = try TransactionStore.create(draft(-1), in: main, context: ctx)
        var d = TransactionStore.draft(from: t, context: ctx)
        d.transferAccount = main
        XCTAssertThrowsError(try TransactionStore.update(t, with: d, context: ctx))
    }

    func testTransferWithSeveralSplitsThrows() throws {
        var d = draft(-100, transferTo: savings)
        d.splits.append(.init(amountCents: -50, category: nil, memo: ""))
        XCTAssertThrowsError(try TransactionStore.create(d, in: main, context: ctx)) {
            XCTAssertEqual($0 as? TransactionStore.StoreError, .transferNeedsSingleSplit)
        }
        XCTAssertEqual(try ctx.fetchCount(FetchDescriptor<Transaction>()), 0)
    }

    func testDateChangeReindexes() throws {
        let t1 = try TransactionStore.create(draft(-1), in: main, context: ctx)
        var d2 = draft(-2); d2.date = Day.make(2026, 12, 9)
        let t2 = try TransactionStore.create(d2, in: main, context: ctx)
        XCTAssertEqual(t2.sortIndex, 0)
        var d = TransactionStore.draft(from: t2, context: ctx)
        d.date = t1.date
        try TransactionStore.update(t2, with: d, context: ctx)
        XCTAssertEqual(t2.sortIndex, 1)
    }

    func testUpdateCountsPayeeOnlyWhenChanged() throws {
        let t = try TransactionStore.create(draft(-1), in: main, context: ctx)
        var d = TransactionStore.draft(from: t, context: ctx)
        d.memo = "x"
        try TransactionStore.update(t, with: d, context: ctx)
        XCTAssertEqual(try ctx.fetch(FetchDescriptor<Payee>()).first?.useCount, 1)
        d.payee = "Boulangerie"
        try TransactionStore.update(t, with: d, context: ctx)
        XCTAssertEqual(try ctx.fetch(FetchDescriptor<Payee>()).count, 2)
    }

    // MARK: - Compte de l'autre côté mémorisé sur la ventilation (opérations importées)

    func importedLike(_ other: Account) throws -> Transaction {
        let t = try TransactionStore.create(draft(-500), in: main, context: ctx)
        t.orderedSplits[0].transferAccount = other
        try ctx.save()
        return t
    }

    func testEditKeepsSplitTransferAccountWhenCategoryStaysEmpty() throws {
        let t = try importedLike(savings)
        var d = TransactionStore.draft(from: t, context: ctx)
        XCTAssertEqual(d.splits[0].transferAccount?.persistentModelID, savings.persistentModelID)
        d.memo = "modifié"
        try TransactionStore.update(t, with: d, context: ctx)
        XCTAssertEqual(t.orderedSplits[0].transferAccount?.persistentModelID, savings.persistentModelID)
        XCTAssertEqual(RegisterModel.categoryLabel(t, peers: [:]), "[Épargne fictive]")
    }

    func testEditWithCategoryClearsSplitTransferAccount() throws {
        let t = try importedLike(savings)
        var d = TransactionStore.draft(from: t, context: ctx)
        d.splits[0].category = food
        d.splits[0].transferAccount = nil
        try TransactionStore.update(t, with: d, context: ctx)
        XCTAssertNil(t.orderedSplits[0].transferAccount)
        XCTAssertEqual(RegisterModel.categoryLabel(t, peers: [:]), "Alimentation")
        // Même si l'éditeur oubliait d'effacer le champ, la catégorie l'emporte.
        let u = try importedLike(savings)
        var e = TransactionStore.draft(from: u, context: ctx)
        e.splits[0].category = food
        try TransactionStore.update(u, with: e, context: ctx)
        XCTAssertNil(u.orderedSplits[0].transferAccount)
    }

    func testRealTransferLabelFollowsRetarget() throws {
        let other = Account(name: "Autre fictif", kind: .savings); ctx.insert(other)
        let t = try TransactionStore.create(draft(-5000, transferTo: savings), in: main, context: ctx)
        var d = TransactionStore.draft(from: t, context: ctx)
        d.transferAccount = other
        try TransactionStore.update(t, with: d, context: ctx)
        XCTAssertEqual(RegisterModel.categoryLabel(t, peers: [:]), "[Autre fictif]")
        var n = TransactionStore.draft(from: t, context: ctx)
        n.transferAccount = nil
        try TransactionStore.update(t, with: n, context: ctx)
        XCTAssertNil(t.orderedSplits[0].transferAccount)
        XCTAssertEqual(RegisterModel.categoryLabel(t, peers: [:]), "")
    }

    func testLiveFindsExistingAndForgetsDeleted() throws {
        let t = try TransactionStore.create(draft(-500, category: food), in: main, context: ctx)
        let uid = t.uid
        XCTAssertEqual(try TransactionStore.live(uid: uid, context: ctx)?.persistentModelID, t.persistentModelID)
        ctx.delete(t)
        XCTAssertNil(try TransactionStore.live(uid: uid, context: ctx))          // suppression pas encore enregistrée
        try ctx.save()
        XCTAssertNil(try TransactionStore.live(uid: uid, context: ctx))
        XCTAssertNil(try TransactionStore.live(uid: UUID(), context: ctx))
    }

    func testLiveAfterStoreDelete() throws {
        let keep = try TransactionStore.create(draft(-100), in: main, context: ctx)
        let gone = try TransactionStore.create(draft(-200), in: main, context: ctx)
        let uid = gone.uid
        try TransactionStore.delete(gone, context: ctx)
        XCTAssertNil(try TransactionStore.live(uid: uid, context: ctx))
        XCTAssertEqual(try TransactionStore.live(uid: keep.uid, context: ctx)?.amountCents, -100)
    }
}
