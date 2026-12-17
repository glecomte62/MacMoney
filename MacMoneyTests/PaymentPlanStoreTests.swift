import SwiftData
import XCTest
@testable import MacMoney

@MainActor
final class PaymentPlanStoreTests: XCTestCase {
    var container: ModelContainer!
    var ctx: ModelContext { container.mainContext }
    var courant: Account!
    var autre: Account!
    var taxe: MacMoney.Category!

    override func setUp() async throws {
        container = try ModelContainer(for: Schema(SchemaModels.all), configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        courant = Account(name: "Courant fictif", kind: .checking, order: 0); ctx.insert(courant); courant.key = "courant"
        autre = Account(name: "Autre fictif", kind: .checking, order: 1); ctx.insert(autre); autre.key = "autre"
        taxe = MacMoney.Category(name: "Taxe fictive"); ctx.insert(taxe)
        try ctx.save()
    }

    func testModelsPersistAndCascade() throws {
        let plan = PaymentPlan(name: "Plan fictif", payee: "Receveur fictif", totalCents: 1_000)
        ctx.insert(plan)
        let i = PaymentPlanInstallment(number: 1, date: Day.make(2027, 1, 15), amountCents: 1_000)
        ctx.insert(i); i.plan = plan
        plan.category = taxe
        try ctx.save()
        XCTAssertEqual(plan.state, .open)
        XCTAssertEqual(plan.ordered.map(\.number), [1])
        XCTAssertEqual(taxe.paymentPlans.count, 1)
        ctx.delete(plan); try ctx.save()
        XCTAssertTrue(try ctx.fetch(FetchDescriptor<PaymentPlanInstallment>()).isEmpty)
    }

    func draft() -> PaymentPlanStore.Draft {
        let amounts = PaymentPlanMath.split(totalCents: 118_506, count: 7)
        let dates = PaymentPlanMath.monthlyDates(first: Day.make(2027, 1, 15), count: 7)
        return PaymentPlanStore.Draft(name: "Taxe fictive 2026", payee: "Receveur fictif", iban: "BE00 0000 0000 0000",
                                      reference: "+++000/0000/00000+++", categoryPath: "Taxe fictive", accountKey: "courant",
                                      totalCents: 118_506, rows: Array(zip(dates, amounts)).map { (date: $0.0, amountCents: $0.1) })
    }

    func testCreateMakesPlannedTransactions() throws {
        let plan = try PaymentPlanStore.create(draft(), context: ctx)
        XCTAssertEqual(plan.ordered.count, 7)
        let ts = courant.transactions.sorted { $0.date < $1.date }
        XCTAssertEqual(ts.count, 7)
        XCTAssertTrue(ts.allSatisfy(\.isPlanned))
        XCTAssertEqual(ts.first?.amountCents, -16_929)
        XCTAssertEqual(ts.last?.amountCents, -16_932)
        XCTAssertEqual(ts.first?.payee, "Receveur fictif")
        XCTAssertEqual(ts.first?.orderedSplits.first?.category?.name, "Taxe fictive")
        XCTAssertEqual(ts.first?.memo, "IBAN BE00 0000 0000 0000 · Communication +++000/0000/00000+++")
        XCTAssertEqual(ts.first?.sourceID, "plan:\(plan.uid.uuidString)#1")
        XCTAssertEqual(PaymentPlanStore.remainingCents(plan, context: ctx), 118_506)
    }

    func testCreateRefusesWrongSumOrMissingAccount() {
        var d = draft(); d.rows[0].amountCents += 1
        XCTAssertThrowsError(try PaymentPlanStore.create(d, context: ctx)) { XCTAssertEqual($0 as? PaymentPlanStore.StoreError, .sumMismatch) }
        d = draft(); d.accountKey = "inconnu"
        XCTAssertThrowsError(try PaymentPlanStore.create(d, context: ctx)) { XCTAssertEqual($0 as? PaymentPlanStore.StoreError, .noAccount) }
        XCTAssertTrue(try ctx.fetch(FetchDescriptor<PaymentPlan>()).isEmpty)
    }

    func testValidatedInstallmentsMakePlanPaid() throws {
        let plan = try PaymentPlanStore.create(draft(), context: ctx)
        for t in courant.transactions { t.isPlanned = false }
        try ctx.save()
        PaymentPlanStore.refreshState(plan, context: ctx)
        XCTAssertEqual(plan.state, .paid)
        XCTAssertEqual(PaymentPlanStore.remainingCents(plan, context: ctx), 0)
    }

    func testDeletedTransactionIsMissingThenRecreated() throws {
        let plan = try PaymentPlanStore.create(draft(), context: ctx)
        let first = plan.ordered[0]
        let t = try XCTUnwrap(PaymentPlanStore.transaction(of: first, context: ctx))
        try TransactionStore.delete(t, context: ctx)
        XCTAssertEqual(PaymentPlanStore.status(first, context: ctx, today: Day.make(2027, 1, 1)), .missing)
        try PaymentPlanStore.recreate(first, context: ctx)
        XCTAssertEqual(PaymentPlanStore.status(first, context: ctx, today: Day.make(2027, 1, 1)), .planned)
        XCTAssertEqual(courant.transactions.count, 7)
    }

    func amounts(_ plan: PaymentPlan) -> [Int] { plan.ordered.map(\.amountCents) }

    func testUpdateRebalancesFollowingAndUpdatesTransactions() throws {
        let plan = try PaymentPlanStore.create(draft(), context: ctx)
        PaymentPlanStore.transaction(of: plan.ordered[0], context: ctx)?.isPlanned = false
        try PaymentPlanStore.update(plan.ordered[1], date: Day.make(2027, 2, 20), amountCents: 30_000, rebalance: true, context: ctx)
        let a = amounts(plan)
        XCTAssertEqual(a[0], 16_929)
        XCTAssertEqual(a[1], 30_000)
        XCTAssertEqual(a.reduce(0, +), 118_506)
        XCTAssertEqual(a[2...].count, 5)
        let t = try XCTUnwrap(PaymentPlanStore.transaction(of: plan.ordered[1], context: ctx))
        XCTAssertEqual(t.amountCents, -30_000)
        XCTAssertEqual(t.date, Day.make(2027, 2, 20))
        XCTAssertEqual(PaymentPlanStore.transaction(of: plan.ordered[6], context: ctx)?.amountCents, -a[6])
        XCTAssertThrowsError(try PaymentPlanStore.update(plan.ordered[0], date: Day.make(2027, 1, 15), amountCents: 1,
                                                         rebalance: true, context: ctx)) {
            XCTAssertEqual($0 as? PaymentPlanStore.StoreError, .notEditable)
        }
    }

    func testUpdateWithoutRebalanceTouchesOneRow() throws {
        let plan = try PaymentPlanStore.create(draft(), context: ctx)
        try PaymentPlanStore.update(plan.ordered[2], date: plan.ordered[2].date, amountCents: 20_000, rebalance: false, context: ctx)
        XCTAssertEqual(amounts(plan), [16_929, 16_929, 20_000, 16_929, 16_929, 16_929, 16_932])
    }

    func testRebalanceToZeroCancelsRows() throws {
        let plan = try PaymentPlanStore.create(draft(), context: ctx)
        try PaymentPlanStore.update(plan.ordered[0], date: plan.ordered[0].date, amountCents: 118_506, rebalance: true, context: ctx)
        XCTAssertEqual(plan.ordered.filter(\.isCancelled).count, 6)
        XCTAssertEqual(courant.transactions.count, 1)
    }

    func testMoveMovesOnlyPlannedTransactions() throws {
        let plan = try PaymentPlanStore.create(draft(), context: ctx)
        PaymentPlanStore.transaction(of: plan.ordered[0], context: ctx)?.isPlanned = false
        try PaymentPlanStore.move(plan, toAccountKey: "autre", context: ctx)
        XCTAssertEqual(plan.accountKey, "autre")
        XCTAssertEqual(courant.transactions.count, 1)
        XCTAssertEqual(autre.transactions.count, 6)
    }

    func testCloseReplacesRemainingWithOnePayment() throws {
        let plan = try PaymentPlanStore.create(draft(), context: ctx)
        PaymentPlanStore.transaction(of: plan.ordered[0], context: ctx)?.isPlanned = false
        let today = Day.make(2027, 2, 1)
        try PaymentPlanStore.close(plan, date: today, accountKey: "autre", amountCents: 101_577, context: ctx, today: today)
        XCTAssertEqual(plan.state, .closed)
        XCTAssertEqual(plan.ordered.filter(\.isCancelled).count, 6)
        let closure = try XCTUnwrap(plan.ordered.last)
        XCTAssertTrue(closure.isClosure)
        XCTAssertEqual(closure.number, 8)
        let t = try XCTUnwrap(PaymentPlanStore.transaction(of: closure, context: ctx))
        XCTAssertFalse(t.isPlanned, "date du jour : paiement validé")
        XCTAssertEqual(t.account?.key, "autre")
        XCTAssertEqual(courant.transactions.count, 1)
        XCTAssertEqual(PaymentPlanStore.remainingCents(plan, context: ctx), 0)
    }

    func testCloseInFutureIsPlanned() throws {
        let plan = try PaymentPlanStore.create(draft(), context: ctx)
        try PaymentPlanStore.close(plan, date: Day.make(2027, 3, 1), accountKey: "courant", amountCents: 118_506,
                                   context: ctx, today: Day.make(2027, 2, 1))
        XCTAssertEqual(PaymentPlanStore.transaction(of: plan.ordered.last!, context: ctx)?.isPlanned, true)
        XCTAssertEqual(courant.transactions.count, 1)
    }

    func testDeleteKeepsPaidTransactions() throws {
        let plan = try PaymentPlanStore.create(draft(), context: ctx)
        PaymentPlanStore.transaction(of: plan.ordered[0], context: ctx)?.isPlanned = false
        try PaymentPlanStore.delete(plan, context: ctx)
        XCTAssertEqual(courant.transactions.count, 1)
        XCTAssertTrue(try ctx.fetch(FetchDescriptor<PaymentPlan>()).isEmpty)
    }

    func testUpdateDetailsRewritesPlannedTransactions() throws {
        let plan = try PaymentPlanStore.create(draft(), context: ctx)
        PaymentPlanStore.transaction(of: plan.ordered[0], context: ctx)?.isPlanned = false
        try PaymentPlanStore.updateDetails(plan, name: "Nouveau nom fictif", payee: "Autre receveur fictif", iban: "", reference: "R1",
                                           categoryPath: "Taxe fictive", context: ctx)
        XCTAssertEqual(PaymentPlanStore.transaction(of: plan.ordered[1], context: ctx)?.payee, "Autre receveur fictif")
        XCTAssertEqual(PaymentPlanStore.transaction(of: plan.ordered[1], context: ctx)?.memo, "Communication R1")
        XCTAssertEqual(PaymentPlanStore.transaction(of: plan.ordered[0], context: ctx)?.payee, "Receveur fictif", "payée : inchangée")
    }
}
