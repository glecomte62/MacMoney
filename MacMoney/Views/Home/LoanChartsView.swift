import Charts
import SwiftUI

/// Accueil : durée restante de chaque prêt et charge mensuelle totale qui diminue à mesure que les prêts finissent.
/// Couleurs : palette catégorielle des rapports, dans l'ordre fixe des prêts (même couleur dans les deux graphiques).
struct LoanChartsView: View {
    var projections: [LoanOutlook.Projection]
    var today: Date = Date()
    @Environment(\.theme) private var theme
    @Environment(\.colorScheme) private var colorScheme
    @State private var hoveredMonth: Date?

    private var palette: [UInt32] { colorScheme == .dark ? ReportColors.dark : ReportColors.light }
    private func color(_ p: LoanOutlook.Projection) -> Color { palette[p.colorIndex % palette.count].color }
    /// Prêts à durée connue, de celui qui finit le plus tôt à celui qui finit le plus tard.
    private var dated: [LoanOutlook.Projection] { Self.byEnd(projections) }
    private var undated: [LoanOutlook.Projection] { projections.filter { $0.endMonth == nil } }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            ReportCard(title: "Durée restante des prêts") { durationChart }
            ReportCard(title: "Charge mensuelle des prêts") { chargeChart }
            if projections.contains(where: { $0.isEstimated && !$0.hasEndMonth }) {
                Text("Estimé : d'après les remboursements des 6 derniers mois (capital seulement). Indiquez la durée (mois de fin ou nombre de mensualités), ou les conditions du prêt pour un calcul exact (clic droit sur le compte › Modifier…).")
                    .font(theme.font(11)).foregroundStyle(theme.palette.registerSecondaryText.color)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    // MARK: Durée

    private var durationChart: some View {
        let p = theme.palette
        let start = LoanOutlook.monthStart(today)
        return VStack(alignment: .leading, spacing: 8) {
            if !dated.isEmpty {
                Chart(dated) { loan in
                    BarMark(xStart: .value("Début", start), xEnd: .value("Fin", loan.endMonth ?? start),
                            y: .value("Prêt", loan.name), height: .fixed(12))
                        .foregroundStyle(color(loan).opacity(loan.isEstimated && !loan.hasEndMonth ? 0.7 : 1))
                        .clipShape(RoundedRectangle(cornerRadius: 4))
                        .annotation(position: .top, alignment: .leading, spacing: 3) {
                            Text(loan.name).font(theme.font(11, weight: .medium)).foregroundStyle(p.registerText.color)
                                .lineLimit(1).fixedSize()
                        }
                        .annotation(position: .trailing, spacing: 6) {
                            Text(endLabel(loan)).font(theme.font(10.5)).foregroundStyle(p.registerSecondaryText.color)
                                .lineLimit(1).fixedSize()
                        }
                }
                .chartXAxis {
                    AxisMarks(values: .stride(by: .year, count: yearStride)) { _ in
                        AxisGridLine().foregroundStyle(p.paperLine.color.opacity(0.6))
                        AxisValueLabel(format: .dateTime.year()).foregroundStyle(p.registerSecondaryText.color)
                    }
                }
                .chartYAxis(.hidden)
                .chartXScale(domain: start...lastMonthPadded)
                .frame(height: CGFloat(dated.count) * 40 + 30)
            }
            ForEach(undated) { loan in
                Text("\(loan.name) : durée inconnue (aucun remboursement ces 6 derniers mois) — indiquez le mois de fin du prêt (clic droit sur le compte › Modifier…).")
                    .font(theme.font(11)).foregroundStyle(p.registerSecondaryText.color)
            }
        }
    }

    /// Prêts à durée connue triés par mois de fin croissant (à fin égale : par nom).
    static func byEnd(_ projections: [LoanOutlook.Projection]) -> [LoanOutlook.Projection] {
        projections.filter { $0.endMonth != nil }.sorted {
            ($0.endMonth!, $0.name.localizedLowercase) < ($1.endMonth!, $1.name.localizedLowercase)
        }
    }

    private func endLabel(_ loan: LoanOutlook.Projection) -> String {
        guard let end = loan.endMonth else { return "" }
        let years = loan.monthsLeft / 12, months = loan.monthsLeft % 12
        var duration = years > 0 ? "\(years) an\(years > 1 ? "s" : "")" : ""
        if months > 0 { duration += (duration.isEmpty ? "" : " ") + "\(months) mois" }
        return "fin \(end.formatted(.dateTime.month(.twoDigits).year())) · \(duration) · \(loan.monthsLeft) mens."
            + (loan.isEstimated && !loan.hasEndMonth ? " (estimé)" : "")
    }

    private var lastMonth: Date { dated.compactMap(\.endMonth).max() ?? today }
    /// Place à droite pour l'étiquette de la barre la plus longue (« fin 04/2045 · 18 ans 4 mois · 220 mens. »).
    private var lastMonthPadded: Date {
        let span = max(1, Day.calendar.dateComponents([.month], from: today, to: lastMonth).month ?? 1)
        return Day.calendar.date(byAdding: .month, value: max(8, span / 2), to: lastMonth) ?? lastMonth
    }
    private var yearStride: Int {
        let years = (Day.calendar.dateComponents([.year], from: today, to: lastMonth).year ?? 0)
        return years > 20 ? 5 : years > 8 ? 2 : 1
    }

    // MARK: Charge

    private var chargeChart: some View {
        let p = theme.palette
        let cells = LoanOutlook.charge(dated)
        let byKey = Dictionary(dated.map { ($0.key, $0) }, uniquingKeysWith: { a, _ in a })
        let names = dated.map(\.name)
        let totals = Dictionary(grouping: cells, by: \.month).mapValues { $0.reduce(0) { $0 + $1.paymentCents } }
        let current = totals[totals.keys.min() ?? today] ?? 0
        return VStack(alignment: .leading, spacing: 6) {
            if cells.isEmpty {
                Text("Pas encore de durée connue pour vos prêts.").font(theme.font(12)).foregroundStyle(p.registerSecondaryText.color)
            } else {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(Money.format(current, currency: true)).font(theme.font(20, weight: .semibold)).monospacedDigit()
                        .foregroundStyle(p.registerText.color)
                    Text("par mois aujourd'hui").font(theme.font(11)).foregroundStyle(p.registerSecondaryText.color)
                }
                Chart {
                    ForEach(cells) { c in
                        AreaMark(x: .value("Mois", c.month), y: .value("Mensualité", Double(c.paymentCents) / 100))
                            .foregroundStyle(by: .value("Prêt", byKey[c.key]?.name ?? ""))
                            .interpolationMethod(.stepEnd)
                    }
                    if let m = hoveredMonth.map(LoanOutlook.monthStart), let total = totals[m] {
                        RuleMark(x: .value("Mois", m))
                            .foregroundStyle(p.registerSecondaryText.color.opacity(0.7))
                            .lineStyle(StrokeStyle(lineWidth: 1))
                            .annotation(position: .top, overflowResolution: .init(x: .fit(to: .chart), y: .fit(to: .chart))) {
                                tooltip(month: m, total: total, cells: cells.filter { $0.month == m && $0.paymentCents > 0 }, byKey: byKey)
                            }
                    }
                }
                .chartForegroundStyleScale(domain: names, range: dated.map(color))
                .chartLegend(position: .bottom, alignment: .leading, spacing: 10)
                .chartXSelection(value: $hoveredMonth)
                .chartXAxis {
                    AxisMarks(values: .stride(by: .year, count: yearStride)) { _ in
                        AxisGridLine().foregroundStyle(p.paperLine.color.opacity(0.6))
                        AxisValueLabel(format: .dateTime.year()).foregroundStyle(p.registerSecondaryText.color)
                    }
                }
                .chartYAxis {
                    AxisMarks(position: .leading) { v in
                        AxisGridLine().foregroundStyle(p.paperLine.color.opacity(0.6))
                        AxisValueLabel {
                            if let d = v.as(Double.self) { Text(Money.format(Int(d * 100), currency: true)) }
                        }
                        .foregroundStyle(p.registerSecondaryText.color)
                    }
                }
                .frame(height: 220)
            }
        }
    }

    private func tooltip(month: Date, total: Int, cells: [LoanOutlook.ChargeCell], byKey: [String: LoanOutlook.Projection]) -> some View {
        let p = theme.palette
        return VStack(alignment: .leading, spacing: 3) {
            Text(month.formatted(.dateTime.month(.wide).year())).font(theme.font(11, weight: .semibold))
            ForEach(cells) { c in
                if let loan = byKey[c.key] {
                    HStack(spacing: 5) {
                        RoundedRectangle(cornerRadius: 2).fill(color(loan)).frame(width: 8, height: 8)
                        Text(loan.name).lineLimit(1)
                        Spacer(minLength: 8)
                        Text(Money.format(c.paymentCents, currency: true)).monospacedDigit()
                    }
                }
            }
            Divider()
            HStack { Text("Total"); Spacer(); Text(Money.format(total, currency: true)).monospacedDigit() }
                .font(theme.font(11, weight: .semibold))
        }
        .font(theme.font(11))
        .foregroundStyle(p.registerText.color)
        .padding(8)
        .frame(width: 260)
        .background(RoundedRectangle(cornerRadius: 6).fill(p.paper.color).shadow(color: .black.opacity(0.2), radius: 4, y: 2))
    }
}
