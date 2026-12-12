import SwiftData
import XCTest
@testable import MacMoney

@MainActor
final class ReportSourceTests: XCTestCase {
    var container: ModelContainer!
    var ctx: ModelContext { container.mainContext }

    override func setUp() async throws {
        container = try ModelContainer(for: Schema(SchemaModels.all), configurations: ModelConfiguration(isStoredInMemoryOnly: true))
    }

    func tx(_ a: Account, _ d: Date, _ payee: String, _ parts: [(Int, MacMoney.Category?)]) -> Transaction {
        let t = Transaction(account: a, date: d, payee: payee); ctx.insert(t)
        t.setSplits(parts.map { ($0.0, $0.1, "") })
        return t
    }

    func testEntriesExcludeTransfersAndPlanned() throws {
        let a = Account(name: "Courant fictif", kind: .checking, group: nil, order: 0); ctx.insert(a)
        let b = Account(name: "Épargne fictive", kind: .savings, group: nil, order: 1); ctx.insert(b)
        let maison = MacMoney.Category(name: "Maison"); ctx.insert(maison)
        let energie = MacMoney.Category(name: "Énergie", parent: maison); ctx.insert(energie)
        let salaire = MacMoney.Category(name: "Salaire"); ctx.insert(salaire); salaire.kind = .income
        _ = tx(a, Day.make(2026, 3, 1), "Fournisseur fictif", [(-5_000, energie)])
        _ = tx(a, Day.make(2026, 3, 2), "Employeur fictif", [(200_000, salaire)])
        _ = tx(a, Day.make(2026, 3, 3), "Divers", [(-300, nil), (400, nil)])
        let linked = tx(a, Day.make(2026, 3, 4), "Virement", [(-10_000, nil)]); linked.splits[0].transferAccount = b
        let unlinked = tx(a, Day.make(2026, 3, 5), "Virement", [(-7_000, nil)]); unlinked.transferGroupID = UUID()
        let planned = tx(a, Day.make(2026, 3, 6), "Prévue", [(-1_000, energie)]); planned.isPlanned = true
        try ctx.save()
        let entries = ReportSource.entries(accounts: [a])
        XCTAssertEqual(entries.count, 4)
        let e = try XCTUnwrap(entries.first { $0.payee == "Fournisseur fictif" })
        XCTAssertEqual(e.root, "Maison"); XCTAssertEqual(e.sub, "Énergie"); XCTAssertEqual(e.expenseCents, 5_000)
        XCTAssertEqual(entries.first { $0.payee == "Employeur fictif" }?.incomeCents, 200_000)
        let divers = entries.filter { $0.payee == "Divers" }
        XCTAssertEqual(divers.map(\.kind).sorted { $0.rawValue < $1.rawValue }, [.expense, .income])
        XCTAssertTrue(divers.allSatisfy { $0.root == Reports.uncategorized })
    }

    func testBalancesAndWealth() throws {
        let a = Account(name: "Courant fictif", kind: .checking, group: nil, order: 0); ctx.insert(a)
        a.openingBalanceCents = 100_000
        let out = Account(name: "Hors total fictif", kind: .other, group: nil, order: 1); ctx.insert(out)
        out.includedInTotal = false; out.openingBalanceCents = 999_999
        _ = tx(a, Day.make(2026, 2, 10), "X", [(-20_000, nil)])
        _ = tx(a, Day.make(2026, 3, 10), "Y", [(-5_000, nil)])
        let p = tx(a, Day.make(2026, 3, 20), "Prévue", [(-1_000, nil)]); p.isPlanned = true
        try ctx.save()
        let march = ReportMonth(year: 2026, month: 3)
        let lines = ReportSource.accountLines([a], month: march)
        XCTAssertEqual(lines.first?.start, 80_000)
        XCTAssertEqual(lines.first?.end, 75_000)
        let accounts = ReportSource.accounts([a, out])
        XCTAssertEqual(accounts.count, 1)
        let w = ReportSource.wealth(accounts, months: march.lastMonths(2), today: Day.make(2026, 3, 15))
        XCTAssertEqual(w.map(\.cents), [80_000, 75_000])
        // Le mois en cours s'arrête à aujourd'hui : l'opération du 10 n'est pas encore passée le 5.
        XCTAssertEqual(ReportSource.wealth(accounts, months: [march], today: Day.make(2026, 3, 5)).first?.cents, 80_000)
    }
}
