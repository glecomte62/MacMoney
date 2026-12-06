import SwiftData
import XCTest
@testable import Comptes95

@MainActor
final class RegisterEntryTests: XCTestCase {
    var ctx: ModelContext!
    var main: Account!
    var savings: Account!

    override func setUp() async throws {
        let container = try ModelContainer(for: Schema(SchemaModels.all),
                                           configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        ctx = ModelContext(container)
        main = Account(name: "Courant fictif", kind: .checking); ctx.insert(main)
        savings = Account(name: "Épargne fictive", kind: .savings); ctx.insert(savings)
        try ctx.save()
    }

    func entry(debit: String = "", credit: String = "", category: String = "") -> RegisterEntry {
        RegisterEntry(date: Day.make(2026, 12, 2), number: "CB", payee: "Supermarché", category: category,
                      memo: "", debit: debit, credit: credit)
    }

    func testDebit() throws {
        let d = try entry(debit: "84,20", category: "Alimentation").draft(account: main, context: ctx)
        XCTAssertEqual(d.amountCents, -8420)
        XCTAssertNil(d.splits.first?.category)                       // pas encore créée
        XCTAssertEqual(d.pendingCategoryPath, "Alimentation")
        XCTAssertTrue(try ctx.fetch(FetchDescriptor<Comptes95.Category>()).isEmpty)
        let t = try TransactionStore.create(d, in: main, context: ctx)
        XCTAssertEqual(t.orderedSplits.first?.category?.name, "Alimentation")   // créée à l'enregistrement
        XCTAssertNil(d.transferAccount)
    }

    func testCredit() throws {
        XCTAssertEqual(try entry(credit: "2 450").draft(account: main, context: ctx).amountCents, 245000)
    }

    func testTransferByBracketedAccount() throws {
        let d = try entry(debit: "500", category: "[épargne fictive]").draft(account: main, context: ctx)
        XCTAssertEqual(d.transferAccount?.persistentModelID, savings.persistentModelID)
        XCTAssertNil(d.splits.first?.category)
    }

    func testErrors() {
        XCTAssertThrowsError(try entry().draft(account: main, context: ctx)) {
            XCTAssertEqual($0 as? RegisterEntry.EntryError, .missingAmount)
        }
        XCTAssertThrowsError(try entry(debit: "1", credit: "2").draft(account: main, context: ctx)) {
            XCTAssertEqual($0 as? RegisterEntry.EntryError, .bothAmounts)
        }
        XCTAssertThrowsError(try entry(debit: "abc").draft(account: main, context: ctx)) {
            XCTAssertEqual($0 as? RegisterEntry.EntryError, .invalidAmount)
        }
        XCTAssertThrowsError(try entry(debit: "5", category: "[Inconnu]").draft(account: main, context: ctx)) {
            XCTAssertEqual($0 as? RegisterEntry.EntryError, .unknownAccount)
        }
        XCTAssertThrowsError(try entry(debit: "5", category: "[Courant fictif]").draft(account: main, context: ctx)) {
            XCTAssertEqual($0 as? RegisterEntry.EntryError, .transferToSelf)
        }
    }

    func testZeroAmountRejected() {
        XCTAssertThrowsError(try entry(debit: "0").draft(account: main, context: ctx)) {
            XCTAssertEqual($0 as? RegisterEntry.EntryError, .zeroAmount)
        }
    }

    func testNegativeDebitBecomesCredit() throws {
        XCTAssertEqual(try entry(debit: "-10").draft(account: main, context: ctx).amountCents, 1000)
    }
}
