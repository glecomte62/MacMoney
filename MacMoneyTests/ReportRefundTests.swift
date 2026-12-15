import SwiftData
import XCTest
@testable import MacMoney

@MainActor
final class ReportRefundTests: XCTestCase {
    let start = Day.make(2026, 12, 1), end = Day.make(2027, 1, 1)

    func e(_ amount: Int, _ path: [String], refund: Bool = false, day: Int = 5) -> ReportEntry {
        var r = ReportEntry(date: Day.make(2026, 12, day), amountCents: amount, kind: .expense, root: path[0], sub: nil,
                            payee: "Fictif", account: "Courant fictif", path: path)
        r.isRefund = refund
        return r
    }

    func testRefundReducesExpenseInsteadOfIncome() {
        let entries = [e(-24_878, ["Santé", "Guillaume"]), e(20_000, ["Santé", "Guillaume"], refund: true),
                       e(6_576, ["Santé", "Guillaume"])]
        let t = Reports.totals(entries, from: start, to: end)
        XCTAssertEqual(t.expense, 4_878)
        XCTAssertEqual(t.income, 6_576)
        let node = Reports.tree(entries, from: start, to: end).first
        XCTAssertEqual(node?.expense, 4_878)
        XCTAssertEqual(node?.income, 6_576)
        XCTAssertEqual(Reports.expensesByCategory(entries, from: start, to: end).first?.amountCents, 4_878)
    }

    func testCategoryFullyRefundedLeavesThePie() {
        let entries = [e(-1_000, ["Santé"]), e(1_000, ["Santé"], refund: true), e(-500, ["Courses"])]
        XCTAssertEqual(Reports.expensesByCategory(entries, from: start, to: end).map(\.name), ["Courses"])
    }

    func testOperationsOfATreeLine() {
        let entries = [e(-100, ["A", "B"], day: 2), e(-200, ["A", "B", "C"], day: 3), e(-300, ["A"], day: 4), e(-400, ["Z"], day: 5)]
        XCTAssertEqual(Reports.operations(entries, treeKey: "A", from: start, to: end).map(\.amountCents), [-300, -200, -100])
        XCTAssertEqual(Reports.operations(entries, treeKey: "A › B", from: start, to: end).map(\.amountCents), [-200, -100])
        XCTAssertEqual(Reports.operations(entries, treeKey: "A › \(Reports.direct)", from: start, to: end).map(\.amountCents), [-300])
    }

    func testRefundFlagIsSavedAndReachesReports() throws {
        let container = try ModelContainer(for: Schema(SchemaModels.all), configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        let ctx = ModelContext(container)
        let a = Account(name: "Courant fictif", kind: .checking); ctx.insert(a)
        let health = MacMoney.Category(name: "Santé"); ctx.insert(health)
        try ctx.save()
        var entry = RegisterEntry(date: Day.make(2026, 12, 9), number: "", payee: "Mutuelle fictive", category: "Santé", memo: "",
                                  debit: "", credit: "50,00")
        entry.isRefund = true
        let t = try TransactionStore.create(try entry.draft(account: a, context: ctx), in: a, context: ctx)
        XCTAssertTrue(t.isRefund)
        XCTAssertEqual(RegisterEntry.from(t, context: ctx)?.isRefund, true)
        let r = ReportSource.entries(accounts: [a])
        XCTAssertEqual(r.first?.expenseCents, -5_000)
        XCTAssertEqual(r.first?.incomeCents, 0)
        XCTAssertEqual(r.first?.transactionUID, t.uid)
        // Devenu virement : plus de remboursement.
        var d = TransactionStore.draft(from: t, context: ctx)
        d.transferAccount = Account(name: "Épargne fictive", kind: .savings)
        ctx.insert(d.transferAccount!)
        d.splits[0].category = nil
        try TransactionStore.update(t, with: d, context: ctx)
        XCTAssertFalse(t.isRefund)
    }
}
