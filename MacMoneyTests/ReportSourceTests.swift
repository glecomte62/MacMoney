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
        XCTAssertTrue(divers.allSatisfy { $0.root == Reports.uncategorized && $0.path == [Reports.uncategorized] })
        XCTAssertEqual(e.path, ["Maison", "Énergie"])
    }

    func testArchivedGroupsLeftOutOfBalances() throws {
        let actifs = AccountGroup(name: "Comptes", order: 0); ctx.insert(actifs)
        let archives = AccountGroup(name: "GRP - ARCHIVES", order: 1); ctx.insert(archives)
        let a = Account(name: "Courant fictif", kind: .checking, group: actifs, order: 0); ctx.insert(a)
        a.openingBalanceCents = 10_000
        let old = Account(name: "Ancien fictif", kind: .checking, group: archives, order: 1); ctx.insert(old)
        old.openingBalanceCents = 5_000
        try ctx.save()
        let m = ReportMonth(year: 2026, month: 3)
        XCTAssertEqual(ReportSource.accountLines([a, old], month: m).count, 2)
        XCTAssertEqual(ReportSource.accountLines([a, old], month: m, archived: AppPreferences.looksArchived).map(\.name), ["Courant fictif"])
        let print = MonthlyReport.printTheme(ResolvedTheme.make(.ledger, dark: false))
        XCTAssertEqual(print.palette.windowBackground, 0xFFFFFF); XCTAssertEqual(print.palette.paper, 0xFFFFFF)
        XCTAssertFalse(print.style.relief)
    }

    func testLoanRepaymentCountsAsExpense() throws {
        let a = Account(name: "Factures fictives", kind: .checking, group: nil, order: 0); ctx.insert(a)
        let pret = Account(name: "Prêt fictif", kind: .loan, group: nil, order: 1); ctx.insert(pret)
        let credits = MacMoney.Category(name: "Crédits"); ctx.insert(credits)
        let capital = tx(a, Day.make(2026, 3, 5), "Banque fictive", [(-50_000, credits)]); capital.splits[0].transferAccount = pret
        let mirror = tx(pret, Day.make(2026, 3, 5), "Banque fictive", [(50_000, credits)]); mirror.splits[0].transferAccount = a
        let sansCat = tx(a, Day.make(2026, 3, 6), "Banque fictive", [(-20_000, nil)]); sansCat.splits[0].transferAccount = pret
        let deblocage = tx(a, Day.make(2026, 3, 7), "Banque fictive", [(900_000, nil)]); deblocage.splits[0].transferAccount = pret
        _ = tx(a, Day.make(2026, 3, 5), "Banque fictive", [(-8_000, credits)])
        _ = tx(pret, Day.make(2026, 3, 1), "Capital emprunté", [(-3_000_000, nil)])
        try ctx.save()
        let entries = ReportSource.entries(accounts: [a, pret])
        XCTAssertEqual(entries.map(\.amountCents).sorted(), [-50_000, -20_000, -8_000])
        XCTAssertEqual(entries.filter { $0.root == "Crédits" }.reduce(0) { $0 + $1.expenseCents }, 58_000)
        XCTAssertEqual(entries.first { $0.amountCents == -20_000 }?.root, Reports.loanRepayment)
    }

    func testGroupingBySubcategory() throws {
        let a = Account(name: "Courant fictif", kind: .checking, group: nil, order: 0); ctx.insert(a)
        let vie = MacMoney.Category(name: "Reste à vivre"); ctx.insert(vie)
        let courses = MacMoney.Category(name: "Courses", parent: vie); ctx.insert(courses)
        let bio = MacMoney.Category(name: "Bio", parent: courses); ctx.insert(bio)
        let paie = MacMoney.Category(name: "Paie"); ctx.insert(paie)
        _ = tx(a, Day.make(2026, 3, 1), "Épicerie fictive", [(-4_000, bio)])
        _ = tx(a, Day.make(2026, 3, 2), "Employeur fictif", [(300_000, paie)])
        try ctx.save()
        let entries = ReportSource.entries(accounts: [a], grouping: .sub)
        let e = try XCTUnwrap(entries.first { $0.payee == "Épicerie fictive" })
        XCTAssertEqual(e.root, "Courses"); XCTAssertEqual(e.sub, "Bio"); XCTAssertEqual(e.parent, "Reste à vivre")
        XCTAssertEqual(entries.first { $0.payee == "Employeur fictif" }?.root, "Paie")
        let lines = ReportSource.lineCategories([vie, courses, bio, paie], grouping: .sub).map(\.name)
        XCTAssertEqual(Set(lines), ["Courses", "Paie"])
        XCTAssertEqual(ReportSource.entries(accounts: [a]).first { $0.payee == "Épicerie fictive" }?.root, "Reste à vivre")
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

    func testChoiceInEntryFormOverridesAutomaticRule() throws {
        let a = Account(name: "Courant fictif", kind: .checking, order: 0); ctx.insert(a)
        let b = Account(name: "Épargne fictive", kind: .savings, order: 1); ctx.insert(b)
        let loan = Account(name: "Prêt fictif", kind: .loan, order: 2); ctx.insert(loan)
        let food = MacMoney.Category(name: "Alimentation"); ctx.insert(food)
        func transfer(_ to: Account, _ cents: Int, _ counts: Bool?) throws -> Transaction {
            let d = TransactionDraft(date: Day.make(2026, 3, 1), payee: "Virement fictif", number: "", method: "", memo: "",
                                     status: .none, splits: [.init(amountCents: cents, category: nil, memo: "")],
                                     transferAccount: to, countsInReports: counts)
            return try TransactionStore.create(d, in: a, context: ctx)
        }
        _ = try transfer(loan, -30_000, false)          // remboursement exclu à la main
        _ = try transfer(b, -10_000, true)              // virement vers l'épargne compté à la main
        _ = try transfer(b, -5_000, nil)                // règle automatique : exclu
        let excluded = tx(a, Day.make(2026, 3, 2), "Dépense exclue", [(-700, food)]); excluded.countsInReports = false
        _ = tx(a, Day.make(2026, 3, 3), "Dépense", [(-800, food)])
        try ctx.save()
        let entries = ReportSource.entries(accounts: [a, b, loan])
        XCTAssertEqual(entries.map(\.amountCents).sorted(), [-10_000, -800])
        XCTAssertEqual(entries.first { $0.amountCents == -10_000 }?.root, Reports.transfers)
        // Le choix est porté par les deux côtés du virement.
        let sides = try ctx.fetch(FetchDescriptor<Transaction>()).filter { $0.payee == "Virement fictif" }
        XCTAssertEqual(sides.filter { $0.countsInReports == false }.count, 2)
        XCTAssertEqual(sides.filter { $0.countsInReports == true }.count, 2)
    }
}
