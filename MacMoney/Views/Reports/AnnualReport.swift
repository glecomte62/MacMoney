import AppKit
import Charts
import SwiftData
import SwiftUI

/// Rapport annuel PDF : page de garde, sommaire, synthèse, évolution, catégories, revenus, soldes, crédits et
/// amortissement, plus grosses dépenses, détail mois par mois, détail par catégorie (et, au choix, toutes les opérations).
@MainActor
enum AnnualReport {
    static func fileName(_ year: Int) -> String { "Rapport annuel \(year).pdf" }

    struct Section {
        var title: String
        var summary: String
        var pages: [AnyView]
    }

    /// Lignes de catégorie affichées dans les tableaux avant de regrouper le reste.
    static let compareRows = 22
    static let matrixRows = 18

    static func sections(_ d: AnnualReportData, theme: ResolvedTheme, includeOperations: Bool) -> [Section] {
        var result: [Section] = [
            Section(title: "Synthèse de l'année", summary: "Revenus, dépenses, épargne et chiffres clés",
                    pages: [AnyView(AnnualSummaryPage(d: d))]),
            Section(title: "Évolution mois par mois", summary: "Tableau des mois, épargne cumulée, comparaison avec \(d.year - 1)",
                    pages: [AnyView(AnnualEvolutionPage(d: d))]),
            Section(title: "Dépenses par catégorie", summary: "Répartition de l'année et variation par rapport à \(d.year - 1)",
                    pages: [AnyView(AnnualExpensesPage(d: d))]),
            Section(title: "Catégories mois par mois", summary: "Montant de chaque catégorie, mois après mois",
                    pages: [AnyView(AnnualMatrixPage(d: d))]),
            Section(title: "Revenus", summary: "Revenus par catégorie et par mois",
                    pages: [AnyView(AnnualIncomePage(d: d))]),
            Section(title: "Soldes des comptes", summary: "Solde de chaque compte au début et à la fin de l'année",
                    pages: [AnyView(ReportCard(title: "Soldes au 1er janvier et \(AnnualText.endLabel(d))") { AccountBalancesTable(data: d.report) })]),
            Section(title: "Crédits", summary: d.loans.isEmpty ? "Aucun prêt en cours sur l'année" : "Capital remboursé, intérêts, dette restante et amortissement",
                    pages: [AnyView(AnnualLoansPage(d: d))] + d.loans.map { AnyView(AnnualLoanPage(d: d, loan: $0)) }),
            Section(title: "Plus grosses dépenses", summary: "Les 20 plus grosses dépenses et les 10 bénéficiaires principaux",
                    pages: [AnyView(VStack(alignment: .leading, spacing: 12) {
                        ReportCard(title: "Les 20 plus grosses dépenses de l'année") { LargestExpensesList(data: d.report) }
                        ReportCard(title: "Bénéficiaires principaux") { TopPayeesList(data: d.report) }
                    })]),
            Section(title: "Détail mois par mois", summary: "Une page par mois : chiffres, catégories, plus grosses dépenses",
                    pages: d.details.map { AnyView(AnnualMonthPage(d: d, detail: $0)) }),
        ]
        let treeRows = CategoryTreeTable.fullRowCount(d.report)
        result.append(Section(title: "Détail par catégorie", summary: "Toutes les catégories et sous-catégories de l'année",
                              pages: stride(from: 0, to: max(treeRows, 1), by: MonthlyReport.treeRowsPerPage).map { start in
            AnyView(ReportCard(title: start == 0 ? "Détail par catégorie" : "Détail par catégorie (suite)") {
                if d.report.tree.isEmpty { Text("Aucune opération cette année.") } else {
                    CategoryTreeTable(data: d.report, expandAll: true, rowRange: start..<(start + MonthlyReport.treeRowsPerPage))
                }
            })
        }))
        if includeOperations {
            let count = d.report.operations.count
            result.append(Section(title: "Détail des opérations", summary: "Toutes les opérations comptées dans le rapport",
                                  pages: OperationsTable.pageRanges(d.report, theme: theme).map { range in
                AnyView(ReportCard(title: range.lowerBound == 0 ? "Détail des opérations" : "Détail des opérations (suite)") {
                    if count == 0 { Text("Aucune opération cette année.") } else {
                        OperationsTable(data: d.report, rowRange: range, showTotal: range.upperBound >= count)
                    }
                })
            }))
        }
        return result
    }

    /// Pages complètes : garde (1), sommaire (2), puis les sections numérotées.
    static func pages(_ d: AnnualReportData, theme: ResolvedTheme, generated: Date = Date(), includeOperations: Bool = false) -> [AnyView] {
        let sections = sections(d, theme: theme, includeOperations: includeOperations)
        var entries: [AnnualTOC.Entry] = []
        var next = 3
        for s in sections {
            entries.append(AnnualTOC.Entry(title: s.title, summary: s.summary, page: next, count: s.pages.count))
            next += s.pages.count
        }
        let total = next - 1
        var views: [AnyView] = [
            AnyView(AnnualCover(d: d, generated: generated).environment(\.theme, theme)),
            AnyView(AnnualPage(year: d.year, section: "Sommaire", number: 2, count: total, generated: generated) {
                AnnualTOC(entries: entries)
            }.environment(\.theme, theme)),
        ]
        var number = 3
        for s in sections {
            for page in s.pages {
                views.append(AnyView(AnnualPage(year: d.year, section: s.title, number: number, count: total, generated: generated) { page }
                    .environment(\.theme, theme)))
                number += 1
            }
        }
        return views
    }

    static func make(year: Int, accounts: [Account], categories: [Category], grouping: ReportGrouping = .sub,
                     theme: ResolvedTheme, storeURL: URL?, today: Date = Date(), includeOperations: Bool = false,
                     archived: (String) -> Bool = { _ in false }) throws -> URL {
        let data = AnnualReportData.make(year: year, accounts: accounts, categories: categories, grouping: grouping,
                                         today: today, archived: archived)
        let url = MonthlyReport.folder(storeURL: storeURL).appendingPathComponent(fileName(year))
        try MonthlyReport.write(pages(data, theme: MonthlyReport.printTheme(theme), generated: today, includeOperations: includeOperations),
                                title: "Rapport annuel \(year)", to: url)
        return url
    }
}

// MARK: - Textes

enum AnnualText {
    static let shortMonths = ["janv.", "févr.", "mars", "avr.", "mai", "juin", "juil.", "août", "sept.", "oct.", "nov.", "déc."]

    /// Euros arrondis, sans centimes : « 1 234 ».
    static func euros(_ cents: Int) -> String {
        let rounded = Int((Double(cents) / 100).rounded())
        let text = Money.format(rounded * 100)
        return String(text.dropLast(3))
    }

    static func money(_ cents: Int) -> String { Money.format(cents, currency: true) }

    static func signed(_ cents: Int) -> String { (cents > 0 ? "+" : "") + money(cents) }

    /// « au 31 décembre 2026 » ou, pour l'année en cours, « au 18 décembre 2026 ».
    static func endLabel(_ d: AnnualReportData) -> String {
        let last = Day.calendar.date(byAdding: .day, value: -1, to: d.periodEnd) ?? d.periodEnd
        return "au " + dayLabel(last)
    }

    /// « au 31/12 » ou « au 18/12 ».
    static func endShort(_ d: AnnualReportData) -> String {
        let last = Day.calendar.date(byAdding: .day, value: -1, to: d.periodEnd) ?? d.periodEnd
        let c = Day.calendar.dateComponents([.month, .day], from: last)
        return String(format: "au %02d/%02d", c.day ?? 31, c.month ?? 12)
    }

    static func dayLabel(_ date: Date) -> String {
        let c = Day.calendar.dateComponents([.year, .month, .day], from: date)
        let day = c.day == 1 ? "1er" : "\(c.day ?? 1)"
        return "\(day) \(ReportMonth.names[(c.month ?? 1) - 1]) \(c.year ?? 2000)"
    }

    /// « nov. 2034 ».
    static func shortMonthYear(_ date: Date?) -> String {
        guard let date else { return "—" }
        let m = ReportMonth(containing: date)
        return "\(shortMonths[m.month - 1]) \(String(m.year))"
    }

    static func monthYear(_ date: Date?) -> String {
        guard let date else { return "—" }
        return ReportMonth(containing: date).label
    }
}

// MARK: - Mise en page

/// Page A4 du rapport annuel : en-tête (section, année), contenu, pied de page numéroté.
struct AnnualPage<Content: View>: View {
    var year: Int
    var section: String
    var number: Int
    var count: Int
    var generated: Date
    @ViewBuilder var content: Content
    @Environment(\.theme) private var theme

    var body: some View {
        let p = theme.palette
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(section).font(theme.font(19, weight: .semibold, title: true))
                    Text("Rapport annuel \(String(year)) · Mac Money").font(theme.font(10)).foregroundStyle(p.registerSecondaryText.color)
                }
                Spacer()
            }
            .foregroundStyle(p.registerText.color)
            .padding(.bottom, 6)
            .overlay(alignment: .bottom) { Rectangle().fill(theme.accent.color).frame(height: 2) }
            content
            Spacer(minLength: 0)
            HStack(alignment: .firstTextBaseline) {
                Text("Créé le \(Day.format(generated)) · virements entre vos comptes (sauf prêts) et opérations prévues exclus")
                Spacer()
                Text("Page \(number) / \(count)").font(theme.font(9, weight: .semibold))
            }
            .font(theme.font(8)).foregroundStyle(p.registerSecondaryText.color)
        }
        .padding(.horizontal, 36).padding(.vertical, 32)
        .frame(width: MonthlyReport.pageSize.width, height: MonthlyReport.pageSize.height, alignment: .topLeading)
        .background(p.windowBackground.color)
    }
}

/// Page de garde : année, période, chiffres clés et liste des comptes.
struct AnnualCover: View {
    var d: AnnualReportData
    var generated: Date
    @Environment(\.theme) private var theme

    var body: some View {
        let p = theme.palette
        let accounts = d.report.accounts
        let twoColumns = accounts.count > 14
        let shown = Array(accounts.prefix(twoColumns ? 36 : 14))
        let debt = d.loans.reduce(0) { $0 + $1.endRemainingCents }
        VStack(alignment: .leading, spacing: 0) {
            Rectangle().fill(theme.accent.color).frame(height: 10)
            VStack(alignment: .leading, spacing: 18) {
                Text("MAC MONEY").font(theme.font(11, weight: .semibold)).tracking(3).foregroundStyle(p.registerSecondaryText.color)
                VStack(alignment: .leading, spacing: 0) {
                    Text("Rapport annuel").font(theme.font(32, weight: .semibold, title: true)).foregroundStyle(p.registerText.color)
                    Text(String(d.year)).font(.system(size: 104, weight: .bold, design: .rounded)).monospacedDigit()
                        .foregroundStyle(theme.accent.color)
                    Text(d.isPartial ? "Du 1er janvier \(AnnualText.endLabel(d)) — année en cours" : "Du 1er janvier au 31 décembre \(String(d.year))")
                        .font(theme.font(13)).foregroundStyle(p.registerSecondaryText.color)
                }
                HStack(spacing: 10) {
                    figure("Revenus", d.report.totals.income, p.credit)
                    figure("Dépenses", d.report.totals.expense, p.debit)
                    figure("Solde de l'année", d.report.totals.net, d.report.totals.net < 0 ? p.debit : p.registerText)
                    if !d.loans.isEmpty { figure("Reste dû sur les prêts", debt, p.registerText) }
                }
                VStack(alignment: .leading, spacing: 6) {
                    Text("Comptes (soldes \(AnnualText.endLabel(d)))").font(theme.font(12, weight: .semibold, title: true))
                    Rectangle().fill(p.fieldBorder.color).frame(height: 1)
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 18, alignment: .leading), count: twoColumns ? 2 : 1),
                              alignment: .leading, spacing: 4) {
                        ForEach(shown) { a in
                            HStack {
                                Text(a.name).lineLimit(1)
                                Spacer(minLength: 6)
                                Text(AnnualText.money(a.end)).monospacedDigit().foregroundStyle((a.end < 0 ? p.debit : p.registerText).color)
                            }
                        }
                    }
                    .font(theme.font(twoColumns ? 9 : 11))
                    if accounts.count > shown.count {
                        Text("… et \(accounts.count - shown.count) autres comptes (voir « Soldes des comptes »)")
                            .font(theme.font(9)).foregroundStyle(p.registerSecondaryText.color)
                    }
                    Rectangle().fill(p.fieldBorder.color).frame(height: 1)
                    HStack {
                        Text(d.loans.isEmpty ? "Total" : "Total net (prêts déduits)").fontWeight(.semibold)
                        Spacer()
                        let total = accounts.reduce(0) { $0 + $1.end }
                        Text(AnnualText.money(total)).monospacedDigit().fontWeight(.semibold)
                            .foregroundStyle((total < 0 ? p.debit : p.registerText).color)
                    }
                    .font(theme.font(11))
                }
                .foregroundStyle(p.registerText.color)
                let rows = twoColumns ? (shown.count + 1) / 2 : shown.count
                if rows <= 13 {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("L'année en un coup d'œil").font(theme.font(12, weight: .semibold, title: true)).foregroundStyle(p.registerText.color)
                        MonthlyBars(data: d.report, interactive: false).frame(height: rows <= 10 ? 170 : 95)
                    }
                }
                Spacer(minLength: 0)
                VStack(alignment: .leading, spacing: 3) {
                    Text("\(d.operationCount) opérations · \(d.report.accounts.count) comptes · \(d.loans.count) prêt\(d.loans.count > 1 ? "s" : "")")
                    Text("Créé le \(AnnualText.dayLabel(generated)) avec Mac Money")
                }
                .font(theme.font(10)).foregroundStyle(p.registerSecondaryText.color)
            }
            .padding(.horizontal, 48).padding(.top, 44).padding(.bottom, 40)
        }
        .frame(width: MonthlyReport.pageSize.width, height: MonthlyReport.pageSize.height, alignment: .topLeading)
        .background(p.windowBackground.color)
    }

    private func figure(_ title: String, _ cents: Int, _ color: UInt32) -> some View {
        let p = theme.palette
        return VStack(alignment: .leading, spacing: 4) {
            Text(title).font(theme.font(9)).foregroundStyle(p.registerSecondaryText.color).lineLimit(1)
            Text(AnnualText.money(cents)).font(theme.font(14, weight: .semibold)).monospacedDigit()
                .foregroundStyle(color.color).lineLimit(1).minimumScaleFactor(0.6)
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .overlay(alignment: .leading) { Rectangle().fill(color.color).frame(width: 3) }
        .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(p.fieldBorder.color))
    }
}

/// Sommaire : titre, résumé et page de début de chaque section.
struct AnnualTOC: View {
    struct Entry: Identifiable {
        var title: String
        var summary: String
        var page: Int
        var count: Int
        var id: String { title }
    }

    var entries: [Entry]
    @Environment(\.theme) private var theme

    var body: some View {
        let p = theme.palette
        VStack(alignment: .leading, spacing: 14) {
            ForEach(Array(entries.enumerated()), id: \.offset) { i, e in
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text("\(i + 1)").font(theme.font(14, weight: .semibold)).monospacedDigit()
                        .foregroundStyle(theme.accent.color).frame(width: 22, alignment: .leading)
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(alignment: .lastTextBaseline, spacing: 6) {
                            Text(e.title).font(theme.font(13, weight: .semibold, title: true)).foregroundStyle(p.registerText.color)
                            Rectangle().fill(p.paperLine.color).frame(height: 1).offset(y: -3)
                            Text(e.count > 1 ? "p. \(e.page)–\(e.page + e.count - 1)" : "p. \(e.page)")
                                .font(theme.font(12, weight: .semibold)).monospacedDigit().foregroundStyle(p.registerText.color)
                        }
                        Text(e.summary).font(theme.font(10)).foregroundStyle(p.registerSecondaryText.color)
                    }
                }
            }
        }
        .padding(.top, 8)
    }
}

// MARK: - Synthèse

private struct AnnualSummaryPage: View {
    var d: AnnualReportData
    @Environment(\.theme) private var theme

    var body: some View {
        let p = theme.palette
        let avg = d.monthlyAverage
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                tile("Revenus", d.report.totals.income, d.previousTotals.income, avg.income, p.credit)
                tile("Dépenses", d.report.totals.expense, d.previousTotals.expense, avg.expense, p.debit)
                tile("Solde", d.report.totals.net, d.previousTotals.net, d.report.totals.net / max(d.months.count, 1),
                     d.report.totals.net < 0 ? p.debit : p.registerText)
            }
            ReportCard(title: "Chiffres clés") {
                Grid(alignment: .leading, horizontalSpacing: 16, verticalSpacing: 6) {
                    row("Part des revenus épargnée", d.savingsRate.map { "\($0) %" } ?? "—",
                        "Solde de l'année ÷ revenus")
                    row("Mensualités de crédits payées", AnnualText.money(d.loanPaymentsCents),
                        "Catégories crédits, prêts et intérêts")
                    row("Taux d'endettement", d.debtRatio.map { "\($0) %" } ?? "—", "Mensualités ÷ salaires et pensions")
                    if let m = d.costliestMonth {
                        row("Mois le plus dépensier", m.month.title, AnnualText.money(m.totals.expense))
                    }
                    if let m = d.cheapestMonth {
                        row("Mois le plus économe", m.month.title, AnnualText.money(m.totals.expense))
                    }
                    row("Opérations comptées", "\(d.operationCount)", "Une ligne par ventilation")
                    let start = d.report.accounts.reduce(0) { $0 + $1.start }, end = d.report.accounts.reduce(0) { $0 + $1.end }
                    row("Variation des soldes des comptes", AnnualText.signed(end - start),
                        "\(AnnualText.money(start)) → \(AnnualText.money(end))")
                    if !d.loans.isEmpty {
                        row("Capital des prêts remboursé", AnnualText.money(d.loans.reduce(0) { $0 + $1.repaidCents }),
                            "Reste dû : \(AnnualText.money(d.loans.reduce(0) { $0 + $1.endRemainingCents }))")
                    }
                }
                .font(theme.font(11)).foregroundStyle(p.registerText.color)
            }
            ReportCard(title: "Revenus et dépenses par mois") { MonthlyBars(data: d.report, interactive: false).frame(height: 210) }
        }
    }

    private func row(_ label: String, _ value: String, _ note: String) -> some View {
        GridRow {
            Text(label)
            Text(value).fontWeight(.semibold).monospacedDigit().gridColumnAlignment(.trailing)
            Text(note).foregroundStyle(theme.palette.registerSecondaryText.color).lineLimit(1)
        }
    }

    private func tile(_ title: String, _ value: Int, _ previous: Int, _ average: Int, _ color: UInt32) -> some View {
        let p = theme.palette
        return ReportCard(title: title) {
            Text(AnnualText.money(value)).font(theme.font(20, weight: .semibold)).monospacedDigit()
                .foregroundStyle(color.color).lineLimit(1).minimumScaleFactor(0.6)
            if d.hasPrevious {
                Text("\(String(d.year - 1))\(d.isPartial ? " (mêmes mois)" : "") : \(AnnualText.money(previous)) (\(Reports.changeLabel(value, from: previous)))")
                    .font(theme.font(9.5)).foregroundStyle(p.registerSecondaryText.color)
            }
            Text("Par mois : \(AnnualText.money(average))").font(theme.font(9.5)).foregroundStyle(p.registerSecondaryText.color)
        }
    }
}

// MARK: - Évolution

private struct AnnualEvolutionPage: View {
    var d: AnnualReportData
    @Environment(\.theme) private var theme

    var body: some View {
        let p = theme.palette
        let cumulative = d.cumulative
        VStack(alignment: .leading, spacing: 12) {
            ReportCard(title: "Mois après mois") {
                Grid(alignment: .trailing, horizontalSpacing: 8, verticalSpacing: 3) {
                    GridRow {
                        Text("Mois").gridColumnAlignment(.leading)
                        Text("Revenus"); Text("Dépenses"); Text("Solde"); Text("Épargne cumulée")
                        Text("Dépenses \(String(d.year - 1))"); Text("Écart")
                    }
                    .foregroundStyle(p.registerSecondaryText.color)
                    Divider()
                    ForEach(Array(d.monthly.enumerated()), id: \.offset) { i, m in
                        let prev = d.previousMonthly[m.month.month - 1].totals.expense
                        GridRow {
                            Text(m.month.title)
                            Text(AnnualText.money(m.totals.income)).foregroundStyle(p.credit.color)
                            Text(AnnualText.money(m.totals.expense))
                            amount(m.totals.net)
                            amount(cumulative[i].cents)
                            Text(prev != 0 ? AnnualText.money(prev) : "—").foregroundStyle(p.registerSecondaryText.color)
                            Text(prev != 0 ? Reports.changeLabel(m.totals.expense, from: prev) : "—")
                                .foregroundStyle(p.registerSecondaryText.color)
                        }
                    }
                    Divider()
                    GridRow {
                        Text("Total").fontWeight(.semibold)
                        Text(AnnualText.money(d.report.totals.income)).fontWeight(.semibold).foregroundStyle(p.credit.color)
                        Text(AnnualText.money(d.report.totals.expense)).fontWeight(.semibold)
                        amount(d.report.totals.net).fontWeight(.semibold)
                        Text("")
                        let prevTotal = d.previousMonthly.prefix(d.months.count).reduce(0) { $0 + $1.totals.expense }
                        Text(d.hasPrevious ? AnnualText.money(prevTotal) : "—").foregroundStyle(p.registerSecondaryText.color)
                        Text(d.hasPrevious ? Reports.changeLabel(d.report.totals.expense, from: prevTotal) : "—")
                            .foregroundStyle(p.registerSecondaryText.color)
                    }
                    GridRow {
                        Text("Moyenne/mois")
                        Text(AnnualText.money(d.monthlyAverage.income)); Text(AnnualText.money(d.monthlyAverage.expense))
                        amount(d.monthlyAverage.net); Text(""); Text(""); Text("")
                    }
                    .foregroundStyle(p.registerSecondaryText.color)
                }
                .font(theme.font(9.5)).monospacedDigit().foregroundStyle(p.registerText.color)
                if d.isPartial {
                    Text("Année en cours : comparaison avec les mêmes mois de \(String(d.year - 1)).")
                        .font(theme.font(9)).foregroundStyle(p.registerSecondaryText.color)
                }
            }
            HStack(alignment: .top, spacing: 12) {
                ReportCard(title: "Épargne cumulée depuis janvier") {
                    Chart(cumulative, id: \.month) { c in
                        AreaMark(x: .value("Mois", MonthInitialsAxes.key(c.month.month)), y: .value("Montant", Double(c.cents) / 100))
                            .foregroundStyle(theme.accent.color.opacity(0.18))
                        LineMark(x: .value("Mois", MonthInitialsAxes.key(c.month.month)), y: .value("Montant", Double(c.cents) / 100))
                            .foregroundStyle(theme.accent.color).symbol(.circle).symbolSize(16)
                    }
                    .modifier(MonthInitialsAxes(theme: theme))
                    .frame(height: 190)
                }
                ReportCard(title: "Dépenses \(String(d.year)) et \(String(d.year - 1))") {
                    Chart {
                        ForEach(d.previousMonthly.filter { $0.totals.expense != 0 }) { m in
                            LineMark(x: .value("Mois", MonthInitialsAxes.key(m.month.month)), y: .value("Montant", Double(m.totals.expense) / 100),
                                     series: .value("Année", String(d.year - 1)))
                                .foregroundStyle(p.registerSecondaryText.color.opacity(0.6))
                                .lineStyle(StrokeStyle(lineWidth: 1.5, dash: [4, 3]))
                        }
                        ForEach(d.monthly) { m in
                            LineMark(x: .value("Mois", MonthInitialsAxes.key(m.month.month)), y: .value("Montant", Double(m.totals.expense) / 100),
                                     series: .value("Année", String(d.year)))
                                .foregroundStyle(p.debit.color).symbol(.circle).symbolSize(16)
                        }
                    }
                    .modifier(MonthInitialsAxes(theme: theme))
                    .frame(height: 170)
                    HStack(spacing: 12) {
                        legend(String(d.year), p.debit.color, dashed: false)
                        legend(String(d.year - 1), p.registerSecondaryText.color.opacity(0.6), dashed: true)
                    }
                    .font(theme.font(9))
                }
            }
        }
    }

    private func legend(_ name: String, _ color: Color, dashed: Bool) -> some View {
        HStack(spacing: 4) {
            Rectangle().fill(color).frame(width: 14, height: dashed ? 1.5 : 2.5)
            Text(name).foregroundStyle(theme.palette.registerText.color)
        }
    }

    private func amount(_ v: Int) -> Text {
        Text(AnnualText.money(v)).foregroundStyle((v < 0 ? theme.palette.debit : theme.palette.registerText).color)
    }
}

/// Axes en euros compacts, au style du rapport.
private struct EuroAxes: ViewModifier {
    var theme: ResolvedTheme
    func body(content: Content) -> some View {
        let p = theme.palette
        content
            .chartYAxis {
                AxisMarks { v in
                    AxisGridLine().foregroundStyle(p.paperLine.color)
                    AxisValueLabel { if let x = v.as(Double.self) { Text(Money.compact(x)).foregroundStyle(p.registerSecondaryText.color) } }
                }
            }
            .chartXAxis { AxisMarks { v in AxisValueLabel { if let t = v.as(String.self) { Text(t).foregroundStyle(p.registerSecondaryText.color) } } } }
            .font(theme.font(9))
    }
}

/// Petits graphiques : mois en catégories ordonnées, étiquetés par leur initiale. Les initiales se répètent
/// (J, M, A) : chaque clé reçoit des espaces de largeur nulle pour rester unique.
private struct MonthInitialsAxes: ViewModifier {
    var theme: ResolvedTheme
    static let initials = ["J", "F", "M", "A", "M", "J", "J", "A", "S", "O", "N", "D"]
    static let keys: [String] = initials.enumerated().map { i, letter in
        letter + String(repeating: "\u{200B}", count: initials[..<i].filter { $0 == letter }.count)
    }
    static func key(_ month: Int) -> String { keys[month - 1] }

    func body(content: Content) -> some View {
        let p = theme.palette
        content
            .chartXScale(domain: Self.keys)
            .chartYAxis {
                AxisMarks(position: .leading) { v in
                    AxisGridLine().foregroundStyle(p.paperLine.color)
                    AxisValueLabel { if let x = v.as(Double.self) { Text(Money.compact(x)).foregroundStyle(p.registerSecondaryText.color) } }
                }
            }
            .chartXAxis {
                AxisMarks { v in
                    AxisValueLabel { if let t = v.as(String.self) { Text(String(t.prefix(1))).foregroundStyle(p.registerSecondaryText.color) } }
                }
            }
            .font(theme.font(9))
    }
}

// MARK: - Catégories

/// Tableau des catégories de l'année : montant, part, moyenne par mois, année précédente, variation.
private struct CategoryCompareTable: View {
    var lines: [Reports.CategoryLine]
    var previous: [String: Int]
    var colors: ReportColors
    var monthCount: Int
    var hasPrevious: Bool
    var previousYear: Int
    var limit: Int
    @Environment(\.theme) private var theme

    var body: some View {
        let p = theme.palette
        let total = max(lines.reduce(0) { $0 + $1.amountCents }, 1)
        let kept = Array(lines.prefix(limit))
        let rest = lines.dropFirst(limit)
        let restAmount = rest.reduce(0) { $0 + $1.amountCents }
        let restPrevious = rest.reduce(0) { $0 + (previous[$1.name] ?? 0) }
        Grid(alignment: .trailing, horizontalSpacing: 8, verticalSpacing: 3) {
            GridRow {
                Text("Catégorie").gridColumnAlignment(.leading)
                Text("Année"); Text("Part"); Text("Par mois"); Text(String(previousYear)); Text("Variation")
            }
            .foregroundStyle(p.registerSecondaryText.color)
            Divider()
            ForEach(kept) { l in
                line(l.name, l.amountCents, previous[l.name] ?? 0, total: total, color: colors.color(l.name))
            }
            if !rest.isEmpty {
                line("Autres (\(rest.count))", restAmount, restPrevious, total: total, color: colors.gray.color)
            }
            Divider()
            GridRow {
                Text("Total").fontWeight(.semibold).gridColumnAlignment(.leading)
                Text(AnnualText.money(total)).fontWeight(.semibold)
                Text("100 %")
                Text(AnnualText.money(total / max(monthCount, 1)))
                let prevTotal = previous.values.reduce(0, +)
                Text(hasPrevious ? AnnualText.money(prevTotal) : "—")
                Text(hasPrevious ? Reports.changeLabel(total, from: prevTotal) : "—")
            }
        }
        .font(theme.font(9.5)).monospacedDigit().foregroundStyle(p.registerText.color)
    }

    private func line(_ name: String, _ amount: Int, _ prev: Int, total: Int, color: Color) -> some View {
        let p = theme.palette
        return GridRow {
            HStack(spacing: 5) {
                RoundedRectangle(cornerRadius: 2).fill(color).frame(width: 8, height: 8)
                Text(name).lineLimit(1)
            }
            .frame(maxWidth: 190, alignment: .leading)
            Text(AnnualText.money(amount))
            Text("\(Int((Double(amount) / Double(total) * 100).rounded())) %").foregroundStyle(p.registerSecondaryText.color)
            Text(AnnualText.money(amount / max(monthCount, 1))).foregroundStyle(p.registerSecondaryText.color)
            Text(hasPrevious && prev != 0 ? AnnualText.money(prev) : "—").foregroundStyle(p.registerSecondaryText.color)
            Text(hasPrevious ? Reports.changeLabel(amount, from: prev) : "—")
                .foregroundStyle((Reports.change(amount, from: prev).map { $0 > 10 } == true ? p.debit : p.registerSecondaryText).color)
        }
    }
}

private struct AnnualExpensesPage: View {
    var d: AnnualReportData
    @Environment(\.theme) private var theme

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            ReportCard(title: "Répartition des dépenses") {
                if d.report.categories.isEmpty { Text("Aucune dépense cette année.") } else { CategoryDonut(data: d.report, interactive: false) }
            }
            ReportCard(title: "Dépenses par catégorie") {
                CategoryCompareTable(lines: d.report.categories, previous: d.previousExpenses, colors: d.report.colors,
                                     monthCount: d.months.count, hasPrevious: d.hasPrevious, previousYear: d.year - 1,
                                     limit: AnnualReport.compareRows)
                Text("Variation en rouge : hausse de plus de 10 % par rapport à \(String(d.year - 1))\(d.isPartial ? " (mêmes mois)" : "").")
                    .font(theme.font(8.5)).foregroundStyle(theme.palette.registerSecondaryText.color)
            }
        }
    }
}

/// Grille catégories × mois (euros arrondis).
private struct CategoryMatrix: View {
    var lines: [Reports.CategoryLine]
    var byMonth: [String: [Int: Int]]
    var colors: ReportColors
    var limit: Int
    @Environment(\.theme) private var theme

    var body: some View {
        let p = theme.palette
        let kept = Array(lines.prefix(limit))
        let rest = lines.dropFirst(limit)
        Grid(alignment: .trailing, horizontalSpacing: 3, verticalSpacing: 2.5) {
            GridRow {
                Text("Catégorie").gridColumnAlignment(.leading)
                ForEach(0..<12, id: \.self) { Text(AnnualText.shortMonths[$0]) }
                Text("Total")
            }
            .foregroundStyle(p.registerSecondaryText.color)
            Divider()
            ForEach(kept) { l in
                row(l.name, color: colors.color(l.name)) { byMonth[l.name]?[$0] ?? 0 }
            }
            if !rest.isEmpty {
                row("Autres (\(rest.count))", color: colors.gray.color) { m in rest.reduce(0) { $0 + (byMonth[$1.name]?[m] ?? 0) } }
            }
            Divider()
            row("Total", color: nil, bold: true) { m in lines.reduce(0) { $0 + (byMonth[$1.name]?[m] ?? 0) } }
        }
        .font(theme.font(7.5)).monospacedDigit().foregroundStyle(p.registerText.color)
    }

    private func row(_ name: String, color: Color?, bold: Bool = false, value: @escaping (Int) -> Int) -> some View {
        let values = (1...12).map(value)
        return GridRow {
            HStack(spacing: 3) {
                if let color { RoundedRectangle(cornerRadius: 1.5).fill(color).frame(width: 6, height: 6) }
                Text(name).lineLimit(1)
            }
            .frame(width: 96, alignment: .leading)
            ForEach(0..<12, id: \.self) { i in
                Text(values[i] == 0 ? "·" : AnnualText.euros(values[i]))
                    .foregroundStyle(values[i] == 0 ? theme.palette.registerSecondaryText.color : theme.palette.registerText.color)
            }
            Text(AnnualText.euros(values.reduce(0, +))).fontWeight(.semibold)
        }
        .fontWeight(bold ? .semibold : .regular)
    }
}

/// Barres empilées par mois des principales catégories.
private struct StackedCategoryBars: View {
    var lines: [Reports.CategoryLine]
    var byMonth: [String: [Int: Int]]
    var colors: ReportColors
    var top: Int = 6
    @Environment(\.theme) private var theme

    private struct Bar: Identifiable { var month: Int; var name: String; var cents: Int; var id: String { "\(month)|\(name)" } }

    var body: some View {
        let p = theme.palette
        let names = lines.prefix(top).map(\.name)
        let others = lines.dropFirst(top)
        let bars: [Bar] = (1...12).flatMap { m -> [Bar] in
            names.map { Bar(month: m, name: $0, cents: byMonth[$0]?[m] ?? 0) }
                + (others.isEmpty ? [] : [Bar(month: m, name: Reports.others, cents: others.reduce(0) { $0 + (byMonth[$1.name]?[m] ?? 0) })])
        }
        let order = names + (others.isEmpty ? [] : [Reports.others])
        Chart(bars) { b in
            BarMark(x: .value("Mois", AnnualText.shortMonths[b.month - 1]), y: .value("Montant", Double(b.cents) / 100), width: .ratio(0.7))
                .foregroundStyle(by: .value("Catégorie", b.name))
        }
        .chartForegroundStyleScale(domain: order, range: order.map { colors.color($0) })
        .chartLegend(position: .bottom, alignment: .leading, spacing: 6) {
            FlowLegend(names: order, colors: colors).foregroundStyle(p.registerText.color)
        }
        .modifier(EuroAxes(theme: theme))
    }
}

private struct FlowLegend: View {
    var names: [String]
    var colors: ReportColors
    @Environment(\.theme) private var theme
    var body: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8, alignment: .leading), count: 4), alignment: .leading, spacing: 3) {
            ForEach(names, id: \.self) { n in
                HStack(spacing: 4) {
                    RoundedRectangle(cornerRadius: 2).fill(colors.color(n)).frame(width: 8, height: 8)
                    Text(n).lineLimit(1)
                }
            }
        }
        .font(theme.font(8.5))
    }
}

private struct AnnualMatrixPage: View {
    var d: AnnualReportData

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            ReportCard(title: "Dépenses par catégorie et par mois (en euros)") {
                CategoryMatrix(lines: d.report.categories, byMonth: d.expenseByMonth, colors: d.report.colors, limit: AnnualReport.matrixRows)
            }
            ReportCard(title: "Principales catégories, mois par mois") {
                StackedCategoryBars(lines: d.report.categories, byMonth: d.expenseByMonth, colors: d.report.colors).frame(height: 230)
            }
        }
    }
}

private struct AnnualIncomePage: View {
    var d: AnnualReportData

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            ReportCard(title: "Revenus par catégorie") {
                if d.report.incomes.isEmpty { Text("Aucun revenu cette année.") } else {
                    CategoryCompareTable(lines: d.report.incomes, previous: d.previousIncomes, colors: d.report.colors,
                                         monthCount: d.months.count, hasPrevious: d.hasPrevious, previousYear: d.year - 1, limit: 12)
                }
            }
            ReportCard(title: "Revenus par catégorie et par mois (en euros)") {
                CategoryMatrix(lines: d.report.incomes, byMonth: d.incomeByMonth, colors: d.report.colors, limit: 8)
            }
            ReportCard(title: "Revenus mois par mois") {
                StackedCategoryBars(lines: d.report.incomes, byMonth: d.incomeByMonth, colors: d.report.colors, top: 5).frame(height: 190)
            }
        }
    }
}

// MARK: - Crédits

enum LoanColors {
    static func color(_ index: Int) -> Color { ReportColors.light[index % ReportColors.light.count].color }
}

private struct AnnualLoansPage: View {
    var d: AnnualReportData
    @Environment(\.theme) private var theme

    private struct DebtBar: Identifiable { var year: Int; var name: String; var index: Int; var cents: Int; var id: String { "\(year)|\(name)" } }
    private struct Payment: Identifiable { var month: Int; var cents: Int; var id: Int { month } }

    var body: some View {
        let p = theme.palette
        let loans = d.loans
        if loans.isEmpty {
            ReportCard(title: "Crédits") {
                Text("Aucun prêt en cours sur l'année.").font(theme.font(11)).foregroundStyle(p.registerSecondaryText.color)
                if d.loanPaymentsCents > 0 {
                    Text("Mensualités de crédits payées : \(AnnualText.money(d.loanPaymentsCents))").font(theme.font(11))
                }
            }
        } else {
            let start = loans.reduce(0) { $0 + $1.startRemainingCents }, end = loans.reduce(0) { $0 + $1.endRemainingCents }
            let repaid = loans.reduce(0) { $0 + $1.repaidCents }
            let known = loans.filter(\.hasSchedule)
            let cost = known.reduce(0) { $0 + ($1.interestCents ?? 0) + ($1.insuranceCents ?? 0) }
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 10) {
                    figure("Restant dû au 01/01/\(String(d.year))", AnnualText.money(start))
                    figure("Restant dû \(AnnualText.endShort(d))/\(String(d.year))", AnnualText.money(end))
                    figure("Capital remboursé", AnnualText.money(repaid))
                    figure(known.isEmpty ? "Mensualités payées" : "Intérêts et assurance",
                           AnnualText.money(known.isEmpty ? d.loanPaymentsCents : cost))
                }
                ReportCard(title: "Vos prêts") {
                    Grid(alignment: .trailing, horizontalSpacing: 8, verticalSpacing: 3) {
                        GridRow {
                            Text("Prêt").gridColumnAlignment(.leading)
                            Text("1er janv."); Text("Fin d'année"); Text("Remboursé"); Text("Intérêts"); Text("Mensualité"); Text("Fin prévue")
                        }
                        .foregroundStyle(p.registerSecondaryText.color)
                        Divider()
                        ForEach(loans) { l in
                            GridRow {
                                HStack(spacing: 4) {
                                    Circle().fill(LoanColors.color(l.colorIndex)).frame(width: 7, height: 7)
                                    Text(l.name).lineLimit(1)
                                }
                                .frame(maxWidth: 165, alignment: .leading)
                                Text(AnnualText.money(l.startRemainingCents))
                                Text(AnnualText.money(l.endRemainingCents))
                                Text(AnnualText.money(l.repaidCents))
                                Text(l.interestCents.map(AnnualText.money) ?? "—")
                                Text(l.monthlyCents > 0 ? AnnualText.money(l.monthlyCents) : "—")
                                Text(l.endRemainingCents == 0 ? "remboursé" : AnnualText.shortMonthYear(l.endMonth) + (l.isEstimated ? "*" : ""))
                            }
                        }
                        Divider()
                        GridRow {
                            Text("Total").fontWeight(.semibold)
                            Text(AnnualText.money(start)).fontWeight(.semibold)
                            Text(AnnualText.money(end)).fontWeight(.semibold)
                            Text(AnnualText.money(repaid)).fontWeight(.semibold)
                            Text(known.isEmpty ? "—" : AnnualText.money(known.reduce(0) { $0 + ($1.interestCents ?? 0) }))
                            Text(AnnualText.money(loans.reduce(0) { $0 + $1.monthlyCents })); Text("")
                        }
                    }
                    .font(theme.font(9.5)).monospacedDigit().foregroundStyle(p.registerText.color)
                    if loans.contains(where: \.isEstimated) {
                        Text("* Conditions du prêt non saisies : capital seulement, fin estimée d'après le compte (mois de fin saisi ou remboursements des 6 derniers mois).")
                            .font(theme.font(8.5)).foregroundStyle(p.registerSecondaryText.color).fixedSize(horizontal: false, vertical: true)
                    }
                }
                HStack(alignment: .top, spacing: 12) {
                    ReportCard(title: "Capital restant dû, fin de mois") {
                        Chart {
                            ForEach(loans) { l in
                                ForEach(l.points) { pt in
                                    AreaMark(x: .value("Mois", MonthInitialsAxes.key(pt.month.month)), y: .value("Montant", Double(pt.remainingCents) / 100),
                                             stacking: .standard)
                                        .foregroundStyle(by: .value("Prêt", l.name))
                                }
                            }
                        }
                        .chartForegroundStyleScale(domain: loans.map(\.name), range: loans.map { LoanColors.color($0.colorIndex) })
                        .chartLegend(.hidden)
                        .modifier(MonthInitialsAxes(theme: theme))
                        .frame(height: loans.count > 3 ? 120 : 160)
                    }
                    ReportCard(title: "Mensualités de crédits payées") {
                        Chart((1...12).map { Payment(month: $0, cents: d.loanPaymentsByMonth[$0] ?? 0) }) { m in
                            BarMark(x: .value("Mois", MonthInitialsAxes.key(m.month)), y: .value("Montant", Double(m.cents) / 100), width: .ratio(0.7))
                                .foregroundStyle(theme.accent.color)
                        }
                        .modifier(MonthInitialsAxes(theme: theme))
                        .frame(height: loans.count > 3 ? 120 : 160)
                    }
                }
                ReportCard(title: "Extinction de la dette (restant dû au 31 décembre)") {
                    let bars = debtBars(loans)
                    let years = Set(bars.map(\.year)).sorted()
                    let first = years.first ?? d.year, last = years.last ?? d.year
                    Chart(bars) { b in
                        BarMark(x: .value("Année", b.year), y: .value("Montant", Double(b.cents) / 100),
                                width: .fixed(max(3, 430 / CGFloat(max(years.count, 1)) * 0.7)))
                            .foregroundStyle(by: .value("Prêt", b.name))
                    }
                    .chartXScale(domain: (Double(first) - 0.6)...(Double(last) + 0.6))
                    .chartXAxis {
                        AxisMarks(values: years.filter { years.count <= 16 || ($0 - first) % 2 == 0 }) { v in
                            AxisValueLabel { if let y = v.as(Int.self) { Text(String(y)).foregroundStyle(p.registerSecondaryText.color) } }
                        }
                    }
                    .chartForegroundStyleScale(domain: loans.map(\.name), range: loans.map { LoanColors.color($0.colorIndex) })
                    .chartLegend(position: .bottom, alignment: .leading) {
                        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8, alignment: .leading), count: 3),
                                  alignment: .leading, spacing: 3) {
                            ForEach(loans) { l in
                                HStack(spacing: 4) {
                                    RoundedRectangle(cornerRadius: 2).fill(LoanColors.color(l.colorIndex)).frame(width: 8, height: 8)
                                    Text(l.name).lineLimit(1)
                                }
                            }
                        }
                        .font(theme.font(8.5)).foregroundStyle(p.registerText.color)
                    }
                    .chartYAxis {
                        AxisMarks { v in
                            AxisGridLine().foregroundStyle(p.paperLine.color)
                            AxisValueLabel { if let x = v.as(Double.self) { Text(Money.compact(x)).foregroundStyle(p.registerSecondaryText.color) } }
                        }
                    }
                    .font(theme.font(9))
                    .frame(height: loans.count > 3 ? 135 : 170)
                }
            }
        }
    }

    /// Restant dû en fin d'année : l'année du rapport puis les suivantes (au plus 40 barres).
    private func debtBars(_ loans: [AnnualLoan]) -> [DebtBar] {
        let lastYear = loans.flatMap { $0.future.map(\.year) }.max() ?? d.year
        let years = Array(d.year...max(d.year, lastYear)).prefix(40)
        return years.flatMap { y in
            loans.map { l -> DebtBar in
                let cents = y == d.year ? l.endRemainingCents : (l.future.first { $0.year == y }?.remainingCents ?? 0)
                return DebtBar(year: y, name: l.name, index: l.colorIndex, cents: cents)
            }
        }
    }

    private func figure(_ title: String, _ value: String) -> some View {
        let p = theme.palette
        return VStack(alignment: .leading, spacing: 4) {
            Text(title).font(theme.font(9)).foregroundStyle(p.registerSecondaryText.color).lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            Text(value).font(theme.font(14, weight: .semibold)).monospacedDigit().foregroundStyle(p.registerText.color)
                .lineLimit(1).minimumScaleFactor(0.6)
        }
        .padding(10)
        .frame(maxWidth: .infinity, minHeight: 58, alignment: .leading)
        .background(p.paper.color)
        .overlay(alignment: .leading) { Rectangle().fill(theme.accent.color).frame(width: 3) }
        .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(p.fieldBorder.color))
    }
}

/// Une page par prêt : conditions, avancement, échéances de l'année et suite du remboursement par année.
private struct AnnualLoanPage: View {
    var d: AnnualReportData
    var loan: AnnualLoan
    @Environment(\.theme) private var theme

    static let futureRows = 10

    var body: some View {
        let p = theme.palette
        let l = loan
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Circle().fill(LoanColors.color(l.colorIndex)).frame(width: 12, height: 12)
                Text(l.name).font(theme.font(16, weight: .semibold, title: true)).foregroundStyle(p.registerText.color)
                Spacer()
                Text(l.hasSchedule ? "Tableau d'amortissement" : "Estimation (conditions non saisies)")
                    .font(theme.font(10)).foregroundStyle(p.registerSecondaryText.color)
            }
            ReportCard(title: "En bref") {
                Grid(alignment: .leading, horizontalSpacing: 14, verticalSpacing: 4) {
                    if let principal = l.principalCents, let rate = l.rateMillis, let months = l.durationMonths {
                        GridRow { label("Capital emprunté"); value(AnnualText.money(principal)); label("Taux"); value(Rate.format(rate)) }
                        GridRow { label("Durée"); value("\(months) mois (\(String(format: "%.1f", Double(months) / 12).replacingOccurrences(of: ".", with: ",")) ans)")
                                  label("Mensualité"); value(l.monthlyCents > 0 ? AnnualText.money(l.monthlyCents) : "—") }
                    } else {
                        GridRow { label("Mensualité estimée"); value(l.monthlyCents > 0 ? AnnualText.money(l.monthlyCents) : "—"); label(""); value("") }
                    }
                    GridRow { label("Restant dû au 01/01"); value(AnnualText.money(l.startRemainingCents))
                              label("Restant dû \(AnnualText.endShort(d))"); value(AnnualText.money(l.endRemainingCents)) }
                    GridRow { label("Capital remboursé"); value(AnnualText.money(l.repaidCents))
                              label("Fin prévue"); value(l.endRemainingCents == 0 ? "remboursé" : AnnualText.monthYear(l.endMonth)) }
                    if let interest = l.interestCents {
                        GridRow { label("Intérêts de l'année"); value(AnnualText.money(interest))
                                  label("Assurance de l'année"); value(AnnualText.money(l.insuranceCents ?? 0)) }
                    }
                }
                .font(theme.font(10)).foregroundStyle(p.registerText.color)
                if let cost = l.remainingCostCents, l.endRemainingCents > 0 {
                    HStack(spacing: 6) { label("Intérêts et assurance restant à payer jusqu'à la fin :"); value(AnnualText.money(cost)) }
                        .font(theme.font(10)).foregroundStyle(p.registerText.color)
                }
                if l.borrowedCents > 0 {
                    HStack(spacing: 6) { label("Capital emprunté pendant l'année :"); value(AnnualText.money(l.borrowedCents)) }
                        .font(theme.font(10)).foregroundStyle(p.registerText.color)
                }
                if let principal = l.principalCents, principal > 0 {
                    let done = Double(principal - l.endRemainingCents) / Double(principal)
                    VStack(alignment: .leading, spacing: 3) {
                        GeometryReader { g in
                            ZStack(alignment: .leading) {
                                RoundedRectangle(cornerRadius: 3).fill(p.paperLine.color)
                                RoundedRectangle(cornerRadius: 3).fill(LoanColors.color(l.colorIndex))
                                    .frame(width: g.size.width * CGFloat(min(max(done, 0), 1)))
                            }
                        }
                        .frame(height: 8)
                        Text("\(Int((done * 100).rounded())) % du capital remboursé \(AnnualText.endLabel(d))")
                            .font(theme.font(9)).foregroundStyle(p.registerSecondaryText.color)
                    }
                    .padding(.top, 4)
                }
            }
            if l.hasSchedule {
                ReportCard(title: "Échéances de \(String(d.year))") { installments(l) }
            } else {
                ReportCard(title: "Capital restant dû, mois par mois") { monthPoints(l) }
            }
            ReportCard(title: l.hasSchedule ? "Suite du remboursement, année par année" : "Suite estimée, année par année (capital seul)") {
                futureTable(l)
            }
        }
    }

    private func label(_ t: String) -> some View { Text(t).foregroundStyle(theme.palette.registerSecondaryText.color) }
    private func value(_ t: String) -> some View { Text(t).fontWeight(.semibold).monospacedDigit() }

    private func installments(_ l: AnnualLoan) -> some View {
        let p = theme.palette
        return Grid(alignment: .trailing, horizontalSpacing: 8, verticalSpacing: 2.5) {
            GridRow {
                Text("N°"); Text("Date").gridColumnAlignment(.leading); Text("Mensualité"); Text("Capital"); Text("Intérêts")
                Text("Assurance"); Text("Restant dû")
            }
            .foregroundStyle(p.registerSecondaryText.color)
            Divider()
            ForEach(l.installments) { i in
                GridRow {
                    Text("\(i.number)").foregroundStyle(p.registerSecondaryText.color)
                    Text(Day.format(i.date))
                    Text(AnnualText.money(i.totalCents)); Text(AnnualText.money(i.principalCents)); Text(AnnualText.money(i.interestCents))
                    Text(AnnualText.money(i.insuranceCents)); Text(AnnualText.money(i.remainingCents))
                }
            }
            Divider()
            GridRow {
                Text(""); Text("Total").fontWeight(.semibold)
                Text(AnnualText.money(l.installments.reduce(0) { $0 + $1.totalCents })).fontWeight(.semibold)
                Text(AnnualText.money(l.repaidCents)).fontWeight(.semibold)
                Text(AnnualText.money(l.interestCents ?? 0)).fontWeight(.semibold)
                Text(AnnualText.money(l.insuranceCents ?? 0)).fontWeight(.semibold)
                Text("")
            }
        }
        .font(theme.font(9)).monospacedDigit().foregroundStyle(p.registerText.color)
    }

    private func monthPoints(_ l: AnnualLoan) -> some View {
        let p = theme.palette
        return Grid(alignment: .trailing, horizontalSpacing: 10, verticalSpacing: 2.5) {
            GridRow { Text("Mois").gridColumnAlignment(.leading); Text("Restant dû en fin de mois"); Text("Diminution") }
                .foregroundStyle(p.registerSecondaryText.color)
            Divider()
            ForEach(Array(l.points.enumerated()), id: \.offset) { i, pt in
                let before = i == 0 ? l.startRemainingCents : l.points[i - 1].remainingCents
                GridRow {
                    Text(pt.month.title)
                    Text(AnnualText.money(pt.remainingCents))
                    Text(AnnualText.money(before - pt.remainingCents)).foregroundStyle(p.registerSecondaryText.color)
                }
            }
        }
        .font(theme.font(9)).monospacedDigit().foregroundStyle(p.registerText.color)
    }

    private func futureTable(_ l: AnnualLoan) -> some View {
        let p = theme.palette
        let shown = Array(l.future.prefix(Self.futureRows))
        return VStack(alignment: .leading, spacing: 4) {
            if l.future.isEmpty {
                Text(l.endRemainingCents == 0 ? "Prêt remboursé." : "Pas assez d'historique pour estimer la suite.")
                    .font(theme.font(10)).foregroundStyle(p.registerSecondaryText.color)
            } else {
                Grid(alignment: .trailing, horizontalSpacing: 10, verticalSpacing: 2.5) {
                    GridRow {
                        Text("Année").gridColumnAlignment(.leading); Text("Échéances"); Text("Capital")
                        if l.hasSchedule { Text("Intérêts"); Text("Assurance") }
                        Text("Restant dû au 31/12")
                    }
                    .foregroundStyle(p.registerSecondaryText.color)
                    Divider()
                    ForEach(shown) { r in
                        GridRow {
                            Text(String(r.year)); Text("\(r.count)").foregroundStyle(p.registerSecondaryText.color)
                            Text(AnnualText.money(r.principalCents))
                            if l.hasSchedule { Text(AnnualText.money(r.interestCents ?? 0)); Text(AnnualText.money(r.insuranceCents ?? 0)) }
                            Text(AnnualText.money(r.remainingCents))
                        }
                    }
                }
                .font(theme.font(9)).monospacedDigit().foregroundStyle(p.registerText.color)
                if l.future.count > shown.count, let last = l.future.last {
                    let rest = l.future.dropFirst(shown.count)
                    let cost = rest.reduce(0) { $0 + ($1.interestCents ?? 0) + ($1.insuranceCents ?? 0) }
                    Text("… puis \(rest.count) années jusqu'en \(String(last.year)) : capital \(AnnualText.money(rest.reduce(0) { $0 + $1.principalCents }))"
                         + (l.hasSchedule ? ", intérêts et assurance \(AnnualText.money(cost))." : "."))
                        .font(theme.font(9)).foregroundStyle(p.registerSecondaryText.color)
                }
            }
        }
    }
}

// MARK: - Mois

private struct AnnualMonthPage: View {
    var d: AnnualReportData
    var detail: AnnualMonthDetail
    @Environment(\.theme) private var theme

    var body: some View {
        let p = theme.palette
        let avg = d.monthlyAverage
        let n = max(d.months.count, 1)
        var listData = d.report
        listData.largest = detail.largest
        let top = Array(detail.categories.prefix(14))
        let maxAmount = max(top.first?.amountCents ?? 1, 1)
        return VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                Text(detail.month.title).font(theme.font(17, weight: .semibold, title: true)).foregroundStyle(p.registerText.color)
                Spacer()
                Text("\(detail.count) opérations").font(theme.font(10)).foregroundStyle(p.registerSecondaryText.color)
            }
            HStack(spacing: 10) {
                tile("Revenus", detail.totals.income, avg.income, p.credit)
                tile("Dépenses", detail.totals.expense, avg.expense, p.debit)
                tile("Solde", detail.totals.net, avg.net, detail.totals.net < 0 ? p.debit : p.registerText)
            }
            ReportCard(title: "Dépenses par catégorie") {
                if top.isEmpty { Text("Aucune dépense ce mois-ci.").font(theme.font(10)) } else {
                    Grid(alignment: .trailing, horizontalSpacing: 8, verticalSpacing: 3) {
                        GridRow {
                            Text("Catégorie").gridColumnAlignment(.leading); Text("").gridColumnAlignment(.leading)
                            Text("Ce mois"); Text("Moyenne"); Text("Écart")
                        }
                        .foregroundStyle(p.registerSecondaryText.color)
                        ForEach(top) { c in
                            let mean = (d.report.categories.first { $0.name == c.name }?.amountCents ?? 0) / n
                            GridRow {
                                HStack(spacing: 5) {
                                    RoundedRectangle(cornerRadius: 2).fill(d.report.colors.color(c.name)).frame(width: 8, height: 8)
                                    Text(c.name).lineLimit(1)
                                }
                                .frame(width: 150, alignment: .leading)
                                GeometryReader { g in
                                    RoundedRectangle(cornerRadius: 2).fill(d.report.colors.color(c.name).opacity(0.8))
                                        .frame(width: max(2, g.size.width * CGFloat(c.amountCents) / CGFloat(maxAmount)))
                                }
                                .frame(width: 130, height: 8)
                                Text(AnnualText.money(c.amountCents))
                                Text(AnnualText.money(mean)).foregroundStyle(p.registerSecondaryText.color)
                                Text(Reports.changeLabel(c.amountCents, from: mean))
                                    .foregroundStyle((Reports.change(c.amountCents, from: mean).map { $0 > 25 } == true ? p.debit : p.registerSecondaryText).color)
                            }
                        }
                    }
                    .font(theme.font(9.5)).monospacedDigit().foregroundStyle(p.registerText.color)
                    if detail.categories.count > top.count {
                        let rest = detail.categories.dropFirst(top.count).reduce(0) { $0 + $1.amountCents }
                        Text("… et \(detail.categories.count - top.count) autres catégories : \(AnnualText.money(rest))")
                            .font(theme.font(9)).foregroundStyle(p.registerSecondaryText.color)
                    }
                }
            }
            ReportCard(title: "Plus grosses dépenses du mois") { LargestExpensesList(data: listData) }
        }
    }

    private func tile(_ title: String, _ value: Int, _ average: Int, _ color: UInt32) -> some View {
        let p = theme.palette
        return ReportCard(title: title) {
            Text(AnnualText.money(value)).font(theme.font(16, weight: .semibold)).monospacedDigit()
                .foregroundStyle(color.color).lineLimit(1).minimumScaleFactor(0.6)
            Text("Moyenne \(String(d.year)) : \(AnnualText.money(average)) (\(Reports.changeLabel(value, from: average)))")
                .font(theme.font(9)).foregroundStyle(p.registerSecondaryText.color).lineLimit(1).minimumScaleFactor(0.8)
        }
    }
}

// MARK: - Fenêtre

/// Choix de l'année puis création du PDF, ouvert dans Aperçu.
struct AnnualReportSheet: View {
    var storeURL: URL?
    var grouping: ReportGrouping = .sub
    @Environment(\.dismiss) private var dismiss
    @Environment(\.theme) private var theme
    @Environment(\.modelContext) private var context
    @Environment(AppPreferences.self) private var prefs
    @Query(sort: [SortDescriptor(\Account.order), SortDescriptor(\Account.name)]) private var accounts: [Account]
    @Query(sort: \Category.name) private var categories: [Category]
    @State private var year = AnnualReportData.defaultYear()
    @State private var includeOperations = false
    @State private var working = false
    @State private var error: String?

    private var years: [Int] {
        var d = FetchDescriptor<Transaction>(predicate: #Predicate { !$0.isPlanned }, sortBy: [SortDescriptor(\.date)])
        d.fetchLimit = 1
        return AnnualReportData.years(firstDate: (try? context.fetch(d))?.first?.date)
    }

    var body: some View {
        let p = theme.palette
        VStack(alignment: .leading, spacing: 14) {
            ThemedTitle(text: "Rapport annuel PDF")
            Picker("Année", selection: $year) {
                ForEach(years, id: \.self) { y in
                    Text(y == ReportMonth(containing: Date()).year ? "\(String(y)) (en cours)" : String(y)).tag(y)
                }
            }
            .frame(width: 280)
            Toggle("Ajouter le détail de toutes les opérations (beaucoup de pages)", isOn: $includeOperations)
            Text("Page de garde, sommaire, synthèse, évolution mois par mois, catégories, revenus, soldes, crédits et amortissement, plus grosses dépenses et une page par mois. Le PDF est enregistré dans le dossier « \(MonthlyReport.folder(storeURL: storeURL).lastPathComponent) » à côté de vos données, puis ouvert.")
                .font(theme.font(11)).foregroundStyle(p.registerSecondaryText.color).fixedSize(horizontal: false, vertical: true)
            if let error { Text(error).font(theme.font(11)).foregroundStyle(p.debit.color) }
            HStack {
                Button("Ouvrir le dossier") { NSWorkspace.shared.open(MonthlyReport.folder(storeURL: storeURL)) }
                    .buttonStyle(ThemedButtonStyle(prominent: false))
                    .disabled(!FileManager.default.fileExists(atPath: MonthlyReport.folder(storeURL: storeURL).path))
                Spacer()
                if working { ProgressView().controlSize(.small) }
                Button("Annuler") { dismiss() }.buttonStyle(ThemedButtonStyle(prominent: false)).keyboardShortcut(.cancelAction)
                Button("Créer le PDF") { create() }.buttonStyle(ThemedButtonStyle(prominent: true)).keyboardShortcut(.defaultAction)
                    .disabled(working)
            }
        }
        .padding(20)
        .frame(width: 500)
        .themedSurface(.inspector)
    }

    private func create() {
        working = true
        error = nil
        let light = ResolvedTheme.make(theme.id, dark: false, accent: prefs.accentHex(for: theme.id),
                                       density: theme.density, alternatingRows: theme.alternatingRows)
        // Laisse l'indicateur s'afficher avant le calcul (fait sur le fil principal : modèles SwiftData).
        DispatchQueue.main.async {
            do {
                let url = try AnnualReport.make(year: year, accounts: accounts, categories: categories, grouping: grouping,
                                                theme: light, storeURL: storeURL, includeOperations: includeOperations,
                                                archived: prefs.isHiddenOnHome)
                working = false
                NSWorkspace.shared.open(url)
                dismiss()
            } catch {
                working = false
                self.error = "Le PDF n'a pas pu être créé : \(error.localizedDescription)"
            }
        }
    }
}
