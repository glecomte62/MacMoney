import PDFKit
import SwiftData
import SwiftUI
import XCTest
@testable import MacMoney

@MainActor
final class AnnualReportTests: XCTestCase {
    /// Données fictives du rapport mensuel + un prêt immobilier avec conditions et un prêt auto sans conditions.
    static func fixture(_ ctx: ModelContext) throws {
        try MonthlyReportTests.fixture(ctx)
        let courant = try XCTUnwrap(try ctx.fetch(FetchDescriptor<Account>()).first { $0.name == "Courant fictif" })
        let maison = Account(name: "Prêt maison fictif", kind: .loan, group: nil, order: 2); ctx.insert(maison)
        let terms = LoanParameters(principalCents: 15_000_000, annualRateMillis: 3_000, months: 240, firstDueDate: Day.make(2024, 3, 5),
                                   offerPaymentCents: Amortization.theoreticalPaymentCents(principalCents: 15_000_000, annualRateMillis: 3_000, months: 240),
                                   insuranceMode: .fixed, insuranceValue: 1_500)
        ctx.insert(LoanTerms(account: maison, parameters: terms))
        let auto = Account(name: "Prêt auto fictif", kind: .loan, group: nil, order: 3); ctx.insert(auto)
        auto.openingBalanceCents = -1_200_000
        for m in 1...12 {
            let t = Transaction(account: courant, date: Day.make(2026, m, 6), payee: "Mensualité auto fictive"); ctx.insert(t)
            t.setSplits([(-40_000, nil, "")]); t.splits[0].transferAccount = auto
            let r = Transaction(account: auto, date: Day.make(2026, m, 6), payee: "Mensualité auto fictive"); ctx.insert(r)
            r.setSplits([(40_000, nil, "")]); r.splits[0].transferAccount = courant
        }
        try ctx.save()
    }

    private func container() throws -> ModelContainer {
        let c = try ModelContainer(for: Schema(SchemaModels.all), configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        try Self.fixture(c.mainContext)
        return c
    }

    func testDataForYearInProgress() throws {
        let c = try container()
        let accounts = try c.mainContext.fetch(FetchDescriptor<Account>())
        let categories = try c.mainContext.fetch(FetchDescriptor<MacMoney.Category>())
        let d = AnnualReportData.make(year: 2026, accounts: accounts, categories: categories, today: Day.make(2026, 12, 18))
        XCTAssertTrue(d.isPartial)
        XCTAssertEqual(d.months.count, 12)
        XCTAssertEqual(d.details.count, 12)
        XCTAssertTrue(d.hasPrevious, "novembre et décembre 2025 existent")
        XCTAssertEqual(d.monthly.reduce(0) { $0 + $1.totals.expense }, d.report.totals.expense)
        XCTAssertEqual(d.expenseByMonth.values.flatMap(\.values).reduce(0, +), d.report.expenseTotal)
        XCTAssertEqual(d.loanPaymentsByMonth.count, 12, "mensualités du prêt auto comptées chaque mois")
        XCTAssertEqual(d.loanPaymentsCents, 12 * 40_000)

        XCTAssertEqual(d.loans.map(\.name), ["Prêt maison fictif", "Prêt auto fictif"])
        let maison = d.loans[0]
        XCTAssertTrue(maison.hasSchedule)
        XCTAssertEqual(maison.installments.count, 12)
        XCTAssertEqual(maison.startRemainingCents - maison.endRemainingCents, maison.repaidCents)
        XCTAssertGreaterThan(maison.interestCents ?? 0, 0)
        XCTAssertEqual(maison.insuranceCents, 12 * 1_500)
        XCTAssertEqual(maison.future.first?.year, 2027)
        XCTAssertEqual(maison.future.last?.remainingCents, 0)
        XCTAssertEqual(maison.future.reduce(0) { $0 + $1.principalCents }, maison.endRemainingCents)
        XCTAssertEqual(maison.points.count, 12)

        let auto = d.loans[1]
        XCTAssertFalse(auto.hasSchedule)
        XCTAssertEqual(auto.startRemainingCents, 1_200_000)
        XCTAssertEqual(auto.endRemainingCents, 1_200_000 - 12 * 40_000)
        XCTAssertEqual(auto.repaidCents, 12 * 40_000)
        XCTAssertEqual(auto.monthlyCents, 40_000)
        XCTAssertEqual(auto.future.reduce(0) { $0 + $1.principalCents }, auto.endRemainingCents)
    }

    func testPDFHasCoverSummaryAndNumberedPages() throws {
        let c = try container()
        let accounts = try c.mainContext.fetch(FetchDescriptor<Account>())
        let categories = try c.mainContext.fetch(FetchDescriptor<MacMoney.Category>())
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("mm-annual-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: dir) }
        let url = try AnnualReport.make(year: 2026, accounts: accounts, categories: categories,
                                        theme: ResolvedTheme.make(.ledger, dark: false),
                                        storeURL: dir.appendingPathComponent("MacMoney.store"), today: Day.make(2026, 12, 18))
        XCTAssertEqual(url.lastPathComponent, "Rapport annuel 2026.pdf")
        let doc = try XCTUnwrap(PDFDocument(url: url))
        // Garde, sommaire, 6 pages simples, crédits (1 + 2 prêts), grosses dépenses, 12 mois, détail par catégorie.
        XCTAssertGreaterThanOrEqual(doc.pageCount, 2 + 6 + 3 + 1 + 12 + 1)
        XCTAssertEqual(doc.page(at: 0)?.bounds(for: .mediaBox).size, MonthlyReport.pageSize)
        let cover = doc.page(at: 0)?.string ?? ""
        XCTAssertTrue(cover.contains("Rapport annuel"), cover)
        XCTAssertTrue(cover.contains("2026"))
        XCTAssertTrue(cover.contains("Courant fictif"), "la garde liste les comptes")
        let toc = doc.page(at: 1)?.string ?? ""
        XCTAssertTrue(toc.contains("Sommaire"))
        XCTAssertTrue(toc.contains("Crédits"))
        XCTAssertTrue(toc.contains("Détail mois par mois"))
        let text = doc.string ?? ""
        XCTAssertTrue(text.contains("Page 3 / \(doc.pageCount)"), "pagination sur le total")
        XCTAssertTrue(text.contains("Tableau d'amortissement"))
        XCTAssertTrue(text.contains("Estimation (conditions non saisies)"))
        XCTAssertTrue(text.contains("Décembre 2026"))
        XCTAssertFalse(text.contains("Virement épargne"), "les virements entre comptes sont exclus")
        if let out = ProcessInfo.processInfo.environment["MM_PREVIEW_OUT"] {
            try? FileManager.default.copyItem(at: url, to: URL(fileURLWithPath: out).appendingPathComponent("rapport-annuel-fictif.pdf"))
        }
    }

    func testSummaryPagesMatchSections() throws {
        let c = try container()
        let accounts = try c.mainContext.fetch(FetchDescriptor<Account>())
        let categories = try c.mainContext.fetch(FetchDescriptor<MacMoney.Category>())
        let d = AnnualReportData.make(year: 2026, accounts: accounts, categories: categories, today: Day.make(2027, 2, 1))
        XCTAssertFalse(d.isPartial)
        let theme = ResolvedTheme.make(.ledger, dark: false)
        let sections = AnnualReport.sections(d, theme: theme, includeOperations: true)
        let pages = AnnualReport.pages(d, theme: theme, includeOperations: true)
        XCTAssertEqual(pages.count, 2 + sections.reduce(0) { $0 + $1.pages.count })
        XCTAssertEqual(sections.last?.title, "Détail des opérations")
    }

    /// Beaucoup de comptes et de prêts sans conditions (comme en vrai) : aperçu visuel si MM_PREVIEW_OUT est donné.
    func testManyLoansAndAccountsPreview() throws {
        let c = try container()
        let ctx = c.mainContext
        let courant = try XCTUnwrap(try ctx.fetch(FetchDescriptor<Account>()).first { $0.name == "Courant fictif" })
        for i in 0..<15 {
            let a = Account(name: "Livret fictif numéro \(i + 1)", kind: .savings, group: nil, order: 10 + i); ctx.insert(a)
            a.openingBalanceCents = 100_000 * (i + 1)
        }
        for i in 0..<5 {
            let l = Account(name: "Prêt fictif au nom assez long \(i + 1)", kind: .loan, group: nil, order: 30 + i); ctx.insert(l)
            l.openingBalanceCents = -(500_000 + i * 900_000)
            for m in 1...12 {
                let t = Transaction(account: courant, date: Day.make(2026, m, 9), payee: "Mensualité fictive \(i + 1)"); ctx.insert(t)
                t.setSplits([(-(15_000 + i * 5_000), nil, "")]); t.splits[0].transferAccount = l
                let r = Transaction(account: l, date: Day.make(2026, m, 9), payee: "Mensualité fictive \(i + 1)"); ctx.insert(r)
                r.setSplits([(15_000 + i * 5_000, nil, "")]); r.splits[0].transferAccount = courant
            }
        }
        try ctx.save()
        let accounts = try ctx.fetch(FetchDescriptor<Account>())
        let categories = try ctx.fetch(FetchDescriptor<MacMoney.Category>())
        let d = AnnualReportData.make(year: 2026, accounts: accounts, categories: categories, today: Day.make(2026, 12, 18))
        XCTAssertEqual(d.loans.count, 7)
        guard let out = ProcessInfo.processInfo.environment["MM_PREVIEW_OUT"] else { return }
        let url = try AnnualReport.make(year: 2026, accounts: accounts, categories: categories, theme: ResolvedTheme.make(.ledger, dark: false),
                                        storeURL: URL(fileURLWithPath: out).appendingPathComponent("beaucoup/MacMoney.store"),
                                        today: Day.make(2026, 12, 18))
        XCTAssertNotNil(PDFDocument(url: url))
    }

    func testYearRowsAndYearChoices() {
        let rows = AnnualLoans.yearRows([(Day.make(2026, 12, 5), 100, 10, 1, 900), (Day.make(2027, 1, 5), 100, 9, 1, 800),
                                         (Day.make(2027, 2, 5), 100, 8, 1, 700), (Day.make(2028, 1, 5), 700, nil, nil, 0)], after: 2026)
        XCTAssertEqual(rows.map(\.year), [2027, 2028])
        XCTAssertEqual(rows[0].principalCents, 200)
        XCTAssertEqual(rows[0].interestCents, 17)
        XCTAssertEqual(rows[0].remainingCents, 700)
        XCTAssertEqual(rows[0].count, 2)
        XCTAssertNil(rows[1].interestCents)
        XCTAssertEqual(AnnualReportData.years(firstDate: Day.make(2023, 5, 1), today: Day.make(2026, 12, 18)), [2026, 2025, 2024, 2023])
        XCTAssertEqual(AnnualReportData.defaultYear(today: Day.make(2026, 12, 18)), 2026)
        XCTAssertEqual(AnnualReportData.defaultYear(today: Day.make(2027, 3, 2)), 2026)
        XCTAssertEqual(AnnualText.euros(123_456), "1\u{00A0}235")
        XCTAssertEqual(AnnualText.dayLabel(Day.make(2026, 1, 1)), "1er janvier 2026")
    }
}
