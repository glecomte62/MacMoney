import SwiftData
import XCTest
@testable import MacMoney

@MainActor
final class BudgetSourceTests: XCTestCase {
    func testMonthUsesReportRulesAndSuggestionsExcludeFixedChargesAndEnvelopes() throws {
        let container = try ModelContainer(for: Schema(SchemaModels.all), configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        let ctx = container.mainContext
        let a = Account(name: "Courant fictif", kind: .checking, order: 0); ctx.insert(a)
        let off = Account(name: "Hors total fictif", kind: .checking, order: 1); ctx.insert(off); off.includedInTotal = false
        let livret = Account(name: "Livret fictif", kind: .savings, order: 2); ctx.insert(livret)
        let vivre = MacMoney.Category(name: "Reste à vivre"); ctx.insert(vivre)
        let courses = MacMoney.Category(name: "Courses", parent: vivre); ctx.insert(courses)
        let horeca = MacMoney.Category(name: "Horeca", parent: vivre); ctx.insert(horeca)
        let energie = MacMoney.Category(name: "Énergie"); ctx.insert(energie)
        let charge = FixedCharge(name: "Électricité fictive", kind: .monthly); ctx.insert(charge); charge.category = energie
        func tx(_ acc: Account, _ m: Int, _ d: Int, _ cents: Int, _ c: MacMoney.Category?) -> MacMoney.Transaction {
            let t = MacMoney.Transaction(account: acc, date: Day.make(2026, m, d), payee: "Fictif"); ctx.insert(t)
            t.setSplits([(cents, c, "")]); return t
        }
        _ = tx(a, 12, 3, -12_000, courses)
        _ = tx(off, 12, 4, -50_000, courses)                         // compte hors total : ignoré
        let planned = tx(a, 12, 5, -7_000, courses); planned.isPlanned = true   // prévue : ignorée
        let transfer = tx(a, 12, 6, -30_000, nil); transfer.splits[0].transferAccount = livret  // virement : ignoré
        for m in 6...11 { _ = tx(a, m, 10, -9_000, horeca); _ = tx(a, m, 11, -8_000, energie); _ = tx(a, m, 12, -4_000, courses) }
        try BudgetStore.add(category: courses, capCents: 30_000, context: ctx, today: Day.make(2026, 12, 1))

        let entries = BudgetSource.entries(context: ctx)
        let month = BudgetSource.month(ReportMonth(year: 2026, month: 12), entries: entries, context: ctx)
        XCTAssertEqual(month.lines.map(\.spentCents), [12_000])
        XCTAssertEqual(month.lines.first?.path, ["Reste à vivre", "Courses"])

        let s = BudgetSource.suggestions(entries: entries, current: ReportMonth(year: 2026, month: 12), context: ctx)
        XCTAssertEqual(s.map(\.path), [["Reste à vivre", "Horeca"]], "Énergie (charge fixe) et Courses (enveloppe) écartées")
    }

    /// Contexte avec une enveloppe de 300 € suivie depuis `today` ; une dépense de 100 € le mois précédent (nov. 2026).
    private func makeBudget(today: Date) throws -> (ModelContainer, Account, Account) {
        let container = try ModelContainer(for: Schema(SchemaModels.all), configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        let ctx = container.mainContext
        let a = Account(name: "Courant fictif", kind: .checking, order: 0); ctx.insert(a)
        let l = Account(name: "Livret fictif", kind: .savings, order: 1); ctx.insert(l)
        let c = MacMoney.Category(name: "Courses"); ctx.insert(c)
        let t = MacMoney.Transaction(account: a, date: Day.make(2026, 11, 5), payee: "Fictif"); ctx.insert(t)
        t.setSplits([(-10_000, c, "")])
        try BudgetStore.add(category: c, capCents: 30_000, context: ctx, today: today)
        return (container, a, l)
    }

    func testPreviousToSaveFollowsStatus() throws {
        let now = ReportMonth(year: 2026, month: 12)
        let (container, a, l) = try makeBudget(today: Day.make(2026, 11, 1)); let ctx = container.mainContext
        let entries = BudgetSource.entries(context: ctx)
        XCTAssertEqual(BudgetSource.previousToSave(now: now, entries: entries, context: ctx).toSave, 20_000)
        try BudgetStore.saveAside(month: now.previous, amountCents: 20_000, from: a, to: l, date: Day.make(2026, 12, 2), context: ctx)
        XCTAssertEqual(BudgetSource.previousToSave(now: now, entries: BudgetSource.entries(context: ctx), context: ctx).toSave, 0)
    }

    func testPreviousToSaveIsZeroAfterSkip() throws {
        let now = ReportMonth(year: 2026, month: 12)
        let (container, _, _) = try makeBudget(today: Day.make(2026, 11, 1)); let ctx = container.mainContext
        try BudgetStore.skip(month: now.previous, context: ctx)
        XCTAssertEqual(BudgetSource.previousToSave(now: now, entries: BudgetSource.entries(context: ctx), context: ctx).toSave, 0)
    }

    func testPreviousToSaveIsZeroBeforeStartMonth() throws {
        let now = ReportMonth(year: 2026, month: 12)
        let (container, _, _) = try makeBudget(today: Day.make(2026, 12, 1)); let ctx = container.mainContext
        XCTAssertEqual(BudgetSource.previousToSave(now: now, entries: BudgetSource.entries(context: ctx), context: ctx).toSave, 0)
    }
}
