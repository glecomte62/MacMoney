import SwiftUI

/// Accueil : reste du budget du mois, enveloppes dépassées, mise de côté du mois précédent à faire.
struct BudgetHomeCard: View {
    var current: Budget.Month
    var previous: Budget.Month?
    /// Montant à mettre de côté pour le mois précédent (0 : rien à faire ou déjà fait).
    var previousToSave: Int
    var onOpen: () -> Void
    @Environment(\.theme) private var theme

    var body: some View {
        let p = theme.palette
        let over = current.lines.filter { $0.level == .over }
        Button(action: onOpen) {
            ReportCard(title: "Budget de \(current.month.label)") {
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text(current.remainingCents >= 0 ? "Reste \(Money.format(current.remainingCents, currency: true))"
                                                         : "Dépassé de \(Money.format(-current.remainingCents, currency: true))")
                            .fontWeight(.semibold)
                            .foregroundStyle((current.remainingCents >= 0 ? p.credit : p.debit).color)
                        Text("sur \(Money.format(current.capCents, currency: true))").foregroundStyle(p.registerSecondaryText.color)
                        Spacer()
                        Image(systemName: "chevron.right").foregroundStyle(p.registerSecondaryText.color)
                    }
                    if !over.isEmpty {
                        Text("Dépassé : " + over.map { $0.path.last ?? "" }.joined(separator: ", "))
                            .foregroundStyle(p.debit.color)
                    }
                    if let previous, previousToSave > 0 {
                        Text("\(previous.month.title) : \(Money.format(previousToSave, currency: true)) à mettre de côté")
                            .foregroundStyle(p.credit.color)
                    }
                }
                .monospacedDigit()
                .font(theme.font(12)).foregroundStyle(p.registerText.color)
            }
        }
        .buttonStyle(.plain)
    }
}
