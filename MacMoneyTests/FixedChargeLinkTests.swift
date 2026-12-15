import SwiftData
import XCTest
@testable import MacMoney

/// Charge fixe reliée à la main à une opération, éventuellement d'un autre compte que celui des frais fixes.
@MainActor
final class FixedChargeLinkTests: XCTestCase {
    var ctx: ModelContext!
    var factures: Account!
    var other: Account!
    var water: FixedCharge!

    override func setUp() async throws {
        let container = try ModelContainer(for: Schema(SchemaModels.all), configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        ctx = ModelContext(container)
        factures = Account(name: "Factures fictives", kind: .checking); ctx.insert(factures)
        factures.openingBalanceCents = 50_000
        other = Account(name: "Courant fictif", kind: .checking); ctx.insert(other)
        water = FixedCharge(name: "Eau fictive", kind: .monthly); ctx.insert(water); water.amountCents = 3_000
        try ctx.save()
        _ = try FixedChargeSource.setup(year: 2026, context: ctx, create: true)
        try ctx.save()
    }

    func add(_ account: Account, day: Int, _ amount: Int, _ payee: String) throws -> MacMoney.Transaction {
        let t = MacMoney.Transaction(account: account, date: Day.make(2026, 11, day), payee: payee); ctx.insert(t)
        t.setSplits([(amount, nil, "")])
        try ctx.save()
        return t
    }

    func testLinkToAnotherAccountMarksPaidWithoutTouchingBalances() throws {
        let paid = try add(other, day: 12, -3_050, "Régie fictive")
        let key = FixedCharges.Key(charge: water.uid.uuidString, month: 11)
        var r = try FixedChargeSource.compute(year: 2026, context: ctx, today: Day.make(2026, 12, 15))
        XCTAssertEqual(r.grid[key]?.state, .missing)
        let before = r.summaries[10]

        let found = try FixedChargeSource.candidates(water, year: 2026, month: 11, context: ctx)
        XCTAssertEqual(found.map(\.id), [paid.uid.uuidString])
        XCTAssertEqual(found.first?.account, "Courant fictif")
        try FixedChargeSource.setLink(water, year: 2026, month: 11, transactionUID: paid.uid, context: ctx)

        r = try FixedChargeSource.compute(year: 2026, context: ctx, today: Day.make(2026, 12, 15))
        let cell = try XCTUnwrap(r.grid[key])
        XCTAssertEqual(cell.state, .mismatch)
        XCTAssertEqual(cell.actual, 3_050)
        XCTAssertTrue(cell.linked)
        XCTAssertTrue(cell.elsewhere)
        XCTAssertEqual(r.movements[paid.uid.uuidString]?.uid, paid.uid)
        XCTAssertEqual(r.summaries[10].toPay, before.toPay - 3_000, "plus à payer par le compte des frais fixes")
        XCTAssertEqual(r.summaries[10].paid, 0)

        try FixedChargeSource.setLink(water, year: 2026, month: 11, transactionUID: nil, context: ctx)
        XCTAssertTrue(water.months.isEmpty)
    }

    func testLinkedFacturesOperationIsNotReusedAutomatically() throws {
        let a = try add(factures, day: 5, -3_000, "EAU FICTIVE")
        let gas = FixedCharge(name: "Gaz fictif", kind: .monthly); ctx.insert(gas); gas.amountCents = 3_000; gas.matchText = "eau"
        try ctx.save()
        try FixedChargeSource.setLink(gas, year: 2026, month: 11, transactionUID: a.uid, context: ctx)
        let r = try FixedChargeSource.compute(year: 2026, context: ctx, today: Day.make(2026, 12, 15))
        XCTAssertEqual(r.grid[.init(charge: gas.uid.uuidString, month: 11)]?.movementID, a.uid.uuidString)
        XCTAssertFalse(r.grid[.init(charge: gas.uid.uuidString, month: 11)]?.elsewhere ?? true)
        XCTAssertNil(r.grid[.init(charge: water.uid.uuidString, month: 11)]?.movementID, "l'opération reliée ne sert qu'une fois")
    }

    func testManualAmountReplacesLink() throws {
        let t = try add(other, day: 12, -3_000, "Régie fictive")
        try FixedChargeSource.setLink(water, year: 2026, month: 11, transactionUID: t.uid, context: ctx)
        try FixedChargeSource.setOverride(water, year: 2026, month: 11, actualCents: 2_900, notDue: false, context: ctx)
        XCTAssertNil(water.months.first?.transactionUID)
    }

    func testCandidatesPreferMatchingThenClosestAmount() {
        let c = FixedCharges.Charge(id: "c", name: "Eau", kind: .monthly, amountCents: 3_000, matchText: "eau")
        let ms = [FixedCharges.Movement(id: "far", date: Day.make(2026, 11, 3), amountCents: -9_000, payee: "Garage"),
                  FixedCharges.Movement(id: "near", date: Day.make(2026, 11, 4), amountCents: -3_010, payee: "Boulangerie"),
                  FixedCharges.Movement(id: "match", date: Day.make(2026, 11, 5), amountCents: -4_500, payee: "Eau fictive"),
                  FixedCharges.Movement(id: "credit", date: Day.make(2026, 11, 6), amountCents: 3_000, payee: "Eau fictive"),
                  FixedCharges.Movement(id: "old", date: Day.make(2026, 9, 1), amountCents: -3_000, payee: "Eau fictive")]
        XCTAssertEqual(FixedCharges.candidates(c, movements: ms, year: 2026, month: 11).map(\.id), ["match", "near", "far"])
    }
}
