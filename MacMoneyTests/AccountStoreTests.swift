import SwiftData
import XCTest
@testable import MacMoney

@MainActor
final class AccountStoreTests: XCTestCase {
    var ctx: ModelContext!

    override func setUp() async throws {
        let container = try ModelContainer(for: Schema(SchemaModels.all),
                                           configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        ctx = ModelContext(container)
    }

    func testDeleteUnlinksPeersAndKeepsThem() throws {
        let a = Account(name: "A fictif", kind: .checking); ctx.insert(a)
        let b = Account(name: "B fictif", kind: .savings); ctx.insert(b)
        let draft = TransactionDraft(date: Day.make(2026, 12, 2), payee: "Virement", number: "", method: "", memo: "",
                                     status: .none, splits: [.init(amountCents: -500, category: nil, memo: "")],
                                     transferAccount: b)
        _ = try TransactionStore.create(draft, in: a, context: ctx)
        let plain = Transaction(account: a, date: Day.make(2026, 12, 3), payee: "Simple"); ctx.insert(plain)
        plain.setSplits([(-100, nil, "")])
        try ctx.save()
        XCTAssertEqual(AccountStore.linkedTransferCount(a, context: ctx), 1)

        try AccountStore.delete(a, context: ctx)

        XCTAssertEqual(try ctx.fetchCount(FetchDescriptor<Account>()), 1)
        let left = try ctx.fetch(FetchDescriptor<Transaction>())
        XCTAssertEqual(left.count, 1)
        XCTAssertEqual(left[0].account?.name, "B fictif")
        XCTAssertNil(left[0].transferGroupID)
        XCTAssertEqual(left[0].amountCents, 500)
    }

    func testDeleteAfterBackupRemovesAccountAndTransactions() throws {
        let a = Account(name: "A fictif", kind: .checking); ctx.insert(a)
        let t = Transaction(account: a, date: Day.make(2026, 12, 3), payee: "Simple"); ctx.insert(t)
        t.setSplits([(-100, nil, "")])
        try ctx.save()
        XCTAssertTrue(AccountStore.deleteConfirmation(a, context: ctx).contains("« A fictif »"))
        let defaults = UserDefaults(suiteName: "test-\(UUID().uuidString)")!
        try AccountStore.deleteAfterBackup(a, context: ctx, prefs: AppPreferences(defaults: defaults))
        XCTAssertEqual(try ctx.fetchCount(FetchDescriptor<Account>()), 0)
        XCTAssertEqual(try ctx.fetchCount(FetchDescriptor<Transaction>()), 0)
    }

    func testLinkedTransferCountIgnoresSameAccountPeers() throws {
        let a = Account(name: "A fictif", kind: .checking); ctx.insert(a)
        let group = UUID()
        for (i, cents) in [-500, 500].enumerated() {
            let t = Transaction(account: a, date: Day.make(2026, 12, 2), payee: "Interne"); ctx.insert(t)
            t.sortIndex = i
            t.transferGroupID = group
            t.setSplits([(cents, nil, "")])
        }
        try ctx.save()
        XCTAssertEqual(AccountStore.linkedTransferCount(a, context: ctx), 0)
    }
}
