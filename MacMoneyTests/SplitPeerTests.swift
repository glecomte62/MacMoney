import SwiftData
import XCTest
@testable import MacMoney

/// Ventilation vers un autre compte (mensualité de prêt : capital vers le prêt, intérêts en dépense).
@MainActor
final class SplitPeerTests: XCTestCase {
    var ctx: ModelContext!
    var main: Account!
    var loan: Account!
    var other: Account!
    var interest: MacMoney.Category!

    override func setUp() async throws {
        let container = try ModelContainer(for: Schema(SchemaModels.all),
                                           configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        ctx = ModelContext(container)
        main = Account(name: "Courant fictif", kind: .checking); ctx.insert(main)
        loan = Account(name: "Prêt fictif", kind: .loan); ctx.insert(loan)
        other = Account(name: "Autre prêt fictif", kind: .loan); ctx.insert(other)
        interest = MacMoney.Category(name: "Intérêts"); ctx.insert(interest)
        try ctx.save()
    }

    func payment(day: Int = 15, capital: Int = -38_306, to target: Account? = nil, link: Bool = true) -> TransactionDraft {
        TransactionDraft(date: Day.make(2026, 12, day), payee: "Mensualité fictive", number: "", method: "", memo: "",
                         status: .none,
                         splits: [.init(amountCents: capital, category: nil, memo: "Capital", transferAccount: target ?? loan, linkPeer: link),
                                  .init(amountCents: -46_306 - capital, category: interest, memo: "Intérêts")],
                         transferAccount: nil)
    }

    func testCreateMakesPeerInLoanAccount() throws {
        let t = try TransactionStore.create(payment(), in: main, context: ctx)
        XCTAssertEqual(t.amountCents, -46_306)
        let peers = try TransactionStore.splitPeers(of: t, context: ctx)
        XCTAssertEqual(peers.count, 1)
        let peer = try XCTUnwrap(peers.first)
        XCTAssertEqual(peer.account?.persistentModelID, loan.persistentModelID)
        XCTAssertEqual(peer.amountCents, 38_306)
        XCTAssertEqual(peer.splits.first?.transferAccount?.persistentModelID, main.persistentModelID)
        XCTAssertEqual(try TransactionStore.splitParent(of: peer, context: ctx)?.uid, t.uid)
        XCTAssertNil(t.transferGroupID, "l'opération reste ventilée, pas un virement entier")
        XCTAssertEqual(RegisterModel.categoryLabel(t, peers: [:]), "— Ventilée (2) —")
    }

    func testUpdateFollowsAmountDateAndAccountThenRemovesPeer() throws {
        let t = try TransactionStore.create(payment(), in: main, context: ctx)
        var d = TransactionStore.draft(from: t, context: ctx)
        XCTAssertNotNil(d.splits[0].linkedUID)
        d.date = Day.make(2026, 12, 16)
        d.splits[0].amountCents = -38_000
        d.splits[1].amountCents = -8_306
        d.splits[0].transferAccount = other
        try TransactionStore.update(t, with: d, context: ctx)
        var peer = try XCTUnwrap(TransactionStore.splitPeers(of: t, context: ctx).first)
        XCTAssertEqual(peer.amountCents, 38_000)
        XCTAssertEqual(peer.date, Day.make(2026, 12, 16))
        XCTAssertEqual(peer.account?.persistentModelID, other.persistentModelID)
        XCTAssertEqual(try ctx.fetch(FetchDescriptor<Transaction>()).count, 2)

        d = TransactionStore.draft(from: t, context: ctx)
        d.splits[0].category = interest
        d.splits[0].transferAccount = nil
        try TransactionStore.update(t, with: d, context: ctx)
        XCTAssertTrue(try TransactionStore.splitPeers(of: t, context: ctx).isEmpty)
        XCTAssertEqual(try ctx.fetch(FetchDescriptor<Transaction>()).count, 1)
        peer = t
        XCTAssertNil(peer.splits.first?.linkedTransactionUID)
    }

    func testLinksExistingCapitalInsteadOfDuplicating() throws {
        // Capital déjà reçu dans le compte de prêt (reprise d'iCompta), deux jours plus tôt.
        let known = Transaction(account: loan, date: Day.make(2026, 12, 13), payee: "Remboursement"); ctx.insert(known)
        known.setSplits([(38_306, nil, "")])
        try ctx.save()
        let t = try TransactionStore.create(payment(), in: main, context: ctx)
        XCTAssertEqual(try TransactionStore.splitPeers(of: t, context: ctx).map(\.uid), [known.uid])
        XCTAssertEqual(loan.transactions.count, 1)
        XCTAssertEqual(known.date, Day.make(2026, 12, 13), "reprise telle quelle jusqu'à la prochaine modification")
    }

    func testMemorizedAccountWithoutChoiceCreatesNothing() throws {
        let t = try TransactionStore.create(payment(link: false), in: main, context: ctx)
        XCTAssertTrue(try TransactionStore.splitPeers(of: t, context: ctx).isEmpty)
        XCTAssertTrue(loan.transactions.isEmpty)
        XCTAssertEqual(t.orderedSplits.first?.transferAccount?.persistentModelID, loan.persistentModelID)
    }

    func testDeleteParentRemovesPeerAndDeletePeerUnlinksParent() throws {
        let t = try TransactionStore.create(payment(), in: main, context: ctx)
        try TransactionStore.delete(t, context: ctx)
        XCTAssertTrue(try ctx.fetch(FetchDescriptor<Transaction>()).isEmpty)

        let t2 = try TransactionStore.create(payment(), in: main, context: ctx)
        let peer = try XCTUnwrap(TransactionStore.splitPeers(of: t2, context: ctx).first)
        try TransactionStore.delete(peer, context: ctx)
        XCTAssertNil(t2.orderedSplits.first?.linkedTransactionUID)
        XCTAssertEqual(t2.orderedSplits.first?.transferAccount?.persistentModelID, loan.persistentModelID)
    }

    func testReconciledPeerIsProtected() throws {
        let t = try TransactionStore.create(payment(), in: main, context: ctx)
        let peer = try XCTUnwrap(TransactionStore.splitPeers(of: t, context: ctx).first)
        peer.status = .reconciled
        try ctx.save()
        var d = TransactionStore.draft(from: t, context: ctx)
        d.splits[0].amountCents = -30_000
        XCTAssertThrowsError(try TransactionStore.update(t, with: d, context: ctx))
        d = TransactionStore.draft(from: t, context: ctx)
        d.payee = "Nouveau nom"
        XCTAssertNoThrow(try TransactionStore.update(t, with: d, context: ctx))
    }

    func testPastedCopyGetsItsOwnPeer() throws {
        let t = try TransactionStore.create(payment(), in: main, context: ctx)
        let copy = TransactionClipboard.Copied(draft: TransactionStore.draft(from: t, context: ctx), sourceAccount: main)
        let pasted = try TransactionClipboard.paste(copy, into: main, context: ctx)
        let a = try TransactionStore.splitPeers(of: t, context: ctx), b = try TransactionStore.splitPeers(of: pasted, context: ctx)
        XCTAssertEqual(a.count, 1)
        XCTAssertEqual(b.count, 1)
        XCTAssertNotEqual(a.first?.uid, b.first?.uid)
    }
}
