import SwiftData
import XCTest
@testable import MacMoney

@MainActor
final class FixedChargeSourceTests: XCTestCase {
    func testComputeWithAccountOverridesAndBalances() throws {
        let container = try ModelContainer(for: Schema(SchemaModels.all), configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        let ctx = container.mainContext
        let a = Account(name: "Frais fixes fictifs", kind: .checking); ctx.insert(a)
        a.openingBalanceCents = 100_000
        let elec = FixedCharge(name: "Énergie fictive", kind: .monthly); ctx.insert(elec); elec.amountCents = 9_000
        let taxe = FixedCharge(name: "Taxe fictive", kind: .annual); ctx.insert(taxe); taxe.monthAmounts = [2: 24_000]
        XCTAssertEqual(taxe.monthAmountsRaw, "2:24000")
        let t = Transaction(account: a, date: Day.make(2026, 1, 9), payee: "ENERGIE FICTIVE SA"); ctx.insert(t)
        t.setSplits([(-9_000, nil, "")])
        try ctx.save()
        let setup = try XCTUnwrap(FixedChargeSource.setup(year: 2026, context: ctx, create: true))
        XCTAssertEqual(setup.accountKey, a.key, "compte choisi d'après son nom")
        try FixedChargeSource.setOverride(taxe, year: 2026, month: 2, actualCents: 24_000, notDue: false, context: ctx)
        let r = try FixedChargeSource.compute(year: 2026, context: ctx, today: Day.make(2026, 2, 20))
        XCTAssertEqual(r.grid[.init(charge: elec.uid.uuidString, month: 1)]?.state, .paid)
        XCTAssertEqual(r.grid[.init(charge: elec.uid.uuidString, month: 1)]?.movementID, t.uid.uuidString)
        XCTAssertEqual(r.grid[.init(charge: taxe.uid.uuidString, month: 2)]?.state, .paid)
        XCTAssertEqual(r.grid[.init(charge: elec.uid.uuidString, month: 2)]?.state, .expected)
        XCTAssertEqual(r.monthlyDeposit, 11_000)
        XCTAssertEqual(r.summaries[0].start, 100_000)
        XCTAssertEqual(r.summaries[1].start, 91_000, "solde réel du compte au 1er février")
        XCTAssertEqual(r.summaries[0].realEnd, 91_000, "fin de janvier = solde réel du compte")
        try FixedChargeSource.setOverride(taxe, year: 2026, month: 2, actualCents: nil, notDue: false, context: ctx)
        XCTAssertTrue(taxe.months.isEmpty)
        XCTAssertEqual(FixedCharges.Charge(id: "x", name: "", kind: .monthly).planned(month: 1), 0)
    }

    /// Année déjà créée sans compte (import FFMO) : le compte « FACTURES » est relié à la lecture.
    func testExistingYearWithoutAccountPicksFactures() throws {
        let container = try ModelContainer(for: Schema(SchemaModels.all), configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        let ctx = container.mainContext
        let courant = Account(name: "Banque fictive - COURANT", kind: .checking, order: 0); ctx.insert(courant)
        let annuels = Account(name: "Banque fictive - FRAIS FIXES ANNUELS", kind: .savings, order: 0); ctx.insert(annuels)
        let factures = Account(name: "Banque fictive - FACTURES", kind: .checking, order: 1); ctx.insert(factures)
        let y = FixedChargeYear(year: 2026); ctx.insert(y)
        try ctx.save()
        XCTAssertEqual(try FixedChargeSource.compute(year: 2026, context: ctx).account?.key, factures.key)
        XCTAssertEqual(y.accountKey, factures.key)
        y.accountKey = courant.key
        XCTAssertEqual(try FixedChargeSource.compute(year: 2026, context: ctx).account?.key, courant.key, "choix de l'utilisateur gardé")
    }
}
