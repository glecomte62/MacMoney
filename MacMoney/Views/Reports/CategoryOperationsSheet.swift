import SwiftUI

/// Opérations d'une ligne du détail par catégorie (double-clic dans le rapport) ; double-clic sur une opération :
/// registre de son compte, opération sélectionnée.
struct CategoryOperationsSheet: View {
    /// Chemin de la catégorie (« A › B »).
    var title: String
    var period: String
    var entries: [ReportEntry]
    var onOpen: (UUID) -> Void
    @Environment(\.dismiss) private var dismiss
    @Environment(\.theme) private var theme
    @State private var selection: Int?

    private var totals: Reports.Totals {
        entries.reduce(into: Reports.Totals()) { $0.expense += $1.expenseCents; $0.income += $1.incomeCents }
    }

    var body: some View {
        let p = theme.palette
        let t = totals
        VStack(alignment: .leading, spacing: 10) {
            ThemedTitle(text: title.components(separatedBy: " › ").last ?? title)
            Text("\(title) — \(period) — \(entries.count) opération\(entries.count > 1 ? "s" : "")")
                .foregroundStyle(p.registerSecondaryText.color)
            header
            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(Array(entries.enumerated()), id: \.offset) { i, e in row(i, e) }
                }
            }
            .frame(minHeight: 200, maxHeight: 460)
            .background(p.paper.color)
            .overlay(Rectangle().strokeBorder(p.fieldBorder.color))
            HStack(spacing: 16) {
                Text("Double-cliquez une opération pour l'ouvrir dans son compte.")
                    .font(theme.font(10.5)).foregroundStyle(p.registerSecondaryText.color)
                Spacer()
                Text("Dépenses \(Money.format(t.expense, currency: true))")
                Text("Revenus \(Money.format(t.income, currency: true))")
                Text("Solde \(Money.format(t.net, currency: true))").fontWeight(.semibold)
                    .foregroundStyle((t.net < 0 ? p.debit : p.registerText).color)
            }
            .monospacedDigit()
            HStack {
                Spacer()
                Button("Fermer") { dismiss() }.buttonStyle(ThemedButtonStyle(prominent: true)).keyboardShortcut(.defaultAction)
            }
        }
        .font(theme.bodyFont)
        .foregroundStyle(p.registerText.color)
        .padding(16)
        .frame(width: 860)
        .themedSurface(.inspector)
    }

    private var header: some View {
        HStack(spacing: 8) {
            Text("Date").frame(width: 70, alignment: .leading)
            Text("Compte").frame(width: 170, alignment: .leading)
            Text("Bénéficiaire").frame(maxWidth: .infinity, alignment: .leading)
            Text("Catégorie").frame(width: 200, alignment: .leading)
            Text("Montant").frame(width: 100, alignment: .trailing)
        }
        .font(theme.font(11, weight: .semibold)).foregroundStyle(theme.palette.registerSecondaryText.color)
        .padding(.horizontal, 8)
    }

    private func row(_ i: Int, _ e: ReportEntry) -> some View {
        let p = theme.palette
        let selected = selection == i
        return HStack(spacing: 8) {
            Text(Day.format(e.date)).monospacedDigit().frame(width: 70, alignment: .leading)
            Text(e.account).lineLimit(1).frame(width: 170, alignment: .leading)
            HStack(spacing: 4) {
                Text(e.payee.isEmpty ? "—" : e.payee).lineLimit(1)
                if e.isRefund {
                    Text("Remboursement").font(theme.font(9.5, weight: .semibold))
                        .padding(.horizontal, 5).padding(.vertical, 1)
                        .background(Capsule().fill(p.credit.color.opacity(0.18)))
                        .foregroundStyle(p.credit.color)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Text(e.fullPath.dropFirst(e.fullPath.count > 1 ? 1 : 0).joined(separator: " › "))
                .lineLimit(1).foregroundStyle(p.registerSecondaryText.color).frame(width: 200, alignment: .leading)
            Text(Money.format(e.amountCents, currency: true)).monospacedDigit()
                .foregroundStyle((e.amountCents < 0 ? p.debit : p.credit).color)
                .frame(width: 100, alignment: .trailing)
        }
        .foregroundStyle(selected ? .white : p.registerText.color)
        .padding(.horizontal, 8).padding(.vertical, 4)
        .background(selected ? theme.accent.color : (i % 2 == 0 ? p.paperAlt : p.paper).color)
        .contentShape(Rectangle())
        .gesture(TapGesture(count: 2).onEnded { if let uid = e.transactionUID { onOpen(uid) } }
            .exclusively(before: TapGesture().onEnded { selection = i }))
    }
}
