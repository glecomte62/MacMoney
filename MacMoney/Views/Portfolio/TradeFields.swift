import SwiftData
import SwiftUI

/// Champs titre de la fiche : titre, quantité, prix (ou brut), taux (titre en dollars), frais (ou retenue).
struct TradeFields: View {
    var account: Account
    @Binding var trade: TradeEntry
    var onNewSecurity: () -> Void
    @Environment(\.modelContext) private var context
    @Environment(\.theme) private var theme

    private var securities: [Security] {
        account.securities.sorted { $0.label.localizedStandardCompare($1.label) == .orderedAscending }
    }

    private var selected: Security? { securities.first { $0.uid == trade.securityUID } }

    var body: some View {
        let currency = selected?.currency ?? "EUR"
        let symbol = currency == "USD" ? "$" : "€"
        HStack(alignment: .bottom, spacing: 8) {
            labeled("Titre", "chart.line.uptrend.xyaxis") {
                HStack(spacing: 4) {
                    Picker("", selection: Binding(get: { trade.securityUID }, set: choose)) {
                        Text("Choisir…").tag(UUID?.none)
                        ForEach(securities) { s in
                            Text(s.symbol.isEmpty || s.symbol == s.name ? s.name : "\(s.symbol) · \(s.name)").tag(Optional(s.uid))
                        }
                    }
                    .labelsHidden()
                    .frame(minWidth: 130, maxWidth: 200)
                    Button(action: onNewSecurity) { Image(systemName: "plus") }
                        .buttonStyle(.borderless).help("Nouveau titre…")
                }
            }
            if trade.kind != .dividend {
                labeled("Quantité", "number") { ThemedField(placeholder: "0", text: $trade.quantity, alignment: .trailing).frame(width: 80) }
                labeled("Prix (\(symbol))", "tag") { ThemedField(placeholder: "0,00", text: $trade.price, alignment: .trailing).frame(width: 90) }
            } else {
                labeled("Brut (\(symbol))", "banknote") { ThemedField(placeholder: "0,00", text: $trade.price, alignment: .trailing).frame(width: 90) }
            }
            if currency != "EUR" {
                labeled("1 € = … $", "dollarsign.arrow.circlepath") {
                    ThemedField(placeholder: "1,08", text: $trade.rate, alignment: .trailing).frame(width: 74)
                }
            }
            labeled(trade.kind == .dividend ? "Retenue (\(symbol))" : "Frais (\(symbol))", "scissors") {
                ThemedField(placeholder: "0", text: $trade.fees, alignment: .trailing).frame(width: 70)
            }
        }
    }

    /// Choix du titre ; pour un titre en dollars, le taux actuel est proposé si le champ est vide.
    private func choose(_ uid: UUID?) {
        var t = trade
        t.securityUID = uid
        if let s = securities.first(where: { $0.uid == uid }), s.currency != "EUR", t.rate.trimmingCharacters(in: .whitespaces).isEmpty,
           let r = PortfolioStore.rateMicros(s.currency, context: context) {
            t.rate = PortfolioMath.format(r, scale: 6, maxFraction: 6)
        }
        trade = t
    }

    private func labeled(_ title: String, _ symbol: String, @ViewBuilder content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Label(title, systemImage: symbol)
                .font(theme.font(10.5, weight: .medium))
                .foregroundStyle(theme.palette.registerSecondaryText.color)
                .labelStyle(.titleAndIcon)
                .lineLimit(1)
            content()
        }
    }
}
