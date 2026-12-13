import XCTest
@testable import MacMoney

final class ReportsTests: XCTestCase {
    func e(_ y: Int, _ m: Int, _ d: Int, _ amount: Int, _ root: String = "Alimentation", _ sub: String? = nil,
           kind: CategoryKind = .expense, payee: String = "Fictif") -> ReportEntry {
        ReportEntry(date: Day.make(y, m, d), amountCents: amount, kind: kind, root: root, sub: sub, payee: payee, account: "Courant fictif")
    }

    func testMonths() {
        let dec = ReportMonth(year: 2026, month: 12)
        XCTAssertEqual(dec.adding(1), ReportMonth(year: 2027, month: 1))
        XCTAssertEqual(ReportMonth(year: 2026, month: 1).previous, ReportMonth(year: 2025, month: 12))
        XCTAssertEqual(dec.end, Day.make(2027, 1, 1))
        XCTAssertEqual(dec.label, "décembre 2026")
        XCTAssertEqual(dec.title, "Décembre 2026")
        XCTAssertEqual(dec.lastMonths(3).map(\.month), [10, 11, 12])
        XCTAssertEqual(ReportMonth(containing: Day.make(2026, 8, 31)), ReportMonth(year: 2026, month: 8))
    }

    func testPeriods() {
        let today = Day.make(2026, 3, 15)
        XCTAssertEqual(ReportPeriod.thisMonth.months(today: today), [ReportMonth(year: 2026, month: 3)])
        XCTAssertEqual(ReportPeriod.lastMonth.months(today: today), [ReportMonth(year: 2026, month: 2)])
        XCTAssertEqual(ReportPeriod.thisYear.months(today: today).count, 3)
        XCTAssertEqual(ReportPeriod.last12Months.months(today: today).first, ReportMonth(year: 2025, month: 4))
        XCTAssertEqual(ReportPeriod.lastYear.months(today: today).last, ReportMonth(year: 2025, month: 12))
        XCTAssertEqual(ReportPeriod.chosenMonth.months(today: today, chosen: 202510), [ReportMonth(year: 2025, month: 10)])
        XCTAssertEqual(ReportPeriod.chosenMonth.months(today: today), [ReportMonth(year: 2026, month: 2)])
    }

    /// Comme iCompta : une entrée d'argent est un revenu, même dans une catégorie de dépenses.
    func testTotalsAreGrossLikeICompta() {
        let entries = [e(2026, 3, 1, -10_000), e(2026, 3, 2, 2_000), e(2026, 3, 3, 250_000, "Salaire", kind: .income),
                       e(2026, 4, 1, -99_999)]
        let t = Reports.totals(entries, months: [ReportMonth(year: 2026, month: 3)])
        XCTAssertEqual(t, Reports.Totals(income: 252_000, expense: 10_000))
        XCTAssertEqual(t.net, 242_000)
    }

    /// Reprise iCompta : un salaire dans une catégorie typée « dépense » compte en revenus.
    func testPositiveAmountCountsAsIncome() {
        let entries = [e(2026, 3, 1, 250_000, "Salaire"), e(2026, 3, 2, -10_000, "Courses"), e(2026, 3, 3, 1_000, "Courses")]
        let m = ReportMonth(year: 2026, month: 3)
        XCTAssertEqual(Reports.totals(entries, months: [m]), Reports.Totals(income: 251_000, expense: 10_000))
        XCTAssertEqual(Reports.incomesByCategory(entries, from: m.start, to: m.end).map(\.name), ["Salaire", "Courses"])
        XCTAssertEqual(Reports.expensesByCategory(entries, from: m.start, to: m.end).map(\.amountCents), [10_000])
        XCTAssertTrue(Reports.largestExpenses(entries, from: m.start, to: m.end).allSatisfy { $0.root == "Courses" })
    }

    func testTreeLikeICompta() {
        func t(_ d: Int, _ a: Int, _ path: [String]) -> ReportEntry {
            ReportEntry(date: Day.make(2026, 10, d), amountCents: a, kind: .expense, root: path[0], sub: nil,
                        payee: "Fictif", account: "Courant fictif", path: path)
        }
        let entries = [t(1, -84_101, ["Mission", "Strasbourg"]), t(2, 131_196, ["Mission", "Strasbourg"]),
                       t(3, -23_400, ["Mission", "Séminaire"]), t(4, 1_034_705, ["Salaire"]),
                       t(5, -60_491, ["Fixes", "Crédits", "Espace"]), t(6, -17_357, ["Fixes", "Assurances"]),
                       t(7, -2_068, ["Fixes", "Assurances", "Incendie"])]
        let m = ReportMonth(year: 2026, month: 10)
        let order = ["Mission": 0, "Mission › Strasbourg": 1, "Mission › Séminaire": 2, "Salaire": 3, "Fixes": 4]
        let tree = Reports.tree(entries, from: m.start, to: m.end, order: order)
        XCTAssertEqual(tree.map(\.name), ["Mission", "Salaire", "Fixes"])
        XCTAssertEqual(tree[0].expense, 107_501); XCTAssertEqual(tree[0].income, 131_196); XCTAssertEqual(tree[0].net, 23_695)
        XCTAssertEqual(tree[0].children.map(\.name), ["Strasbourg", "Séminaire"])
        XCTAssertEqual(tree[2].children.first { $0.name == "Crédits" }?.children.map(\.key), ["Fixes › Crédits › Espace"])
        XCTAssertEqual(tree[2].children.first { $0.name == "Assurances" }?.children.map(\.name), ["Incendie", Reports.direct])
        XCTAssertEqual(Reports.share(84_101, of: 107_501), 78.23)
        XCTAssertEqual(CategoryTreeTable.percent(78.23), "78,23 %")
    }

    func testMonthlyAndAverage() {
        let months = ReportMonth(year: 2026, month: 3).lastMonths(3)
        let entries = [e(2026, 1, 5, -3_000), e(2026, 3, 5, -1_000)]
        XCTAssertEqual(Reports.monthly(entries, months: months).map(\.totals.expense), [3_000, 0, 1_000])
        XCTAssertEqual(Reports.average(entries, months: months).expense, 1_333)
    }

    func testCategoriesWithSubcategories() {
        let entries = [e(2026, 3, 1, -5_000, "Maison", "Énergie"), e(2026, 3, 2, -1_000, "Maison"),
                       e(2026, 3, 3, -8_000, "Alimentation"), e(2026, 3, 4, 500, "Loisirs"), e(2026, 3, 5, -700, "Loisirs", "Cinéma")]
        let m = ReportMonth(year: 2026, month: 3)
        let lines = Reports.expensesByCategory(entries, from: m.start, to: m.end)
        XCTAssertEqual(lines.map(\.name), ["Alimentation", "Maison", "Loisirs"])
        XCTAssertEqual(lines[1].children.map(\.name), ["Énergie", Reports.direct])
        XCTAssertEqual(lines[2].amountCents, 700)
        XCTAssertTrue(lines[0].children.isEmpty)
    }

    func testSlicesGroupOthers() {
        let lines = (1...10).map { Reports.CategoryLine(name: "C\($0)", amountCents: 1_000 - $0) }
        let s = Reports.slices(lines, maxSlices: 4)
        XCTAssertEqual(s.map(\.name), ["C1", "C2", "C3", Reports.others])
        XCTAssertEqual(s.last?.amountCents, lines.dropFirst(3).reduce(0) { $0 + $1.amountCents })
        XCTAssertEqual(Reports.slices(Array(lines.prefix(3)), maxSlices: 4).count, 3)
    }

    func testLargestAndPayees() {
        let entries = [e(2026, 3, 1, -5_000, payee: "Garage fictif"), e(2026, 3, 2, -9_000, payee: "Épicerie fictive"),
                       e(2026, 3, 3, -1_000, payee: "epicerie FICTIVE"), e(2026, 3, 4, 100_000, "Salaire", kind: .income, payee: "Employeur")]
        let m = ReportMonth(year: 2026, month: 3)
        XCTAssertEqual(Reports.largestExpenses(entries, from: m.start, to: m.end, limit: 2).map(\.amountCents), [-9_000, -5_000])
        let p = Reports.topPayees(entries, from: m.start, to: m.end)
        XCTAssertEqual(p.map(\.amountCents), [10_000, 5_000])
        XCTAssertEqual(p.first?.count, 2)
    }

    func testChange() {
        XCTAssertEqual(Reports.change(110, from: 100), 10)
        XCTAssertNil(Reports.change(5, from: 0))
        XCTAssertEqual(Reports.changeLabel(95, from: 100), "−5 %")
        XCTAssertEqual(Reports.changeLabel(100, from: 100), "=")
        XCTAssertEqual(Reports.changeLabel(1, from: 0), "—")
    }

    func testCompactAxisLabel() {
        XCTAssertEqual(Money.compact(850), "850\u{00A0}€")
        XCTAssertEqual(Money.compact(1_200), "1,2\u{00A0}k€")
        XCTAssertEqual(Money.compact(15_000), "15\u{00A0}k€")
        XCTAssertEqual(Money.compact(-3_000), "−3\u{00A0}k€")
    }
}
