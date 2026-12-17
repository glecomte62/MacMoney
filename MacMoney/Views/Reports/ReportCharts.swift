import AppKit
import Charts
import SwiftUI

/// Couleur de chaque catégorie du rapport : la sienne, sinon une teinte fixe attribuée dans l'ordre donné des
/// catégories (stable d'une période à l'autre) ; « Autres » et « Sans catégorie » en gris.
struct ReportColors {
    static let light: [UInt32] = [0x257DE0, 0xF47230, 0x00B894, 0xF2A600, 0xEE7FAC, 0x008A17, 0x6A4CE2, 0xEC4647]
    static let dark: [UInt32] = [0x338CED, 0xE76624, 0x00A888, 0xD28E05, 0xE24D8B, 0x0AAC23, 0x9887EF, 0xEB6263]
    var byName: [String: UInt32] = [:]
    var gray: UInt32 = 0x9C9C9C

    init(roots: [Category], dark: Bool) {
        let fallback = dark ? Self.dark : Self.light
        var slot = 0
        for c in roots where byName[c.name] == nil {
            if let own = c.displayColorHex { byName[c.name] = own } else { byName[c.name] = fallback[slot % fallback.count]; slot += 1 }
        }
        gray = dark ? 0x8A8A8A : 0xA8A8A8
    }

    init(byName: [String: UInt32]) { self.byName = byName }

    func color(_ name: String) -> Color { (byName[name] ?? gray).color }
}

/// Toutes les données d'un rapport sur une suite de mois (écran et PDF).
struct ReportData {
    var months: [ReportMonth]
    var totals: Reports.Totals
    var previous: Reports.Totals?
    var average: Reports.Totals?
    var categories: [Reports.CategoryLine]
    var incomes: [Reports.CategoryLine] = []
    /// Arbre complet des catégories (dépenses et revenus séparés), avec couleurs et symboles par chemin.
    var tree: [Reports.TreeNode] = []
    var treeColors: [String: UInt32] = [:]
    var treeSymbols: [String: String] = [:]
    var monthly: [Reports.MonthTotals]
    var wealth: [ReportSource.WealthPoint]
    var accounts: [ReportSource.AccountLine]
    var largest: [ReportEntry]
    /// Détail des opérations de la période (rapport PDF).
    var operations: [ReportEntry] = []
    var payees: [Reports.PayeeLine]
    var colors: ReportColors
    var symbols: [String: String]

    var expenseTotal: Int { categories.reduce(0) { $0 + $1.amountCents } }
    var incomeTotal: Int { incomes.reduce(0) { $0 + $1.amountCents } }

    /// `categories` : toutes les catégories ; les lignes suivent `grouping`.
    @MainActor
    static func make(accounts all: [Account], categories: [Category], grouping: ReportGrouping, months: [ReportMonth],
                     dark: Bool, today: Date = Date(), archived: (String) -> Bool = { _ in false }) -> ReportData {
        let accounts = ReportSource.accounts(all)
        // Une seule lecture des opérations (ventilations comprises) pour les catégories, soldes et patrimoine.
        let loaded = ReportSource.realTransactions(of: accounts)
        let entries = ReportSource.entries(accounts: accounts, grouping: grouping, loaded: loaded)
        let lineCategories = ReportSource.lineCategories(categories, grouping: grouping)
        let style = ReportSource.treeStyle(categories)
        let first = months.first ?? ReportMonth(containing: today), last = months.last ?? first
        let trend = last.lastMonths(12)
        let single = months.count == 1
        return ReportData(
            months: months,
            totals: Reports.totals(entries, months: months),
            previous: single ? Reports.totals(entries, months: [first.previous]) : nil,
            average: single ? Reports.average(entries, months: first.previous.lastMonths(12)) : nil,
            categories: Reports.expensesByCategory(entries, from: first.start, to: last.end),
            incomes: Reports.incomesByCategory(entries, from: first.start, to: last.end),
            tree: Reports.tree(entries, from: first.start, to: last.end, order: ReportSource.treeOrder(categories)),
            treeColors: style.colors, treeSymbols: style.symbols,
            monthly: Reports.monthly(entries, months: single ? trend : months),
            wealth: ReportSource.wealth(accounts, months: single ? trend : months, today: today, loaded: loaded),
            accounts: ReportSource.accountLines(accounts, month: last, archived: archived, loaded: loaded),
            largest: Reports.largestExpenses(entries, from: first.start, to: last.end),
            operations: Reports.operations(entries, from: first.start, to: last.end),
            payees: Reports.topPayees(entries, from: first.start, to: last.end),
            colors: ReportColors(roots: lineCategories, dark: dark),
            symbols: Dictionary(lineCategories.map { ($0.name, $0.displaySymbol) }, uniquingKeysWith: { a, _ in a }))
    }
}

/// Encadré « papier » des rapports.
struct ReportCard<Content: View>: View {
    var title: String
    @ViewBuilder var content: Content
    @Environment(\.theme) private var theme

    var body: some View {
        let p = theme.palette
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(theme.font(13, weight: .semibold, title: true)).foregroundStyle(p.registerText.color)
            content
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .background(p.paper.color)
        .clipShape(RoundedRectangle(cornerRadius: theme.style.cornerRadius, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: theme.style.cornerRadius, style: .continuous).strokeBorder(p.fieldBorder.color))
        .shadow(color: .black.opacity(theme.style.relief ? 0.15 : 0), radius: 2, y: 1)
    }
}

/// Revenus, dépenses, solde ; comparaison au mois précédent et à la moyenne quand il n'y a qu'un mois.
struct ReportSummary: View {
    var data: ReportData
    @Environment(\.theme) private var theme

    var body: some View {
        HStack(spacing: 10) {
            tile("Revenus", data.totals.income, data.previous?.income, data.average?.income, color: theme.palette.credit)
            tile("Dépenses", data.totals.expense, data.previous?.expense, data.average?.expense, color: theme.palette.debit)
            tile("Solde", data.totals.net, data.previous?.net, data.average?.net,
                 color: data.totals.net < 0 ? theme.palette.debit : theme.palette.registerText)
        }
    }

    private func tile(_ title: String, _ value: Int, _ previous: Int?, _ average: Int?, color: UInt32) -> some View {
        let p = theme.palette
        return ReportCard(title: title) {
            Text(Money.format(value, currency: true)).font(theme.font(22, weight: .semibold)).monospacedDigit()
                .foregroundStyle(color.color).lineLimit(1).minimumScaleFactor(0.6)
            if let previous {
                Text("Mois précédent : \(Money.format(previous, currency: true)) (\(Reports.changeLabel(value, from: previous)))")
                    .font(theme.font(10)).foregroundStyle(p.registerSecondaryText.color)
            }
            if let average {
                Text("Moyenne sur 12 mois : \(Money.format(average, currency: true))")
                    .font(theme.font(10)).foregroundStyle(p.registerSecondaryText.color)
            }
        }
    }
}

/// Anneau des dépenses par catégorie, avec sa légende (nom, montant, part).
struct CategoryDonut: View {
    var data: ReportData
    var interactive = true
    @State private var selectedValue: Int?
    @Environment(\.theme) private var theme

    private var slices: [Reports.CategoryLine] { Reports.slices(data.categories) }

    private var selected: Reports.CategoryLine? {
        guard let v = selectedValue else { return nil }
        var running = 0
        for s in slices { running += s.amountCents; if v <= running { return s } }
        return nil
    }

    var body: some View {
        let p = theme.palette
        let total = max(data.expenseTotal, 1)
        HStack(alignment: .center, spacing: 16) {
            Chart(slices) { s in
                SectorMark(angle: .value("Montant", s.amountCents), innerRadius: .ratio(0.62), angularInset: 1)
                    .cornerRadius(2)
                    .foregroundStyle(data.colors.color(s.name))
                    .opacity(selected == nil || selected?.name == s.name ? 1 : 0.35)
            }
            .chartLegend(.hidden)
            .modifier(AngleSelection(enabled: interactive, value: $selectedValue))
            .chartBackground { _ in
                VStack(spacing: 2) {
                    Text(selected?.name ?? "Dépenses").font(theme.font(10)).foregroundStyle(p.registerSecondaryText.color)
                        .lineLimit(2).multilineTextAlignment(.center)
                    Text(Money.format(selected?.amountCents ?? data.expenseTotal, currency: true))
                        .font(theme.font(13, weight: .semibold)).monospacedDigit().foregroundStyle(p.registerText.color)
                }
                .frame(width: 100)
            }
            .frame(width: 180, height: 180)
            VStack(alignment: .leading, spacing: 4) {
                ForEach(slices) { s in
                    HStack(spacing: 6) {
                        RoundedRectangle(cornerRadius: 2).fill(data.colors.color(s.name)).frame(width: 10, height: 10)
                        Text(s.name).lineLimit(1)
                        Spacer(minLength: 8)
                        Text(Money.format(s.amountCents, currency: true)).monospacedDigit()
                        Text("\(Int((Double(s.amountCents) / Double(total) * 100).rounded())) %")
                            .monospacedDigit().foregroundStyle(p.registerSecondaryText.color).frame(width: 38, alignment: .trailing)
                    }
                }
            }
            .font(theme.font(11)).foregroundStyle(p.registerText.color)
            .frame(maxWidth: 340)
        }
    }
}

private struct AngleSelection: ViewModifier {
    var enabled: Bool
    @Binding var value: Int?
    func body(content: Content) -> some View {
        if enabled { content.chartAngleSelection(value: $value) } else { content }
    }
}

/// Tableau des catégories (sous-catégories dépliables à l'écran, toutes affichées dans le PDF).
struct CategoryTable: View {
    var data: ReportData
    /// Revenus au lieu des dépenses.
    var income = false
    var expandAll = false
    var limit: Int?
    @State private var expanded: Set<String> = []
    @Environment(\.theme) private var theme

    /// PDF : nombre de lignes au plus (catégories et sous-catégories), le reste résumé en une ligne.
    var maxRows: Int?

    private struct Row: Identifiable { var line: Reports.CategoryLine; var level: Int; var open: Bool; var band: Int; var id: String }

    var body: some View {
        let p = theme.palette
        let source = income ? data.incomes : data.categories
        let total = max(income ? data.incomeTotal : data.expenseTotal, 1)
        let lines = limit.map { Array(source.prefix($0)) } ?? source
        var rows: [Row] = []
        for (i, line) in lines.enumerated() {
            let open = expandAll || expanded.contains(line.name)
            rows.append(Row(line: line, level: 0, open: open, band: i, id: line.name))
            if open { rows += line.children.map { Row(line: $0, level: 1, open: false, band: i, id: line.name + "›" + $0.name) } }
        }
        let shown = maxRows.map { Array(rows.prefix($0)) } ?? rows
        let hidden = rows.count - shown.count
        return VStack(spacing: 0) {
            ForEach(shown) { r in row(r.line, total: total, level: r.level, open: r.open, odd: r.band % 2 == 1) }
            if hidden > 0 {
                Text("… et \(hidden) ligne\(hidden > 1 ? "s" : "") de plus (détail complet à l'écran Rapports)")
                    .foregroundStyle(p.registerSecondaryText.color).padding(.top, 4)
            }
        }
        .font(theme.font(11)).foregroundStyle(p.registerText.color)
    }

    private func row(_ line: Reports.CategoryLine, total: Int, level: Int, open: Bool, odd: Bool) -> some View {
        let p = theme.palette
        return HStack(spacing: 6) {
            if level == 0 {
                Image(systemName: line.children.isEmpty || expandAll ? "circle.fill" : (open ? "chevron.down" : "chevron.right"))
                    .font(.system(size: line.children.isEmpty || expandAll ? 5 : 9, weight: .semibold))
                    .foregroundStyle(p.registerSecondaryText.color).frame(width: 12)
                CategoryIconView(symbol: data.symbols[line.name] ?? CategoryIcons.neutral, colorHex: data.colors.byName[line.name])
                Text(line.name).fontWeight(.medium).lineLimit(1)
                if let parent = line.parent {
                    Text(parent).font(theme.font(9)).foregroundStyle(p.registerSecondaryText.color).lineLimit(1)
                }
            } else {
                Spacer().frame(width: 40)
                Text(line.name).foregroundStyle(p.registerSecondaryText.color)
            }
            Spacer(minLength: 8)
            Text(Money.format(line.amountCents, currency: true)).monospacedDigit()
            Text("\(Int((Double(line.amountCents) / Double(total) * 100).rounded())) %")
                .monospacedDigit().foregroundStyle(p.registerSecondaryText.color).frame(width: 38, alignment: .trailing)
        }
        .padding(.horizontal, 6).padding(.vertical, 3)
        .background((theme.alternatingRows && odd ? p.paperAlt : p.paper).color)
        .contentShape(Rectangle())
        .onTapGesture {
            guard level == 0, !line.children.isEmpty, !expandAll else { return }
            if expanded.contains(line.name) { expanded.remove(line.name) } else { expanded.insert(line.name) }
        }
    }
}

/// Revenus et dépenses par mois (barres côte à côte).
struct MonthlyBars: View {
    var data: ReportData
    var interactive = true
    @State private var selected: String?
    @Environment(\.theme) private var theme

    private struct Bar: Identifiable { var month: ReportMonth; var series: String; var cents: Int; var id: String { "\(month.id)\(series)" } }

    private var bars: [Bar] {
        data.monthly.flatMap { [Bar(month: $0.month, series: "Revenus", cents: $0.totals.income),
                                Bar(month: $0.month, series: "Dépenses", cents: $0.totals.expense)] }
    }

    static func axisLabel(_ m: ReportMonth) -> String {
        let short = ["janv.", "févr.", "mars", "avr.", "mai", "juin", "juil.", "août", "sept.", "oct.", "nov.", "déc."]
        return m.month == 1 ? "\(short[0]) \(m.year % 100)" : short[m.month - 1]
    }

    var body: some View {
        let p = theme.palette
        Chart {
            ForEach(bars) { b in
                BarMark(x: .value("Mois", Self.axisLabel(b.month)), y: .value("Montant", Double(b.cents) / 100), width: .ratio(0.8))
                    .position(by: .value("Série", b.series), axis: .horizontal, span: .ratio(0.85))
                    .foregroundStyle(by: .value("Série", b.series))
                    .cornerRadius(3)
                    .opacity(selected == nil || selected == Self.axisLabel(b.month) ? 1 : 0.4)
            }
            if let selected, let m = data.monthly.first(where: { Self.axisLabel($0.month) == selected }) {
                RuleMark(x: .value("Mois", selected))
                    .foregroundStyle(p.registerSecondaryText.color.opacity(0.25))
                    .annotation(position: .top, overflowResolution: .init(x: .fit(to: .chart), y: .disabled)) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(m.month.title).fontWeight(.semibold)
                            Text("Revenus : \(Money.format(m.totals.income, currency: true))")
                            Text("Dépenses : \(Money.format(m.totals.expense, currency: true))")
                            Text("Solde : \(Money.format(m.totals.net, currency: true))")
                        }
                        .font(theme.font(10)).monospacedDigit().foregroundStyle(p.registerText.color)
                        .padding(6).background(p.fieldBackground.color)
                        .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(p.fieldBorder.color))
                    }
            }
        }
        .chartForegroundStyleScale(["Revenus": p.credit.color, "Dépenses": p.debit.color])
        .chartLegend(position: .top, alignment: .leading) {
            HStack(spacing: 12) {
                ForEach([("Revenus", p.credit), ("Dépenses", p.debit)], id: \.0) { name, color in
                    HStack(spacing: 4) {
                        RoundedRectangle(cornerRadius: 2).fill(color.color).frame(width: 10, height: 10)
                        Text(name).foregroundStyle(p.registerText.color)
                    }
                }
            }
        }
        .chartYAxis {
            AxisMarks { v in
                AxisGridLine().foregroundStyle(p.paperLine.color)
                AxisValueLabel { if let d = v.as(Double.self) { Text(Money.compact(d)).foregroundStyle(p.registerSecondaryText.color) } }
            }
        }
        .chartXAxis { AxisMarks { v in AxisValueLabel { if let t = v.as(String.self) { Text(t).foregroundStyle(p.registerSecondaryText.color) } } } }
        .modifier(XSelection(enabled: interactive, value: $selected))
        .font(theme.font(10))
    }
}

private struct XSelection: ViewModifier {
    var enabled: Bool
    @Binding var value: String?
    func body(content: Content) -> some View {
        if enabled { content.chartXSelection(value: $value) } else { content }
    }
}

/// Patrimoine en fin de mois (courbe ; axe des mois comme les barres, pour des étiquettes centrées).
struct WealthChart: View {
    var data: ReportData
    var interactive = true
    @State private var selected: String?
    @Environment(\.theme) private var theme

    var body: some View {
        let p = theme.palette
        let accent = theme.accent.color
        let values = data.wealth.map { Double($0.cents) / 100 }
        let lo = values.min() ?? 0, hi = values.max() ?? 0
        let pad = max((hi - lo) * 0.15, 1)
        let point = selected.flatMap { s in data.wealth.first { MonthlyBars.axisLabel($0.month) == s } }
        Chart {
            ForEach(data.wealth) { w in
                let x = MonthlyBars.axisLabel(w.month)
                AreaMark(x: .value("Mois", x), yStart: .value("Bas", lo - pad), yEnd: .value("Patrimoine", Double(w.cents) / 100))
                    .foregroundStyle(accent.opacity(0.12))
                LineMark(x: .value("Mois", x), y: .value("Patrimoine", Double(w.cents) / 100))
                    .foregroundStyle(accent).lineStyle(StrokeStyle(lineWidth: 2))
            }
            if let point {
                let x = MonthlyBars.axisLabel(point.month)
                RuleMark(x: .value("Mois", x)).foregroundStyle(p.registerSecondaryText.color.opacity(0.3))
                PointMark(x: .value("Mois", x), y: .value("Patrimoine", Double(point.cents) / 100))
                    .foregroundStyle(accent).symbolSize(70)
                    .annotation(position: .top, overflowResolution: .init(x: .fit(to: .chart), y: .disabled)) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Fin \(point.month.label)").fontWeight(.semibold)
                            Text(Money.format(point.cents, currency: true))
                        }
                        .font(theme.font(10)).monospacedDigit().foregroundStyle(p.registerText.color)
                        .padding(6).background(p.fieldBackground.color)
                        .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(p.fieldBorder.color))
                    }
            }
        }
        .chartYScale(domain: (lo - pad)...(hi + pad))
        .chartYAxis {
            AxisMarks { v in
                AxisGridLine().foregroundStyle(p.paperLine.color)
                AxisValueLabel { if let d = v.as(Double.self) { Text(Money.compact(d)).foregroundStyle(p.registerSecondaryText.color) } }
            }
        }
        .chartXAxis { AxisMarks { v in AxisValueLabel { if let t = v.as(String.self) { Text(t).foregroundStyle(p.registerSecondaryText.color) } } } }
        .modifier(XSelection(enabled: interactive, value: $selected))
        .font(theme.font(10))
    }
}

/// Soldes des comptes en début et fin de période.
struct AccountBalancesTable: View {
    var data: ReportData
    @Environment(\.theme) private var theme

    var body: some View {
        let p = theme.palette
        let start = data.accounts.reduce(0) { $0 + $1.start }, end = data.accounts.reduce(0) { $0 + $1.end }
        Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 4) {
            GridRow {
                Text("Compte"); Text("Début").gridColumnAlignment(.trailing); Text("Fin").gridColumnAlignment(.trailing)
                Text("Variation").gridColumnAlignment(.trailing)
            }
            .foregroundStyle(p.registerSecondaryText.color)
            ForEach(data.accounts) { a in
                GridRow {
                    Text(a.name).lineLimit(1)
                    amount(a.start); amount(a.end); amount(a.end - a.start, signed: true)
                }
            }
            Divider()
            GridRow { Text("Total").fontWeight(.semibold); amount(start).fontWeight(.semibold); amount(end).fontWeight(.semibold); amount(end - start, signed: true) }
        }
        .font(theme.font(11)).foregroundStyle(p.registerText.color)
    }

    private func amount(_ v: Int, signed: Bool = false) -> Text {
        Text((signed && v > 0 ? "+" : "") + Money.format(v, currency: true)).monospacedDigit()
            .foregroundStyle((v < 0 ? theme.palette.debit : theme.palette.registerText).color)
    }
}

/// Plus grosses dépenses et bénéficiaires principaux.
/// Détail des opérations : date, compte, bénéficiaire, catégorie, dépense, revenu (lignes `rowRange` seulement).
struct OperationsTable: View {
    var data: ReportData
    var rowRange: Range<Int>
    /// Ligne de total sous la dernière page.
    var showTotal = false
    @Environment(\.theme) private var theme

    var body: some View {
        let p = theme.palette
        let rows = Array(data.operations[rowRange.clamped(to: 0..<data.operations.count)])
        VStack(spacing: 0) {
            line(date: "Date", account: "Compte", payee: "Bénéficiaire", category: "Catégorie", expense: "Dépense", income: "Revenu")
                .font(theme.font(8.5, weight: .semibold)).foregroundStyle(p.registerSecondaryText.color)
                .padding(.bottom, 3)
                .overlay(alignment: .bottom) { Rectangle().fill(p.fieldBorder.color).frame(height: 1) }
            ForEach(Array(rows.enumerated()), id: \.offset) { i, e in
                line(date: Day.format(e.date), account: Self.shortAccount(e.account), payee: e.payee.isEmpty ? "—" : e.payee,
                     category: Self.shortCategory(e.fullPath),
                     expense: e.expenseCents > 0 ? Money.format(e.expenseCents, currency: false) : "",
                     income: e.incomeCents > 0 ? Money.format(e.incomeCents, currency: false) : "",
                     symbol: data.treeSymbols[e.fullPath.joined(separator: " › ")] ?? data.symbols[e.root],
                     colorHex: data.treeColors[e.fullPath.joined(separator: " › ")] ?? data.colors.byName[e.root])
                    .frame(height: Self.rowHeight(e, theme: theme), alignment: .center)
                    .background(i % 2 == 1 ? p.fieldBorder.color.opacity(0.12) : Color.clear)
            }
            if showTotal {
                let expense = data.operations.reduce(0) { $0 + $1.expenseCents }
                let income = data.operations.reduce(0) { $0 + $1.incomeCents }
                HStack(spacing: 4) {
                    Text("Total (\(data.operations.count) opérations)").frame(maxWidth: .infinity, alignment: .leading)
                    Text(Money.format(expense, currency: false)).monospacedDigit().foregroundStyle(p.debit.color)
                        .frame(width: 58, alignment: .trailing)
                    Text(Money.format(income, currency: false)).monospacedDigit().foregroundStyle(p.credit.color)
                        .frame(width: 58, alignment: .trailing)
                }
                .font(theme.font(8.5, weight: .semibold))
                    .padding(.top, 3)
                    .overlay(alignment: .top) { Rectangle().fill(p.fieldBorder.color).frame(height: 1) }
            }
        }
        .font(theme.font(8.5)).foregroundStyle(p.registerText.color)
    }

    /// Largeurs des colonnes (page A4 : 595 − marges 72 − encadré 24 = 499 pt).
    static let dateWidth: CGFloat = 40, accountWidth: CGFloat = 74, payeeWidth: CGFloat = 113
    static let categoryWidth: CGFloat = 136, amountWidth: CGFloat = 58, spacing: CGFloat = 4
    /// Texte de la catégorie : colonne moins l'icône (11) et son espace (3).
    static var categoryTextWidth: CGFloat { categoryWidth - 14 }
    /// Hauteur d'une ligne d'une ligne de texte (comme avant le retour à la ligne).
    static let singleRowHeight: CGFloat = 14
    /// Hauteur des lignes du tableau par page A4 (avant : 42 lignes × 14 pt).
    static let pageBudget: CGFloat = 588

    /// Bénéficiaire et catégorie entiers, sur plusieurs lignes si besoin : la hauteur est mesurée pour la pagination.
    static func rowHeight(_ e: ReportEntry, theme: ResolvedTheme) -> CGFloat {
        let font = NSFont.systemFont(ofSize: 8.5 * theme.textScale)
        let lineHeight = NSLayoutManager().defaultLineHeight(for: font)
        func lines(_ text: String, _ width: CGFloat) -> Int {
            let r = (text as NSString).boundingRect(with: CGSize(width: width, height: .greatestFiniteMagnitude),
                                                    options: [.usesLineFragmentOrigin], attributes: [.font: font])
            return max(1, Int((r.height / lineHeight).rounded(.up)))
        }
        let payee = e.payee.isEmpty ? "—" : e.payee
        let n = max(lines(payee, payeeWidth - 2), lines(shortCategory(e.fullPath), categoryTextWidth - 2))
        return n == 1 ? singleRowHeight : singleRowHeight + CGFloat(n - 1) * lineHeight.rounded(.up)
    }

    /// Découpe des opérations en pages selon la hauteur réelle des lignes.
    static func pageRanges(_ data: ReportData, theme: ResolvedTheme, budget: CGFloat = pageBudget) -> [Range<Int>] {
        pageRanges(heights: data.operations.map { rowHeight($0, theme: theme) }, budget: budget)
    }

    static func pageRanges(heights: [CGFloat], budget: CGFloat = pageBudget) -> [Range<Int>] {
        var ranges: [Range<Int>] = []
        var start = 0, used: CGFloat = 0
        for (i, h) in heights.enumerated() {
            if used + h > budget, i > start { ranges.append(start..<i); start = i; used = 0 }
            used += h
        }
        ranges.append(start..<heights.count)
        return ranges
    }

    /// « CRELAN - FACTURES » → « FACTURES » : la banque se répète sur toutes les lignes.
    static func shortAccount(_ name: String) -> String {
        guard let r = name.range(of: " - "), !name[r.upperBound...].trimmingCharacters(in: .whitespaces).isEmpty else { return name }
        return String(name[r.upperBound...]).trimmingCharacters(in: .whitespaces)
    }

    /// Catégorie sans son enveloppe principale quand elle a une sous-catégorie (« RESTE A VIVRE › COURSES » → « COURSES »).
    static func shortCategory(_ path: [String]) -> String {
        (path.count > 1 ? Array(path.dropFirst()) : path).joined(separator: " › ")
    }

    private func line(date: String, account: String, payee: String, category: String, expense: String, income: String,
                      symbol: String? = nil, colorHex: UInt32? = nil) -> some View {
        let p = theme.palette
        return HStack(alignment: .center, spacing: Self.spacing) {
            Text(date).monospacedDigit().frame(width: Self.dateWidth, alignment: .leading)
            Text(account).lineLimit(1).truncationMode(.middle).frame(width: Self.accountWidth, alignment: .leading)
            Text(payee).fixedSize(horizontal: false, vertical: true).frame(width: Self.payeeWidth, alignment: .leading)
            HStack(alignment: .center, spacing: 3) {
                if let symbol { CategoryIconView(symbol: symbol, colorHex: colorHex).scaleEffect(0.7).frame(width: 11, height: 11) }
                Text(category).fixedSize(horizontal: false, vertical: true)
            }
            .frame(width: Self.categoryWidth, alignment: .leading)
            Text(expense).monospacedDigit().foregroundStyle(p.debit.color).frame(width: Self.amountWidth, alignment: .trailing)
            Text(income).monospacedDigit().foregroundStyle(p.credit.color).frame(width: Self.amountWidth, alignment: .trailing)
        }
    }
}

struct LargestExpensesList: View {
    var data: ReportData
    @Environment(\.theme) private var theme

    var body: some View {
        let p = theme.palette
        VStack(spacing: 3) {
            ForEach(Array(data.largest.enumerated()), id: \.offset) { _, e in
                HStack(spacing: 6) {
                    Text(Day.format(e.date)).monospacedDigit().foregroundStyle(p.registerSecondaryText.color)
                    CategoryIconView(symbol: data.symbols[e.root] ?? CategoryIcons.neutral, colorHex: data.colors.byName[e.root])
                    Text(e.payee.isEmpty ? "—" : e.payee).lineLimit(1)
                    Text(e.sub.map { "\(e.root) › \($0)" } ?? e.root).foregroundStyle(p.registerSecondaryText.color).lineLimit(1)
                    Spacer(minLength: 6)
                    Text(Money.format(e.expenseCents, currency: true)).monospacedDigit()
                }
            }
            if data.largest.isEmpty { Text("Aucune dépense.").foregroundStyle(p.registerSecondaryText.color) }
        }
        .font(theme.font(11)).foregroundStyle(p.registerText.color)
    }
}

struct TopPayeesList: View {
    var data: ReportData
    @Environment(\.theme) private var theme

    var body: some View {
        let p = theme.palette
        let top = max(data.payees.first?.amountCents ?? 1, 1)
        VStack(spacing: 4) {
            ForEach(data.payees) { x in
                HStack(spacing: 6) {
                    Text(x.payee).lineLimit(1).frame(width: 170, alignment: .leading)
                    GeometryReader { g in
                        RoundedRectangle(cornerRadius: 2).fill(theme.accent.color.opacity(0.75))
                            .frame(width: max(2, g.size.width * CGFloat(x.amountCents) / CGFloat(top)))
                    }
                    .frame(height: 8)
                    Text(Money.format(x.amountCents, currency: true)).monospacedDigit().frame(width: 90, alignment: .trailing)
                    Text("\(x.count) op.").foregroundStyle(p.registerSecondaryText.color).frame(width: 44, alignment: .trailing)
                }
            }
            if data.payees.isEmpty { Text("Aucun bénéficiaire.").foregroundStyle(p.registerSecondaryText.color) }
        }
        .font(theme.font(11)).foregroundStyle(p.registerText.color)
    }
}

/// Tableau arborescent des catégories, façon iCompta : Dépenses, %, Revenus, %, Solde ; les parts sont prises
/// sur la ligne parente (sur le total de la période pour les catégories principales).
struct CategoryTreeTable: View {
    var data: ReportData
    /// PDF : tout déplié et nombre de lignes limité.
    var expandAll = false
    var maxRows: Int?
    /// PDF : lignes de cette page (le tableau est réparti sur plusieurs pages) ; ligne du total sur la première.
    var rowRange: Range<Int>?
    /// Double-clic sur une ligne (clé « A › B ») : afficher ses opérations ; nil = pas de double-clic (PDF).
    var onOpen: ((String) -> Void)?
    @State private var collapsed: Set<String> = []
    @Environment(\.theme) private var theme

    private struct Row: Identifiable {
        var node: Reports.TreeNode
        var parentExpense: Int
        var parentIncome: Int
        var id: String { node.key }
    }

    /// Nombre de lignes tout déplié (pour répartir le tableau sur les pages du PDF).
    static func fullRowCount(_ data: ReportData) -> Int {
        func count(_ nodes: [Reports.TreeNode]) -> Int { nodes.reduce(0) { $0 + 1 + count($1.children) } }
        return count(data.tree)
    }

    private var rows: [Row] {
        var result: [Row] = []
        func add(_ nodes: [Reports.TreeNode], _ pe: Int, _ pi: Int) {
            for n in nodes {
                result.append(Row(node: n, parentExpense: pe, parentIncome: pi))
                if expandAll || !collapsed.contains(n.key) { add(n.children, n.expense, n.income) }
            }
        }
        add(data.tree, data.totals.expense, data.totals.income)
        return result
    }

    private var parentKeys: [String] {
        var keys: [String] = []
        func walk(_ nodes: [Reports.TreeNode]) { for n in nodes where !n.children.isEmpty { keys.append(n.key); walk(n.children) } }
        walk(data.tree)
        return keys
    }

    var body: some View {
        let p = theme.palette
        let all = rows
        let window = rowRange.map { Array(all[min($0.lowerBound, all.count)..<min($0.upperBound, all.count)]) } ?? all
        let shown = maxRows.map { Array(window.prefix($0)) } ?? window
        let hidden = window.count - shown.count
        let first = (rowRange?.lowerBound ?? 0) == 0
        VStack(spacing: 0) {
            if !expandAll {
                HStack {
                    Spacer()
                    Button("Tout déplier") { collapsed = [] }
                    Button("Tout replier") { collapsed = Set(data.tree.map(\.key)) }
                    Button("Principales et sous-catégories") { collapsed = Set(parentKeys.filter { $0.components(separatedBy: " › ").count == 2 }) }
                }
                .buttonStyle(.link).font(theme.font(10)).padding(.bottom, 4)
            }
            header
            if first {
            line(name: periodTitle, level: 0, expense: data.totals.expense, expenseShare: data.totals.expense == 0 ? 0 : 100,
                 income: data.totals.income, incomeShare: data.totals.income == 0 ? 0 : 100, net: data.totals.net,
                 bold: true, odd: false, key: nil, hasChildren: false)
            }
            ForEach(Array(shown.enumerated()), id: \.element.id) { i, r in
                line(name: r.node.name, level: r.node.level + 1, expense: r.node.expense,
                     expenseShare: Reports.share(r.node.expense, of: r.parentExpense), income: r.node.income,
                     incomeShare: Reports.share(r.node.income, of: r.parentIncome), net: r.node.net,
                     bold: r.node.level == 0, odd: i % 2 == 0, key: r.node.key, hasChildren: !r.node.children.isEmpty)
            }
            if hidden > 0 {
                Text("… et \(hidden) ligne\(hidden > 1 ? "s" : "") de plus (détail complet à l'écran Rapports)")
                    .foregroundStyle(p.registerSecondaryText.color).padding(.top, 4)
            }
        }
        .font(theme.font(expandAll ? 9 : 11)).foregroundStyle(p.registerText.color)
    }

    private var periodTitle: String {
        guard let first = data.months.first, let last = data.months.last else { return "Total" }
        return "\(Day.format(first.start)) – \(Day.format(Day.calendar.date(byAdding: .day, value: -1, to: last.end) ?? last.end))"
    }

    private var amountWidth: CGFloat { expandAll ? 64 : 100 }
    private var shareWidth: CGFloat { expandAll ? 40 : 60 }

    private var header: some View {
        HStack(spacing: 6) {
            Text("Catégorie").frame(maxWidth: .infinity, alignment: .leading)
            Text("Dépenses").frame(width: amountWidth, alignment: .trailing)
            Text("%").frame(width: shareWidth, alignment: .trailing)
            Text("Revenus").frame(width: amountWidth, alignment: .trailing)
            Text("%").frame(width: shareWidth, alignment: .trailing)
            Text("Solde").frame(width: amountWidth, alignment: .trailing)
        }
        .fontWeight(.semibold).foregroundStyle(theme.palette.registerSecondaryText.color)
        .padding(.horizontal, 6).padding(.vertical, 3)
        .overlay(alignment: .bottom) { Rectangle().fill(theme.palette.fieldBorder.color).frame(height: 1) }
    }

    private func line(name: String, level: Int, expense: Int, expenseShare: Double, income: Int, incomeShare: Double, net: Int,
                      bold: Bool, odd: Bool, key: String?, hasChildren: Bool) -> some View {
        let p = theme.palette
        let open = key.map { expandAll || !collapsed.contains($0) } ?? true
        return HStack(spacing: 6) {
            HStack(spacing: 5) {
                Spacer().frame(width: CGFloat(max(level - 1, 0)) * (expandAll ? 12 : 18))
                if key != nil {
                    Image(systemName: open ? "chevron.down" : "chevron.right")
                        .font(.system(size: 8, weight: .semibold)).foregroundStyle(p.registerSecondaryText.color)
                        .frame(width: 10).opacity(hasChildren && !expandAll ? 1 : 0)
                    CategoryIconView(symbol: data.treeSymbols[key!] ?? CategoryIcons.neutral,
                                     colorHex: data.treeColors[key!] ?? data.colors.gray)
                }
                Text(name).fontWeight(bold ? .semibold : .regular).lineLimit(1).minimumScaleFactor(0.75)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .layoutPriority(1)
            Text(Money.format(expense, currency: true)).frame(width: amountWidth, alignment: .trailing)
            Text(Self.percent(expenseShare)).italic().foregroundStyle(p.registerSecondaryText.color).frame(width: shareWidth, alignment: .trailing)
            Text(Money.format(income, currency: true)).frame(width: amountWidth, alignment: .trailing)
            Text(Self.percent(incomeShare)).italic().foregroundStyle(p.registerSecondaryText.color).frame(width: shareWidth, alignment: .trailing)
            Text(Money.format(net, currency: true)).foregroundStyle((net < 0 ? p.debit : p.registerText).color)
                .frame(width: amountWidth, alignment: .trailing)
        }
        .monospacedDigit()
        .fontWeight(bold ? .semibold : .regular)
        .padding(.horizontal, 6).padding(.vertical, expandAll ? 1.5 : 3)
        .background((theme.alternatingRows && odd ? p.paperAlt : p.paper).color)
        .contentShape(Rectangle())
        .gesture(
            TapGesture(count: 2).onEnded { if let key, let onOpen { onOpen(key) } }
                .exclusively(before: TapGesture().onEnded {
                    guard let key, hasChildren, !expandAll else { return }
                    if collapsed.contains(key) { collapsed.remove(key) } else { collapsed.insert(key) }
                }))
        .help(key != nil && onOpen != nil ? "Double-cliquer pour voir les opérations" : "")
    }

    /// « 3,91 % », « 100 % », « 0 % ».
    static func percent(_ v: Double) -> String {
        let f = NumberFormatter()
        f.locale = Locale(identifier: "fr_FR")
        f.minimumFractionDigits = 0
        f.maximumFractionDigits = 2
        return (f.string(from: NSNumber(value: v)) ?? "0") + " %"
    }
}
