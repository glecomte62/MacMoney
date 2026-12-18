import SwiftData
import SwiftUI

/// Champs titre de la fiche : titre, quantité, prix (ou brut), taux (titre en dollars), frais (ou retenue).
struct TradeFields: View {
    var account: Account
    @Binding var trade: TradeEntry
    var onNewSecurity: () -> Void
    @Environment(\.modelContext) private var context
    @Environment(\.theme) private var theme
    @State private var converting = false

    private var securities: [Security] {
        account.securities.sorted { $0.label.localizedStandardCompare($1.label) == .orderedAscending }
    }

    private var selected: Security? { securities.first { $0.uid == trade.securityUID } }

    var body: some View {
        let currency = selected?.currency ?? "EUR"
        let symbol = currency == "USD" ? "$" : "€"
        HStack(alignment: .bottom, spacing: 6) {
            labeled("Titre", "chart.line.uptrend.xyaxis") {
                HStack(spacing: 4) {
                    Picker("", selection: Binding(get: { trade.securityUID }, set: choose)) {
                        Text("Choisir…").tag(UUID?.none)
                        ForEach(securities) { s in
                            Text(s.symbol.isEmpty || s.symbol == s.name ? s.name : "\(s.symbol) · \(s.name)").tag(Optional(s.uid))
                        }
                    }
                    .labelsHidden()
                    .frame(minWidth: 100, maxWidth: 170)
                    Button(action: onNewSecurity) { Image(systemName: "plus") }
                        .buttonStyle(.borderless).help("Nouveau titre…")
                }
            }
            if trade.kind != .dividend {
                labeled("Quantité", "number") { ThemedField(placeholder: "0,2640", text: $trade.quantity, alignment: .trailing).frame(width: 92) }
                labeled("Prix (\(symbol))", "tag") { ThemedField(placeholder: "147,32", text: $trade.price, alignment: .trailing).frame(width: 70) }
                labeled("Total (\(symbol))", "sum") { ThemedField(placeholder: "39,99", text: $trade.total, alignment: .trailing).frame(width: 70) }
                    .help("Le montant affiché par Revolut, frais compris (ex. −39,99 $ : tapez 39,99)")
            } else {
                labeled("Reçu (\(symbol))", "banknote") { ThemedField(placeholder: "0,00", text: $trade.total, alignment: .trailing).frame(width: 100) }
            }
            if currency != "EUR" {
                labeled("1 € = … $", "dollarsign") {
                    HStack(spacing: 3) {
                        ThemedField(placeholder: "taux", text: $trade.rate, alignment: .trailing).frame(width: 62)
                        Button("€ → $") { converting = true }
                            .buttonStyle(.borderless).font(theme.font(11, weight: .semibold))
                            .help("Calculer le taux d'après un change EUR → USD de Revolut")
                            .popover(isPresented: $converting) {
                                RateConverter { r in
                                    trade.rate = PortfolioMath.format(r, scale: 6, maxFraction: 6)
                                    converting = false
                                }
                            }
                    }
                }
            }
        }
        .onAppear { _ = try? PortfolioStore.removeUnusedDuplicates(in: account, context: context) }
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
