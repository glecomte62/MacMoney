import PDFKit
import SwiftData
import SwiftUI
import XCTest
@testable import MacMoney

@MainActor
final class MonthlyReportTests: XCTestCase {
    /// Données fictives sur 14 mois, réutilisées par les tests de rendu.
    static func fixture(_ ctx: ModelContext) throws {
        let a = Account(name: "Courant fictif", kind: .checking, group: nil, order: 0); ctx.insert(a)
        a.openingBalanceCents = 250_000
        let s = Account(name: "Épargne fictive", kind: .savings, group: nil, order: 1); ctx.insert(s)
        s.openingBalanceCents = 1_000_000
        let salaire = MacMoney.Category(name: "Salaire", kind: .income); ctx.insert(salaire)
        let maison = MacMoney.Category(name: "Maison"); ctx.insert(maison); maison.colorHex = "2E7D32"
        let energie = MacMoney.Category(name: "Énergie", parent: maison); ctx.insert(energie)
        let loyer = MacMoney.Category(name: "Loyer", parent: maison); ctx.insert(loyer)
        let alim = MacMoney.Category(name: "Alimentation"); ctx.insert(alim)
        let loisirs = MacMoney.Category(name: "Loisirs"); ctx.insert(loisirs)
        let auto = MacMoney.Category(name: "Voiture"); ctx.insert(auto)
        for i in 0..<14 {
            let m = ReportMonth(year: 2026, month: 12).adding(i - 13)
            func t(_ d: Int, _ payee: String, _ amount: Int, _ c: MacMoney.Category?) {
                let x = Transaction(account: a, date: Day.make(m.year, m.month, d), payee: payee); ctx.insert(x)
                x.setSplits([(amount, c, "")])
            }
            t(1, "Employeur fictif", 280_000 + i * 1_000, salaire)
            t(3, "Propriétaire fictif", -95_000, loyer)
            t(8, "Fournisseur d'énergie fictif, acompte mensuel électricité et gaz", -(12_000 + (i % 3) * 2_500), energie)
            t(10, "Épicerie fictive", -(38_000 + (i % 4) * 3_000), alim)
            t(17, "Marché fictif", -9_500, alim)
            t(21, "Cinéma fictif", -(2_400 + i * 150), loisirs)
            t(25, "Garage fictif", i % 5 == 0 ? -64_000 : -6_000, auto)
            let v = Transaction(account: a, date: Day.make(m.year, m.month, 28), payee: "Virement épargne"); ctx.insert(v)
            v.setSplits([(-50_000, nil, "")]); v.splits[0].transferAccount = s
            let w = Transaction(account: s, date: Day.make(m.year, m.month, 28), payee: "Virement épargne"); ctx.insert(w)
            w.setSplits([(50_000, nil, "")]); w.splits[0].transferAccount = a
        }
        try ctx.save()
    }

    func testPDFHasFiveA4PagesWithMonthTitle() throws {
        let container = try ModelContainer(for: Schema(SchemaModels.all), configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        try Self.fixture(container.mainContext)
        let accounts = try container.mainContext.fetch(FetchDescriptor<Account>())
        let categories = try container.mainContext.fetch(FetchDescriptor<MacMoney.Category>())
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("mm-pdf-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: dir) }
        let store = dir.appendingPathComponent("MacMoney.store")
        let url = try MonthlyReport.make(month: ReportMonth(year: 2026, month: 11), accounts: accounts, categories: categories,
                                         theme: ResolvedTheme.make(.ledger, dark: false), storeURL: store, today: Day.make(2026, 12, 12))
        XCTAssertEqual(url.lastPathComponent, "Rapport 2026-11.pdf")
        XCTAssertEqual(url.deletingLastPathComponent().lastPathComponent, "Rapports")
        let doc = try XCTUnwrap(PDFDocument(url: url))
        XCTAssertEqual(doc.pageCount, 5)
        XCTAssertEqual(doc.page(at: 0)?.bounds(for: .mediaBox).size, MonthlyReport.pageSize)
        let text = doc.string ?? ""
        XCTAssertTrue(text.contains("Rapport de novembre 2026"), text.prefix(200).description)
        XCTAssertFalse(text.contains("Virement épargne"), "les virements entre comptes sont exclus")
        XCTAssertTrue(text.contains("Détail par catégorie"))
        XCTAssertTrue(text.contains("Loyer"), "regroupement par sous-catégorie")
        XCTAssertTrue(text.contains("Détail des opérations"))
        XCTAssertTrue(text.contains("Marché fictif"), "chaque opération du mois est listée")
        XCTAssertTrue(text.contains("Total (7 opérations)"), text)
        XCTAssertFalse(text.contains("Patrimoine"), "la partie patrimoine est retirée du PDF")
        if let out = ProcessInfo.processInfo.environment["MM_PREVIEW_OUT"] {
            try? FileManager.default.copyItem(at: url, to: URL(fileURLWithPath: out).appendingPathComponent("rapport-fictif.pdf"))
        }
    }

    /// Détail des opérations : bénéficiaire et catégorie entiers (retour à la ligne), pages découpées selon la hauteur.
    func testOperationRowsWrapAndPaginateByHeight() {
        let theme = ResolvedTheme.make(.ledger, dark: false)
        let short = ReportEntry(date: Day.make(2026, 11, 5), amountCents: -947, kind: .expense, root: "Courses", sub: nil,
                                payee: "Épicerie", account: "COURANT", path: ["Courses"])
        var long = short
        long.payee = "Précompte immobilier 2026 de la maison fictive, deuxième versement"
        long.path = ["Taxes", "Précompte immobilier", "Maison fictive"]
        XCTAssertEqual(OperationsTable.rowHeight(short, theme: theme), OperationsTable.singleRowHeight)
        XCTAssertGreaterThan(OperationsTable.rowHeight(long, theme: theme), OperationsTable.singleRowHeight)
        XCTAssertEqual(OperationsTable.pageRanges(heights: Array(repeating: 14, count: 42)), [0..<42])
        XCTAssertEqual(OperationsTable.pageRanges(heights: Array(repeating: 14, count: 43)), [0..<42, 42..<43])
        XCTAssertEqual(OperationsTable.pageRanges(heights: [300, 300, 300]), [0..<1, 1..<2, 2..<3])
        XCTAssertEqual(OperationsTable.pageRanges(heights: []), [0..<0])
    }

    func testFolderFallsBackWithoutStore() {
        XCTAssertEqual(MonthlyReport.folder(storeURL: URL(fileURLWithPath: "/x/MacMoney.store")).path, "/x/Rapports")
        XCTAssertEqual(MonthlyReport.folder(storeURL: URL(fileURLWithPath: "/dev/null")).lastPathComponent, "Mac Money Rapports")
    }
}
