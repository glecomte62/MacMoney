import SwiftData
import XCTest
@testable import Comptes95

@MainActor
final class IComptaImporterTests: XCTestCase {
    var container: ModelContainer!
    var ctx: ModelContext!
    var file: URL!

    override func setUp() async throws {
        container = try ModelContainer(for: Schema(SchemaModels.all),
                                       configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        ctx = ModelContext(container)
        file = try IComptaFixture.make()
    }

    override func tearDown() async throws { try? FileManager.default.removeItem(at: file) }

    func importNow(replace: Bool = false) throws -> IComptaImporter.Report {
        try IComptaImporter.run(source: file, context: ctx, replaceExisting: replace, today: Day.make(2026, 12, 6))
    }

    func testImportsEverything() throws {
        let report = try importNow()
        XCTAssertTrue(report.isConsistent)
        XCTAssertEqual(report.skippedCanceled, 1)
        let accounts = try ctx.fetch(FetchDescriptor<Account>(sortBy: [SortDescriptor(\.order)]))
        XCTAssertEqual(accounts.map(\.name), ["Courant fictif", "Épargne fictive", "Ancien compte"])
        XCTAssertEqual(accounts.map(\.kind), [.checking, .savings, .loan])
        XCTAssertEqual(accounts[0].group?.name, "Banque fictive")
        XCTAssertEqual(accounts[0].warningBalanceCents, 10000)
        XCTAssertEqual(accounts[0].number, "BE00 0000 0000 0000")
        XCTAssertTrue(accounts[2].hidden)
        XCTAssertEqual(try ctx.fetchCount(FetchDescriptor<Transaction>()), 7)
        let energy = try XCTUnwrap(try ctx.fetch(FetchDescriptor<Comptes95.Category>()).first { $0.name == "Énergie" })
        XCTAssertEqual(energy.path, "Maison › Énergie")
        XCTAssertEqual(try ctx.fetch(FetchDescriptor<Comptes95.Category>()).first { $0.name == "Revenus" }?.kind, .income)
    }

    func testAmountsStatusesAndSplits() throws {
        _ = try importNow()
        let all = try ctx.fetch(FetchDescriptor<Transaction>())
        func t(_ id: String) -> Transaction { all.first { $0.sourceID == id }! }
        XCTAssertEqual(t("T1").amountCents, -8420)
        XCTAssertEqual(t("T1").status, .cleared)
        XCTAssertEqual(t("T1").method, "Bancontact")
        XCTAssertEqual(t("T2").status, .reconciled)
        XCTAssertEqual(t("T3").amountCents, -9600)
        XCTAssertEqual(t("T3").orderedSplits.map(\.memo), ["courses", ""])
        XCTAssertEqual(t("T3").valueDate, Day.make(2026, 12, 6))
        XCTAssertEqual(t("T3").memo, "memo")
        XCTAssertTrue(t("T6").isPlanned)
        XCTAssertEqual(t("T8").amountCents, 1234)
        XCTAssertEqual(t("T8").splits.count, 1)
    }

    func testTransfersAreLinked() throws {
        _ = try importNow()
        let all = try ctx.fetch(FetchDescriptor<Transaction>())
        let a = all.first { $0.sourceID == "T4" }!, b = all.first { $0.sourceID == "T5" }!
        XCTAssertNotNil(a.transferGroupID)
        XCTAssertEqual(a.transferGroupID, b.transferGroupID)
        XCTAssertEqual(try TransactionStore.peer(of: a, context: ctx)?.sourceID, "T5")
    }

    func testReportBalances() throws {
        let report = try importNow()
        let courant = try XCTUnwrap(report.lines.first { $0.accountName == "Courant fictif" })
        // 2450 - 84,20 - 96 - 500 = 1769,80 au 06/12 ; la prévue de janvier (-120,50) est exclue du solde du jour
        XCTAssertEqual(courant.balanceTodayCents, 176980)
        XCTAssertEqual(courant.sourceCount, 5)
        XCTAssertEqual(courant.importedCount, 5)
        XCTAssertEqual(courant.sourceSumCents, courant.importedSumCents)
    }

    func testPayees() throws {
        _ = try importNow()
        let payees = try ctx.fetch(FetchDescriptor<Payee>())
        XCTAssertEqual(payees.first { $0.name == "Supermarché" }?.lastCategory?.name, "Alimentation")
        XCTAssertEqual(payees.first { $0.name == "Virement épargne" }?.useCount, 2)
    }

    func testRefusesNonEmptyBaseUnlessReplace() throws {
        _ = try importNow()
        XCTAssertThrowsError(try importNow()) { XCTAssertEqual($0 as? IComptaImporter.ImportError, .notEmpty) }
        let report = try importNow(replace: true)
        XCTAssertTrue(report.isConsistent)
        XCTAssertEqual(try ctx.fetchCount(FetchDescriptor<Account>()), 3)
        XCTAssertEqual(try ctx.fetchCount(FetchDescriptor<Transaction>()), 7)
    }

    func testInconsistencyRollsBack() throws {
        IComptaImporter.testHookCorruptFirstAmount = true
        defer { IComptaImporter.testHookCorruptFirstAmount = false }
        XCTAssertThrowsError(try importNow()) {
            guard case .inconsistent(let report)? = $0 as? IComptaImporter.ImportError else { return XCTFail("\($0)") }
            XCTAssertFalse(report.isConsistent)
        }
        XCTAssertEqual(try ctx.fetchCount(FetchDescriptor<Account>()), 0)
        XCTAssertEqual(try ctx.fetchCount(FetchDescriptor<Transaction>()), 0)
    }
}
