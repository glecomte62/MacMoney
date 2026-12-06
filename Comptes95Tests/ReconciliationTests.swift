import SwiftData
import XCTest
@testable import Comptes95

@MainActor
final class ReconciliationTests: XCTestCase {
    func testDifference() {
        XCTAssertEqual(Reconciliation.difference(clearedCents: 436580, statementCents: 436580), 0)
        XCTAssertEqual(Reconciliation.difference(clearedCents: 436580, statementCents: 440000), 3420)
    }

    func testFinishMarksClearedAsReconciled() throws {
        let container = try ModelContainer(for: Schema(SchemaModels.all),
                                           configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        let ctx = ModelContext(container)
        let acc = Account(name: "Courant fictif", kind: .checking); ctx.insert(acc)
        let statuses: [TransactionStatus] = [.cleared, .none, .reconciled, .cleared]
        for (i, s) in statuses.enumerated() {
            let t = Transaction(account: acc, date: Day.make(2026, 12, i + 1), payee: "P\(i)")
            ctx.insert(t); t.setSplits([(100, nil, "")]); t.status = s
        }
        try ctx.save()
        let n = try Reconciliation.finish(account: acc, context: ctx)
        XCTAssertEqual(n, 2)
        let after = try ctx.fetch(FetchDescriptor<Transaction>(sortBy: [SortDescriptor(\.date)])).map(\.status)
        XCTAssertEqual(after, [.reconciled, .none, .reconciled, .reconciled])
    }
}
