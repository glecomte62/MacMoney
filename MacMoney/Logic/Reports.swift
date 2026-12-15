import Foundation

/// Une ligne de rapport : une ventilation (hors virements entre comptes et opérations prévues).
struct ReportEntry: Equatable {
    var date: Date
    /// Montant signé de la ventilation (négatif = sortie d'argent).
    var amountCents: Int
    /// Type de la catégorie (indicatif : comme iCompta, un montant négatif est une dépense, positif un revenu).
    var kind: CategoryKind
    /// Catégorie du rapport (« Sans catégorie » si aucune) et détail éventuel (chemin sous elle).
    var root: String
    var sub: String?
    var payee: String
    var account: String
    /// Catégorie principale quand la ligne est une sous-catégorie (regroupement par sous-catégorie).
    var parent: String? = nil
    /// Chemin complet de la catégorie (principale d'abord) ; [« Sans catégorie »] si aucune.
    var path: [String] = []
    /// Opération marquée « Remboursement » : son entrée d'argent réduit les dépenses au lieu de compter en revenu.
    var isRefund = false
    /// Opération d'origine (ouverture dans le registre depuis le rapport).
    var transactionUID: UUID? = nil

    /// Comme iCompta : la sortie d'argent est une dépense, l'entrée un revenu, dans la même catégorie ; un
    /// remboursement est une dépense négative.
    var expenseCents: Int { isRefund ? -amountCents : max(-amountCents, 0) }
    var incomeCents: Int { isRefund ? 0 : max(amountCents, 0) }
    var fullPath: [String] { path.isEmpty ? [root] + (sub.map { [$0] } ?? []) : path }
}

/// Niveau de regroupement des rapports.
enum ReportGrouping: String, CaseIterable, Identifiable {
    /// Sous-catégories de premier niveau (Courses, Crédits…) ; une principale sans sous-catégorie reste telle quelle.
    case sub
    /// Catégories principales.
    case main
    var id: String { rawValue }
    var label: String {
        switch self {
        case .sub: "Par sous-catégorie"
        case .main: "Par catégorie principale"
        }
    }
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
    case thisMonth, lastMonth, chosenMonth, last3Months, last12Months, thisYear, lastYear
    var id: String { rawValue }

    var label: String {
        switch self {
        case .thisMonth: "Ce mois-ci"
        case .lastMonth: "Le mois dernier"
        case .chosenMonth: "Un mois au choix"
        case .last3Months: "3 derniers mois"
        case .last12Months: "12 derniers mois"
        case .thisYear: "Cette année"
        case .lastYear: "L'an dernier"
        }
    }

    /// Mois couverts (le plus ancien d'abord).
    /// `chosen` : identifiant (année × 100 + mois) du mois retenu pour `.chosenMonth`.
    func months(today: Date = Date(), chosen: Int? = nil) -> [ReportMonth] {
        let now = ReportMonth(containing: today)
        switch self {
        case .thisMonth: return [now]
        case .chosenMonth:
            guard let chosen, chosen > 0 else { return [now.previous] }
            return [ReportMonth(year: chosen / 100, month: chosen % 100)]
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
        var parent: String? = nil
        var id: String { name }
    }

    /// Ligne de l'arbre des catégories (façon iCompta) : dépenses et revenus séparés.
    struct TreeNode: Equatable, Identifiable {
        var name: String
        /// Chemin « A › B › C », identifiant stable.
        var key: String
        var level: Int
        var expense: Int
        var income: Int
        var children: [TreeNode] = []
        var net: Int { income - expense }
        var id: String { key }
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
    static let loanRepayment = "Remboursements de prêts"
    static let transfers = "Virements"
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

    /// Dépenses par catégorie, décroissantes ; détail quand il y en a.
    static func expensesByCategory(_ entries: [ReportEntry], from start: Date, to end: Date) -> [CategoryLine] {
        breakdown(entries, from: start, to: end, value: \.expenseCents)
    }

    /// Revenus par catégorie, décroissants.
    static func incomesByCategory(_ entries: [ReportEntry], from start: Date, to end: Date) -> [CategoryLine] {
        breakdown(entries, from: start, to: end, value: \.incomeCents)
    }

    private static func breakdown(_ entries: [ReportEntry], from start: Date, to end: Date,
                                  value: KeyPath<ReportEntry, Int>) -> [CategoryLine] {
        // Montants nets par catégorie (un remboursement réduit les dépenses) ; seules les lignes positives restent.
        let items = entries.filter { inRange($0, start, end) && $0[keyPath: value] != 0 }
        let lines: [CategoryLine] = Dictionary(grouping: items, by: \.root).map { root, group in
            let total = group.reduce(0) { $0 + $1[keyPath: value] }
            var children: [CategoryLine] = []
            if group.contains(where: { $0.sub != nil }) {
                children = Dictionary(grouping: group, by: { $0.sub ?? direct })
                    .map { CategoryLine(name: $0.key, amountCents: $0.value.reduce(0) { $0 + $1[keyPath: value] }) }
                    .filter { $0.amountCents > 0 }
                    .sorted(by: descending)
            }
            return CategoryLine(name: root, amountCents: total, children: children, parent: group[0].parent)
        }
        return lines.filter { $0.amountCents > 0 }.sorted(by: descending)
    }

    /// Arbre complet des catégories sur la période (dépenses et revenus séparés), dans l'ordre `order`
    /// (clé = chemin « A › B ») ; une catégorie employée directement alors qu'elle a des sous-catégories
    /// reçoit une ligne « Sans sous-catégorie ».
    static func tree(_ entries: [ReportEntry], from start: Date, to end: Date, order: [String: Int] = [:]) -> [TreeNode] {
        nodes(entries.filter { inRange($0, start, end) && $0.amountCents != 0 }, level: 0, prefix: [], order: order)
    }

    private static func nodes(_ items: [ReportEntry], level: Int, prefix: [String], order: [String: Int]) -> [TreeNode] {
        Dictionary(grouping: items, by: { $0.fullPath[level] }).map { name, group in
            let path = prefix + [name]
            let deeper = group.filter { $0.fullPath.count > level + 1 }
            var children = deeper.isEmpty ? [] : nodes(deeper, level: level + 1, prefix: path, order: order)
            let directOnes = group.filter { $0.fullPath.count == level + 1 }
            if !children.isEmpty && !directOnes.isEmpty {
                children.append(TreeNode(name: direct, key: (path + [direct]).joined(separator: " › "), level: level + 1,
                                         expense: directOnes.reduce(0) { $0 + $1.expenseCents },
                                         income: directOnes.reduce(0) { $0 + $1.incomeCents }))
            }
            return TreeNode(name: name, key: path.joined(separator: " › "), level: level,
                            expense: group.reduce(0) { $0 + $1.expenseCents }, income: group.reduce(0) { $0 + $1.incomeCents },
                            children: children)
        }
        .sorted { a, b in
            let oa = order[a.key] ?? (a.name == direct ? Int.max : -1), ob = order[b.key] ?? (b.name == direct ? Int.max : -1)
            if oa != ob { return oa < ob }
            return a.expense + a.income != b.expense + b.income ? a.expense + a.income > b.expense + b.income : a.name < b.name
        }
    }

    /// Part en % arrondie à 2 décimales près, façon iCompta (« 3,91 % ») ; 0 si le total est nul.
    static func share(_ part: Int, of total: Int) -> Double {
        guard total != 0 else { return 0 }
        return (Double(part) / Double(total) * 10_000).rounded() / 100
    }

    /// Pour l'anneau : les `maxSlices - 1` premières catégories, le reste regroupé dans « Autres ».
    static func slices(_ lines: [CategoryLine], maxSlices: Int = 8) -> [CategoryLine] {
        guard lines.count > maxSlices else { return lines }
        let kept = Array(lines.prefix(maxSlices - 1))
        let rest = lines.dropFirst(maxSlices - 1).reduce(0) { $0 + $1.amountCents }
        return kept + [CategoryLine(name: others, amountCents: rest)]
    }

    /// Opérations d'une ligne de l'arbre (clé « A › B », ou « A › Sans sous-catégorie » pour celles portées
    /// directement par A), par date décroissante.
    static func operations(_ entries: [ReportEntry], treeKey: String, from start: Date, to end: Date) -> [ReportEntry] {
        var path = treeKey.components(separatedBy: " › ")
        let directOnly = path.last == direct
        if directOnly { path.removeLast() }
        return entries.filter { e in
            guard inRange(e, start, end), e.amountCents != 0, e.fullPath.count >= path.count,
                  Array(e.fullPath.prefix(path.count)) == path else { return false }
            return !directOnly || e.fullPath.count == path.count
        }
        .sorted { ($0.date, $0.account, $0.payee) > ($1.date, $1.account, $1.payee) }
    }

    /// Toutes les opérations comptées dans le rapport sur la période (une ligne par ventilation), par date puis compte.
    static func operations(_ entries: [ReportEntry], from start: Date, to end: Date) -> [ReportEntry] {
        entries.filter { inRange($0, start, end) }
            .sorted { ($0.date, $0.account, $0.payee, $0.amountCents) < ($1.date, $1.account, $1.payee, $1.amountCents) }
    }

    static func largestExpenses(_ entries: [ReportEntry], from start: Date, to end: Date, limit: Int = 10) -> [ReportEntry] {
        Array(entries.filter { inRange($0, start, end) && $0.amountCents < 0 }
            .sorted { $0.expenseCents != $1.expenseCents ? $0.expenseCents > $1.expenseCents : $0.date < $1.date }
            .prefix(limit))
    }

    /// Bénéficiaires auxquels on a le plus payé (dépenses nettes), regroupés sans casse ni accents.
    static func topPayees(_ entries: [ReportEntry], from start: Date, to end: Date, limit: Int = 8) -> [PayeeLine] {
        let items = entries.filter { inRange($0, start, end) && $0.amountCents < 0 && !$0.payee.isEmpty }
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
