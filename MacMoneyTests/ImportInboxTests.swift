import SwiftData
import XCTest
@testable import MacMoney

@MainActor
final class ImportInboxTests: XCTestCase {
    var container: ModelContainer!
    var ctx: ModelContext!
    var account: Account!
    var savings: Account!
    var food: MacMoney.Category!

    override func setUp() async throws {
        container = try ModelContainer(for: Schema(SchemaModels.all), configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        ctx = container.mainContext
        account = Account(name: "Courant fictif", kind: .checking); ctx.insert(account)
        savings = Account(name: "Épargne fictive", kind: .savings); ctx.insert(savings)
        food = Category(name: "Alimentation"); ctx.insert(food)
        try ctx.save()
    }

    func line(_ d: Int, _ amount: Int, _ payee: String, ref: String? = nil) -> ImportLine {
        ImportLine(date: Day.make(2026, 12, d), amountCents: amount, payee: payee, reference: ref)
    }

    var pending: [PendingTransaction] { account.pendingTransactions.filter { $0.state == .pending }.sorted { $0.date < $1.date } }

    func testStageThenReimportIsIdempotent() throws {
        let lines = [line(5, -640, "Boulangerie fictive"), line(6, 150_000, "Employeur fictif", ref: "R1")]
        let first = try ImportInbox.stage(lines, into: account, origin: .file, context: ctx)
        XCTAssertEqual(first.added, 2)
        XCTAssertEqual(account.pendingCount, 2)
        let again = try ImportInbox.stage(lines, into: account, origin: .file, context: ctx)
        XCTAssertEqual(again.added, 0)
        XCTAssertEqual(again.alreadyKnown, 2)
    }

    func testStageUsesRulesAndPayeeMemory() throws {
        ctx.insert(ImportRule(pattern: "delhaize", renameTo: "Delhaize", categoryText: "Alimentation", order: 0))
        ctx.insert(Payee(name: "Boulangerie fictive", lastCategory: food))
        try ctx.save()
        _ = try ImportInbox.stage([line(5, -1_000, "PAIEMENT DELHAIZE 12"), line(6, -640, "Boulangerie fictive")],
                                  into: account, origin: .file, context: ctx)
        XCTAssertEqual(pending.map(\.payee), ["Delhaize", "Boulangerie fictive"])
        XCTAssertEqual(pending.map(\.categoryText), ["Alimentation", "Alimentation"])
        XCTAssertEqual(pending.first?.rawPayee, "PAIEMENT DELHAIZE 12")
    }

    func testValidateCreatesClearedTransaction() throws {
        _ = try ImportInbox.stage([line(5, -640, "Boulangerie fictive")], into: account, origin: .file, context: ctx)
        let p = try XCTUnwrap(pending.first)
        p.categoryText = "Alimentation"
        let fp = p.fingerprint
        let t = try ImportInbox.validate(p, context: ctx)
        XCTAssertEqual(t.status, .cleared)
        XCTAssertEqual(t.sourceID, fp)
        XCTAssertEqual(t.amountCents, -640)
        XCTAssertEqual(t.splits.first?.category?.name, "Alimentation")
        XCTAssertEqual(account.pendingCount, 0)
        XCTAssertEqual(try ImportInbox.stage([line(5, -640, "Boulangerie fictive")], into: account, origin: .file, context: ctx).alreadyKnown, 1)
    }

    func testValidateTransferAndUnknownAccount() throws {
        _ = try ImportInbox.stage([line(5, -10_000, "Vers épargne"), line(6, -500, "X")], into: account, origin: .file, context: ctx)
        let p = pending[0]
        p.categoryText = "[Épargne fictive]"
        let t = try ImportInbox.validate(p, context: ctx)
        XCTAssertNotNil(t.transferGroupID)
        XCTAssertEqual(savings.transactions.count, 1)
        let q = pending[0]
        q.categoryText = "[Compte inconnu]"
        XCTAssertThrowsError(try ImportInbox.validate(q, context: ctx))
        XCTAssertEqual(account.pendingCount, 1)
    }

    func testReconcile() throws {
        let manual = Transaction(account: account, date: Day.make(2026, 12, 3), payee: "Pain"); ctx.insert(manual)
        manual.setSplits([(-640, food, "")])
        try ctx.save()
        _ = try ImportInbox.stage([line(5, -640, "BOULANGERIE")], into: account, origin: .file, context: ctx)
        let p = try XCTUnwrap(pending.first)
        XCTAssertEqual(p.matchUID, manual.uid)
        let fp = p.fingerprint
        try ImportInbox.reconcile(p, context: ctx)
        XCTAssertEqual(manual.status, .cleared)
        XCTAssertEqual(manual.sourceID, fp)
        XCTAssertEqual(account.transactions.count, 1)
        XCTAssertEqual(account.pendingCount, 0)
    }

    func testEntriesAlreadyInRegisterAreLinkedNotStaged() throws {
        let fromICompta = Transaction(account: account, date: Day.make(2026, 12, 4), payee: "Syndicat"); ctx.insert(fromICompta)
        fromICompta.setSplits([(-750, food, "")])
        fromICompta.status = .cleared
        fromICompta.sourceID = "0A1B2C3D-0000-4000-8000-000000000001"
        try ctx.save()
        let lines = [line(4, -750, "PAIEMENT VISA SYNDICAT"), line(6, -640, "Boulangerie fictive")]
        let r = try ImportInbox.stage(lines, into: account, origin: .bank, context: ctx)
        XCTAssertEqual(r.recognized, 1)
        XCTAssertEqual(r.added, 1)
        XCTAssertTrue(ImportPipeline.isBankFingerprint(fromICompta.sourceID))
        XCTAssertEqual(fromICompta.status, .cleared)
        let again = try ImportInbox.stage(lines, into: account, origin: .bank, context: ctx)
        XCTAssertEqual(again.alreadyKnown, 2)
        XCTAssertEqual(again.recognized, 0)
    }

    func testPendingLinesAlreadyInRegisterAreCleanedUp() throws {
        _ = try ImportInbox.stage([line(4, -750, "PAIEMENT VISA SYNDICAT")], into: account, origin: .bank, context: ctx)
        XCTAssertEqual(account.pendingCount, 1)
        let entered = Transaction(account: account, date: Day.make(2026, 12, 3), payee: "Syndicat"); ctx.insert(entered)
        entered.setSplits([(-750, food, "")])
        entered.status = .cleared
        try ctx.save()
        let fp = try XCTUnwrap(pending.first).fingerprint
        XCTAssertEqual(try ImportInbox.relinkPending(account, context: ctx), 1)
        XCTAssertEqual(account.pendingCount, 0)
        XCTAssertEqual(entered.sourceID, fp)
        XCTAssertEqual(try ImportInbox.stage([line(4, -750, "PAIEMENT VISA SYNDICAT")], into: account, origin: .bank, context: ctx).alreadyKnown, 1)
    }

    func testInProgressLinesAreReplacedThenLinkedWhenBooked() throws {
        var card = line(11, -1_999, "Carte Boulangerie fictive"); card.isPending = true
        var r = try ImportInbox.stage([card], into: account, origin: .bank, context: ctx)
        XCTAssertEqual(r.inProgress, 1)
        pending.first?.categoryText = "Alimentation"
        // Toujours en cours au passage suivant : une seule ligne, retouche conservée.
        r = try ImportInbox.stage([card], into: account, origin: .bank, context: ctx)
        XCTAssertEqual(account.pendingCount, 1)
        XCTAssertEqual(pending.first?.categoryText, "Alimentation")
        // Validée, puis comptabilisée deux jours plus tard sous une référence : reliée, pas de doublon.
        let t = try ImportInbox.validate(try XCTUnwrap(pending.first), context: ctx)
        XCTAssertTrue(ImportPipeline.isInProgressFingerprint(t.sourceID))
        r = try ImportInbox.stage([line(13, -1_999, "BOULANGERIE FICTIVE", ref: "eb:B1")], into: account, origin: .bank, context: ctx)
        XCTAssertEqual(r.recognized, 1)
        XCTAssertEqual(r.added, 0)
        XCTAssertEqual(t.sourceID, "ref:eb:B1")
    }

    func testCancelledInProgressLineDisappears() throws {
        var card = line(11, -500, "Carte fictive"); card.isPending = true
        _ = try ImportInbox.stage([card], into: account, origin: .bank, context: ctx)
        XCTAssertEqual(account.pendingCount, 1)
        _ = try ImportInbox.stage([], into: account, origin: .bank, context: ctx)
        XCTAssertEqual(account.pendingCount, 0)
    }

    func testIgnoreIsRemembered() throws {
        _ = try ImportInbox.stage([line(5, -640, "Boulangerie fictive")], into: account, origin: .file, context: ctx)
        try ImportInbox.ignore(try XCTUnwrap(pending.first), context: ctx)
        XCTAssertEqual(account.pendingCount, 0)
        XCTAssertEqual(try ImportInbox.stage([line(5, -640, "Boulangerie fictive")], into: account, origin: .file, context: ctx).alreadyKnown, 1)
    }

    func testValidateAllSkipsDuplicatesAndMatches() throws {
        let manual = Transaction(account: account, date: Day.make(2026, 12, 3), payee: "Pain"); ctx.insert(manual)
        manual.setSplits([(-640, nil, "")])
        let imported = Transaction(account: account, date: Day.make(2026, 12, 4), payee: "Station fictive"); ctx.insert(imported)
        imported.setSplits([(-2_000, nil, "")])
        imported.sourceID = "ref:OLD"
        imported.status = .cleared
        try ctx.save()
        let report = try ImportInbox.stage([line(5, -640, "BOULANGERIE"), line(5, -2_000, "STATION FICTIVE"), line(6, 150_000, "Employeur fictif")],
                                           into: account, origin: .file, context: ctx)
        XCTAssertEqual(report.matches, 1)
        XCTAssertEqual(report.duplicates, 1)
        XCTAssertEqual(try ImportInbox.validateAll(account, context: ctx), 1)
        XCTAssertEqual(account.pendingCount, 2)
    }

    func testApplyRuleToPending() throws {
        _ = try ImportInbox.stage([line(5, -1_000, "PAIEMENT DELHAIZE 1"), line(6, -500, "Autre")], into: account, origin: .file, context: ctx)
        let rule = ImportRule(pattern: "delhaize", renameTo: "Delhaize", categoryText: "Alimentation", order: 0)
        ctx.insert(rule)
        XCTAssertEqual(try ImportInbox.apply(rule, context: ctx), 1)
        XCTAssertEqual(pending[0].payee, "Delhaize")
        XCTAssertEqual(pending[0].categoryText, "Alimentation")
        XCTAssertEqual(pending[1].payee, "Autre")
    }

    func testPendingDeletedWithAccount() throws {
        _ = try ImportInbox.stage([line(5, -640, "X")], into: account, origin: .file, context: ctx)
        ctx.delete(account)
        try ctx.save()
        XCTAssertEqual(try ctx.fetchCount(FetchDescriptor<PendingTransaction>()), 0)
    }

    func testReconcileValidatesPlannedOperation() throws {
        let planned = Transaction(account: account, date: Day.make(2026, 12, 15), payee: "Receveur fictif"); ctx.insert(planned)
        planned.setSplits([(-16_929, food, "")])
        planned.isPlanned = true
        try ctx.save()
        _ = try ImportInbox.stage([line(14, -16_929, "VIREMENT RECEVEUR")], into: account, origin: .bank, context: ctx)
        let p = try XCTUnwrap(pending.first)
        XCTAssertEqual(p.matchUID, planned.uid)
        try ImportInbox.reconcile(p, context: ctx)
        XCTAssertFalse(planned.isPlanned)
        XCTAssertEqual(planned.status, .cleared)
        XCTAssertEqual(planned.date, Day.make(2026, 12, 14), "date réelle du débit")
        XCTAssertEqual(account.transactions.count, 1)
    }
}
