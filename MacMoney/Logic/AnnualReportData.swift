import Foundation
import SwiftData

/// Un prêt vu sur une année : capital au début et à la fin, ce qui a été remboursé, intérêts et assurance (si les
/// conditions sont saisies), capital restant dû à la fin de chaque mois et suite du remboursement par année.
struct AnnualLoan: Identifiable {
    struct MonthPoint: Identifiable, Equatable {
        var month: ReportMonth
        /// Capital restant dû à la fin du mois.
        var remainingCents: Int
        var id: Int { month.id }
    }

    /// Une année du remboursement : capital, intérêts et assurance payés, capital restant dû au 31 décembre.
    struct YearRow: Identifiable, Equatable {
        var year: Int
        var principalCents: Int
        var interestCents: Int?
        var insuranceCents: Int?
        var remainingCents: Int
        var count: Int
        var id: Int { year }
    }

    var key: String
    var name: String
    var colorIndex: Int
    /// Conditions saisies (tableau d'amortissement exact) ; sinon estimation d'après le compte.
    var hasSchedule: Bool
    var startRemainingCents: Int
    var endRemainingCents: Int
    /// Capital remboursé dans l'année.
    var repaidCents: Int
    /// Capital emprunté dans l'année (déblocage du prêt).
    var borrowedCents: Int
    var interestCents: Int?
    var insuranceCents: Int?
    /// Mensualité (assurance comprise) de la dernière échéance de l'année, ou de la prochaine.
    var monthlyCents: Int
    var endMonth: Date?
    var rateMillis: Int?
    var principalCents: Int?
    var durationMonths: Int?
    /// Échéances de l'année (conditions saisies seulement).
    var installments: [Installment]
    var points: [MonthPoint]
    /// Années suivantes jusqu'à la fin du prêt.
    var future: [YearRow]
    var id: String { key }
    var isEstimated: Bool { !hasSchedule }
    /// Coût restant (intérêts + assurance) après l'année, si connu.
    var remainingCostCents: Int? {
        guard hasSchedule else { return nil }
        return future.reduce(0) { $0 + ($1.interestCents ?? 0) + ($1.insuranceCents ?? 0) }
    }
}

/// Le détail d'un mois dans le rapport annuel.
struct AnnualMonthDetail: Identifiable {
    var month: ReportMonth
    var totals: Reports.Totals
    var categories: [Reports.CategoryLine]
    var largest: [ReportEntry]
    var count: Int
    var id: Int { month.id }
}

/// Toutes les données du rapport annuel.
struct AnnualReportData {
    var year: Int
    /// Mois couverts (l'année en cours s'arrête au mois actuel).
    var months: [ReportMonth]
    var isPartial: Bool
    /// Date de fin des soldes (exclue) : 1er janvier suivant, ou demain pour l'année en cours.
    var periodEnd: Date
    /// Données de l'année sous la forme des rapports mensuels (catégories, arbre, opérations…).
    var report: ReportData
    var previousTotals: Reports.Totals
    var hasPrevious: Bool
    /// Mois de l'année (seulement les mois couverts) et ceux de l'année précédente (12). Les totaux, dépenses et
    /// revenus de l'année précédente portent sur les mêmes mois que l'année du rapport.
    var monthly: [Reports.MonthTotals]
    var previousMonthly: [Reports.MonthTotals]
    /// Dépenses et revenus de l'année précédente par ligne de catégorie.
    var previousExpenses: [String: Int]
    var previousIncomes: [String: Int]
    /// Dépenses et revenus par ligne de catégorie puis par mois (1…12).
    var expenseByMonth: [String: [Int: Int]]
    var incomeByMonth: [String: [Int: Int]]
    /// Mensualités de crédits payées (catégories crédit / prêt / intérêts, remboursements de prêts) par mois.
    var loanPaymentsByMonth: [Int: Int]
    var salaryCents: Int
    var operationCount: Int
    var loans: [AnnualLoan]
    var details: [AnnualMonthDetail]

    var loanPaymentsCents: Int { loanPaymentsByMonth.values.reduce(0, +) }

    /// Part des revenus mise de côté (solde ÷ revenus), en % arrondi ; nil sans revenus.
    var savingsRate: Int? {
        guard report.totals.income > 0 else { return nil }
        return Int((Double(report.totals.net) / Double(report.totals.income) * 100).rounded())
    }

    /// Mensualités de crédits ÷ salaires et pensions, en % arrondi ; nil sans salaire.
    var debtRatio: Int? {
        guard salaryCents > 0 else { return nil }
        return Int((Double(loanPaymentsCents) / Double(salaryCents) * 100).rounded())
    }

    var monthlyAverage: Reports.Totals {
        let n = max(months.count, 1)
        return Reports.Totals(income: Int((Double(report.totals.income) / Double(n)).rounded()),
                              expense: Int((Double(report.totals.expense) / Double(n)).rounded()))
    }

    /// Mois aux dépenses les plus fortes et les plus faibles.
    var costliestMonth: Reports.MonthTotals? { monthly.filter { $0.totals.expense > 0 }.max { $0.totals.expense < $1.totals.expense } }
    var cheapestMonth: Reports.MonthTotals? { monthly.filter { $0.totals.expense > 0 }.min { $0.totals.expense < $1.totals.expense } }

    /// Épargne cumulée (solde des mois depuis janvier) à la fin de chaque mois.
    var cumulative: [(month: ReportMonth, cents: Int)] {
        var running = 0
        return monthly.map { running += $0.totals.net; return ($0.month, running) }
    }

    /// Années proposées : de la plus ancienne opération à l'année en cours.
    static func years(firstDate: Date?, today: Date = Date()) -> [Int] {
        let now = ReportMonth(containing: today).year
        let first = firstDate.map { ReportMonth(containing: $0).year } ?? now
        return Array((min(first, now)...now).reversed())
    }

    /// Année proposée par défaut : l'année en cours à partir de novembre, sinon l'année précédente.
    static func defaultYear(today: Date = Date()) -> Int {
        let m = ReportMonth(containing: today)
        return m.month >= 11 ? m.year : m.year - 1
    }

    @MainActor
    static func make(year: Int, accounts all: [Account], categories: [Category], grouping: ReportGrouping = .sub,
                     today: Date = Date(), archived: (String) -> Bool = { _ in false }) -> AnnualReportData {
        let now = ReportMonth(containing: today)
        let isPartial = year == now.year
        let lastMonth = isPartial ? now.month : 12
        let months = (1...max(lastMonth, 1)).map { ReportMonth(year: year, month: $0) }
        let yearStart = Day.make(year, 1, 1)
        let yearEnd = Day.make(year + 1, 1, 1)
        let tomorrow = Day.calendar.date(byAdding: .day, value: 1, to: Day.normalize(today)) ?? yearEnd
        let periodEnd = isPartial ? min(tomorrow, yearEnd) : yearEnd
        let end = months.last!.end

        let accounts = ReportSource.accounts(all)
        let loaded = ReportSource.realTransactions(of: accounts)
        let entries = ReportSource.entries(accounts: accounts, grouping: grouping, loaded: loaded)
        let yearEntries = entries.filter { Reports.inRange($0, yearStart, end) }
        let lineCategories = ReportSource.lineCategories(categories, grouping: grouping)
        let style = ReportSource.treeStyle(categories)
        let previousMonths = (1...12).map { ReportMonth(year: year - 1, month: $0) }

        let report = ReportData(
            months: months,
            totals: Reports.totals(yearEntries, from: yearStart, to: end),
            previous: nil, average: nil,
            categories: Reports.expensesByCategory(yearEntries, from: yearStart, to: end),
            incomes: Reports.incomesByCategory(yearEntries, from: yearStart, to: end),
            tree: Reports.tree(yearEntries, from: yearStart, to: end, order: ReportSource.treeOrder(categories)),
            treeColors: style.colors, treeSymbols: style.symbols,
            monthly: Reports.monthly(yearEntries, months: (1...12).map { ReportMonth(year: year, month: $0) }),
            accounts: ReportSource.accountLines(accounts, from: yearStart, to: periodEnd, archived: archived, loaded: loaded),
            largest: Reports.largestExpenses(yearEntries, from: yearStart, to: end, limit: 20),
            operations: Reports.operations(yearEntries, from: yearStart, to: end),
            payees: Reports.topPayees(yearEntries, from: yearStart, to: end, limit: 10),
            colors: ReportColors(roots: lineCategories, dark: false),
            symbols: Dictionary(lineCategories.map { ($0.name, $0.displaySymbol) }, uniquingKeysWith: { a, _ in a }))

        // Année en cours : comparée aux mêmes mois de l'année précédente.
        let previousEnd = ReportMonth(year: year - 1, month: months.count).end
        let previousEntries = entries.filter { Reports.inRange($0, Day.make(year - 1, 1, 1), previousEnd) }
        func byRoot(_ lines: [Reports.CategoryLine]) -> [String: Int] {
            Dictionary(lines.map { ($0.name, $0.amountCents) }, uniquingKeysWith: +)
        }
        var expenseByMonth: [String: [Int: Int]] = [:], incomeByMonth: [String: [Int: Int]] = [:]
        var details: [AnnualMonthDetail] = []
        var loanPayments: [Int: Int] = [:]
        for m in months {
            let monthEntries = yearEntries.filter { Reports.inRange($0, m.start, m.end) }
            let expenses = Reports.expensesByCategory(monthEntries, from: m.start, to: m.end)
            for line in expenses { expenseByMonth[line.name, default: [:]][m.month] = line.amountCents }
            for line in Reports.incomesByCategory(monthEntries, from: m.start, to: m.end) {
                incomeByMonth[line.name, default: [:]][m.month] = line.amountCents
            }
            let payments = monthEntries.filter(DebtRatio.isLoanPayment).reduce(0) { $0 + $1.expenseCents }
            if payments != 0 { loanPayments[m.month] = payments }
            details.append(AnnualMonthDetail(month: m, totals: Reports.totals(monthEntries, from: m.start, to: m.end),
                                             categories: expenses,
                                             largest: Reports.largestExpenses(monthEntries, from: m.start, to: m.end, limit: 8),
                                             count: monthEntries.count))
        }

        return AnnualReportData(
            year: year, months: months, isPartial: isPartial, periodEnd: periodEnd, report: report,
            previousTotals: Reports.totals(previousEntries, from: Day.make(year - 1, 1, 1), to: previousEnd),
            hasPrevious: !previousEntries.isEmpty,
            monthly: Reports.monthly(yearEntries, months: months),
            previousMonthly: Reports.monthly(entries.filter { Reports.inRange($0, Day.make(year - 1, 1, 1), yearStart) }, months: previousMonths),
            previousExpenses: byRoot(Reports.expensesByCategory(previousEntries, from: Day.make(year - 1, 1, 1), to: previousEnd)),
            previousIncomes: byRoot(Reports.incomesByCategory(previousEntries, from: Day.make(year - 1, 1, 1), to: previousEnd)),
            expenseByMonth: expenseByMonth, incomeByMonth: incomeByMonth,
            loanPaymentsByMonth: loanPayments,
            salaryCents: yearEntries.filter(DebtRatio.isSalary).reduce(0) { $0 + $1.incomeCents },
            operationCount: yearEntries.count,
            loans: AnnualLoans.make(all, year: year, periodEnd: periodEnd, archived: archived),
            details: details)
    }
}

/// Les prêts dans le rapport annuel.
@MainActor
enum AnnualLoans {
    /// Comptes de prêt visibles (hors groupes d'archives) qui ont eu un capital dû pendant l'année.
    static func make(_ accounts: [Account], year: Int, periodEnd: Date, archived: (String) -> Bool = { _ in false }) -> [AnnualLoan] {
        accounts.filter { $0.kind == .loan && !$0.hidden && !($0.group.map { archived($0.name) } ?? false) }
            .sorted { ($0.order, $0.name) < ($1.order, $1.name) }
            .compactMap { loan($0, year: year, periodEnd: periodEnd) }
            .enumerated().map { i, l in var l = l; l.colorIndex = i; return l }
    }

    static func loan(_ account: Account, year: Int, periodEnd: Date) -> AnnualLoan? {
        let yearStart = Day.make(year, 1, 1)
        let months = (1...12).map { ReportMonth(year: year, month: $0) }
        if account.hasLoanSchedule, let p = account.loanTerms?.parameters {
            let r = Amortization.schedule(p)
            if r.isUsable { return scheduled(account, p, r.installments, year: year) }
        }
        // Sans conditions : soldes du compte (capital restant dû = − solde).
        let dates = [yearStart] + months.map(\.end)
        let balances = ReportSource.balances(account, before: dates)
        let start = max(-balances[0], 0)
        let lastMonth = months.filter { $0.start < periodEnd }
        let endBalance = ReportSource.balances(account, before: [periodEnd])[0]
        let end = max(-endBalance, 0)
        let points = lastMonth.enumerated().map { i, m in AnnualLoan.MonthPoint(month: m, remainingCents: max(-balances[i + 1], 0)) }
        guard start > 0 || end > 0 || points.contains(where: { $0.remainingCents > 0 }) else { return nil }
        var repaid = 0, borrowed = 0
        for t in account.transactions where !t.isPlanned && t.date >= yearStart && t.date < periodEnd {
            if t.amountCents > 0 { repaid += t.amountCents } else { borrowed -= t.amountCents }
        }
        // Suite estimée (capital seul) à partir de la fin de la période.
        let lastDay = Day.calendar.date(byAdding: .day, value: -1, to: periodEnd) ?? periodEnd
        let projection = LoanOutlook.project(account, today: lastDay)
        let future = yearRows(projection?.points.map { ($0.month, $0.paymentCents, nil as Int?, nil as Int?, $0.remainingCents) } ?? [],
                              after: year)
        return AnnualLoan(key: account.key, name: account.name, colorIndex: 0, hasSchedule: false,
                          startRemainingCents: start, endRemainingCents: end, repaidCents: repaid, borrowedCents: borrowed,
                          interestCents: nil, insuranceCents: nil, monthlyCents: projection?.monthlyCents ?? 0,
                          endMonth: end > 0 ? projection?.endMonth : nil, rateMillis: nil, principalCents: nil, durationMonths: nil,
                          installments: [], points: points, future: future)
    }

    private static func scheduled(_ account: Account, _ p: LoanParameters, _ rows: [Installment], year: Int) -> AnnualLoan? {
        let yearStart = Day.make(year, 1, 1), yearEnd = Day.make(year + 1, 1, 1)
        let before = rows.filter { $0.date < yearStart }
        let inYear = rows.filter { $0.date >= yearStart && $0.date < yearEnd }
        // Aucune échéance dans l'année : prêt pas encore commencé ou déjà remboursé.
        guard !inYear.isEmpty else { return nil }
        let start = before.last?.remainingCents ?? p.principalCents
        let end = inYear.last?.remainingCents ?? start
        let points = (1...12).map { m -> AnnualLoan.MonthPoint in
            let month = ReportMonth(year: year, month: m)
            let remaining = rows.last(where: { $0.date < month.end })?.remainingCents ?? p.principalCents
            return AnnualLoan.MonthPoint(month: month, remainingCents: remaining)
        }
        let future = yearRows(rows.filter { $0.date >= yearEnd }.map { ($0.date, $0.principalCents, $0.interestCents, $0.insuranceCents, $0.remainingCents) },
                              after: year)
        return AnnualLoan(key: account.key, name: account.name, colorIndex: 0, hasSchedule: true,
                          startRemainingCents: start, endRemainingCents: end,
                          repaidCents: inYear.reduce(0) { $0 + $1.principalCents },
                          borrowedCents: rows.first.map { $0.date >= yearStart && $0.date < yearEnd } == true ? p.principalCents : 0,
                          interestCents: inYear.reduce(0) { $0 + $1.interestCents },
                          insuranceCents: inYear.reduce(0) { $0 + $1.insuranceCents },
                          monthlyCents: (inYear.last ?? rows.first(where: { $0.date >= yearEnd }))?.totalCents ?? 0,
                          endMonth: rows.last?.date, rateMillis: p.annualRateMillis, principalCents: p.principalCents,
                          durationMonths: p.months, installments: inYear, points: points, future: future)
    }

    /// Regroupe des échéances (date, capital, intérêts, assurance, restant dû après) par année civile après `year`.
    static func yearRows(_ items: [(Date, Int, Int?, Int?, Int)], after year: Int) -> [AnnualLoan.YearRow] {
        var rows: [Int: AnnualLoan.YearRow] = [:]
        for (date, principal, interest, insurance, remaining) in items {
            let y = ReportMonth(containing: date).year
            guard y > year else { continue }
            var row = rows[y] ?? AnnualLoan.YearRow(year: y, principalCents: 0, interestCents: interest.map { _ in 0 },
                                                    insuranceCents: insurance.map { _ in 0 }, remainingCents: remaining, count: 0)
            row.principalCents += principal
            if let interest { row.interestCents = (row.interestCents ?? 0) + interest }
            if let insurance { row.insuranceCents = (row.insuranceCents ?? 0) + insurance }
            row.remainingCents = remaining
            row.count += 1
            rows[y] = row
        }
        return rows.values.sorted { $0.year < $1.year }
    }
}
