import Foundation

/// Une ligne de rapport : une ventilation (hors virements entre comptes et opérations prévues).
struct ReportEntry: Equatable {
    var date: Date
    /// Montant signé de la ventilation (négatif = sortie d'argent).
    var amountCents: Int
    var kind: CategoryKind
    /// Catégorie principale (« Sans catégorie » si aucune) et sous-catégorie éventuelle (chemin sous la principale).
    var root: String
    var sub: String?
    var payee: String
    var account: String

    /// Part de dépense : positive pour une dépense, négative pour un remboursement ; 0 pour un revenu.
    var expenseCents: Int { kind == .expense ? -amountCents : 0 }
    var incomeCents: Int { kind == .income ? amountCents : 0 }
}

/// Mois civil.
struct ReportMonth: Hashable, Comparable, Identifiable {
    var year: Int
    var month: Int
    var id: Int { year * 100 + month }

    init(year: Int, month: Int) {
        let m0 = (year * 12 + (month - 1))
        self.year = m0 / 12
        self.month = m0 % 12 + 1
    }

    init(containing date: Date) {
        let c = Day.calendar.dateComponents([.year, .month], from: date)
        self.init(year: c.year!, month: c.month!)
    }

    var start: Date { Day.make(year, month, 1) }
    /// Premier jour du mois suivant (borne exclue).
    var end: Date { adding(1).start }
    var previous: ReportMonth { adding(-1) }
    func adding(_ n: Int) -> ReportMonth { ReportMonth(year: year, month: month + n) }

    static let names = ["janvier", "février", "mars", "avril", "mai", "juin", "juillet", "août",
                        "septembre", "octobre", "novembre", "décembre"]
    var label: String { "\(Self.names[month - 1]) \(year)" }
    var title: String { label.prefix(1).uppercased() + label.dropFirst() }

    /// Les `count` mois qui se terminent par `self` (le plus ancien d'abord).
    func lastMonths(_ count: Int) -> [ReportMonth] { (0..<count).map { adding($0 - count + 1) } }

    static func < (a: ReportMonth, b: ReportMonth) -> Bool { a.id < b.id }
}

/// Période choisie à l'écran Rapports.
enum ReportPeriod: String, CaseIterable, Identifiable {
    case thisMonth, lastMonth, last3Months, last12Months, thisYear, lastYear
    var id: String { rawValue }

    var label: String {
        switch self {
        case .thisMonth: "Ce mois-ci"
        case .lastMonth: "Le mois dernier"
        case .last3Months: "3 derniers mois"
        case .last12Months: "12 derniers mois"
        case .thisYear: "Cette année"
        case .lastYear: "L'an dernier"
        }
    }

    /// Mois couverts (le plus ancien d'abord).
    func months(today: Date = Date()) -> [ReportMonth] {
        let now = ReportMonth(containing: today)
        switch self {
        case .thisMonth: return [now]
        case .lastMonth: return [now.previous]
        case .last3Months: return now.lastMonths(3)
        case .last12Months: return now.lastMonths(12)
        case .thisYear: return (1...now.month).map { ReportMonth(year: now.year, month: $0) }
        case .lastYear: return (1...12).map { ReportMonth(year: now.year - 1, month: $0) }
        }
    }
}

enum Reports {
    struct Totals: Equatable {
        var income = 0
        var expense = 0
        var net: Int { income - expense }
    }

    struct CategoryLine: Equatable, Identifiable {
        var name: String
        var amountCents: Int
        var children: [CategoryLine] = []
        var id: String { name }
    }

    struct MonthTotals: Equatable, Identifiable {
        var month: ReportMonth
        var totals: Totals
        var id: Int { month.id }
    }

    struct PayeeLine: Equatable, Identifiable {
        var payee: String
        var amountCents: Int
        var count: Int
        var id: String { payee }
    }

    static let uncategorized = "Sans catégorie"
    static let others = "Autres"
    static let direct = "Sans sous-catégorie"

    static func inRange(_ e: ReportEntry, _ start: Date, _ end: Date) -> Bool { e.date >= start && e.date < end }

    static func totals(_ entries: [ReportEntry], from start: Date, to end: Date) -> Totals {
        entries.filter { inRange($0, start, end) }.reduce(into: Totals()) {
            $0.income += $1.incomeCents
            $0.expense += $1.expenseCents
        }
    }

    static func totals(_ entries: [ReportEntry], months: [ReportMonth]) -> Totals {
        guard let first = months.first, let last = months.last else { return Totals() }
        return totals(entries, from: first.start, to: last.end)
    }

    static func monthly(_ entries: [ReportEntry], months: [ReportMonth]) -> [MonthTotals] {
        months.map { MonthTotals(month: $0, totals: totals(entries, from: $0.start, to: $0.end)) }
    }

    /// Moyenne mensuelle (arrondie au centime) sur les mois donnés.
    static func average(_ entries: [ReportEntry], months: [ReportMonth]) -> Totals {
        guard !months.isEmpty else { return Totals() }
        let t = totals(entries, months: months)
        let n = Double(months.count)
        return Totals(income: Int((Double(t.income) / n).rounded()), expense: Int((Double(t.expense) / n).rounded()))
    }

    /// Dépenses par catégorie principale (montant net des remboursements ; seules les catégories en dépense
    /// positive sont gardées), décroissantes ; sous-catégories détaillées quand il y en a.
    static func expensesByCategory(_ entries: [ReportEntry], from start: Date, to end: Date) -> [CategoryLine] {
        let expenses = entries.filter { $0.kind == .expense && inRange($0, start, end) }
        let byRoot = Dictionary(grouping: expenses, by: \.root)
        let lines: [CategoryLine] = byRoot.map { root, items in
            let total = items.reduce(0) { $0 + $1.expenseCents }
            var children: [CategoryLine] = []
            if items.contains(where: { $0.sub != nil }) {
                children = Dictionary(grouping: items, by: { $0.sub ?? direct })
                    .map { CategoryLine(name: $0.key, amountCents: $0.value.reduce(0) { $0 + $1.expenseCents }) }
                    .filter { $0.amountCents != 0 }
                    .sorted(by: descending)
            }
            return CategoryLine(name: root, amountCents: total, children: children)
        }
        return lines.filter { $0.amountCents > 0 }.sorted(by: descending)
    }

    /// Pour l'anneau : les `maxSlices - 1` premières catégories, le reste regroupé dans « Autres ».
    static func slices(_ lines: [CategoryLine], maxSlices: Int = 8) -> [CategoryLine] {
        guard lines.count > maxSlices else { return lines }
        let kept = Array(lines.prefix(maxSlices - 1))
        let rest = lines.dropFirst(maxSlices - 1).reduce(0) { $0 + $1.amountCents }
        return kept + [CategoryLine(name: others, amountCents: rest)]
    }

    static func largestExpenses(_ entries: [ReportEntry], from start: Date, to end: Date, limit: Int = 10) -> [ReportEntry] {
        Array(entries.filter { inRange($0, start, end) && $0.expenseCents > 0 }
            .sorted { $0.expenseCents != $1.expenseCents ? $0.expenseCents > $1.expenseCents : $0.date < $1.date }
            .prefix(limit))
    }

    /// Bénéficiaires auxquels on a le plus payé (dépenses nettes), regroupés sans casse ni accents.
    static func topPayees(_ entries: [ReportEntry], from start: Date, to end: Date, limit: Int = 8) -> [PayeeLine] {
        let items = entries.filter { inRange($0, start, end) && $0.kind == .expense && !$0.payee.isEmpty }
        let groups = Dictionary(grouping: items, by: { CategoryPath.key($0.payee) })
        return groups.values.map { g in
            PayeeLine(payee: g[0].payee, amountCents: g.reduce(0) { $0 + $1.expenseCents }, count: g.count)
        }
        .filter { $0.amountCents > 0 }
        .sorted { $0.amountCents != $1.amountCents ? $0.amountCents > $1.amountCents : $0.payee < $1.payee }
        .prefix(limit).map { $0 }
    }

    /// Variation en % arrondie ; nil si la référence est nulle.
    static func change(_ current: Int, from previous: Int) -> Int? {
        guard previous != 0 else { return nil }
        return Int((Double(current - previous) / Double(abs(previous)) * 100).rounded())
    }

    /// « +12 % », « −5 % », « = » ; « — » sans référence.
    static func changeLabel(_ current: Int, from previous: Int) -> String {
        guard let c = change(current, from: previous) else { return "—" }
        if c == 0 { return "=" }
        return c > 0 ? "+\(c) %" : "−\(-c) %"
    }

    private static func descending(_ a: CategoryLine, _ b: CategoryLine) -> Bool {
        a.amountCents != b.amountCents ? a.amountCents > b.amountCents : a.name < b.name
    }
}
