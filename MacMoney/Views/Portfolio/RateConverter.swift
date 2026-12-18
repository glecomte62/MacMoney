import SwiftUI

/// Calcule le taux 1 € = x $ à partir d'un change du courtier (ex. Revolut : 37,14 € → 39,93 $).
struct RateConverter: View {
    var onRate: (Int) -> Void
    @Environment(\.theme) private var theme
    @State private var euros = ""
    @State private var dollars = ""

    var body: some View {
        let p = theme.palette
        let rate = TradeEntry.rateMicros(euros: euros, foreign: dollars)
        VStack(alignment: .leading, spacing: 8) {
            Text("Taux d'après un change").font(theme.font(13, weight: .semibold))
            Text("Dans Revolut, ouvrez un virement « Personnel · EUR → Compte de courtage » : il indique les euros envoyés et les dollars reçus.")
                .font(theme.font(11)).foregroundStyle(p.registerSecondaryText.color)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 6) {
                ThemedField(placeholder: "37,14", text: $euros, alignment: .trailing).frame(width: 80)
                Text("€  →")
                ThemedField(placeholder: "39,93", text: $dollars, alignment: .trailing).frame(width: 80)
                Text("$")
            }
            HStack {
                Text(rate.map { "1 € = \(PortfolioMath.format($0, scale: 6, maxFraction: 4)) $" } ?? "1 € = … $")
                    .monospacedDigit()
                Spacer()
                Button("Utiliser ce taux") { if let rate { onRate(rate) } }
                    .buttonStyle(ThemedButtonStyle(prominent: true)).disabled(rate == nil)
            }
        }
        .font(theme.font(12))
        .foregroundStyle(p.registerText.color)
        .padding(14)
        .frame(width: 330)
    }
}
