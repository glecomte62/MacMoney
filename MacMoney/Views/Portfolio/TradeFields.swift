import SwiftData
import SwiftUI

/// Champs titre de la fiche : titre, quantité, prix, frais, total (ou montant reçu), taux (titre en dollars).
struct TradeFields: View {
    var account: Account
    @Binding var trade: TradeEntry
    var onNewSecurity: () -> Void
    /// Date de l'opération (taux de la BCE de ce jour-là).
    var date: Date
    @Environment(\.modelContext) private var context
    @Environment(\.theme) private var theme
    @State private var converting = false
    @State private var downloading = false
    /// « BCE du 16/12/26 » après un téléchargement, ou l'erreur.
    @State private var rateNote: String?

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
                            Text(s.label).tag(Optional(s.uid))
                        }
                    }
                    .labelsHidden()
                    .frame(width: 96)
                    Button(action: onNewSecurity) { Image(systemName: "plus") }
                        .buttonStyle(.borderless).help("Nouveau titre…")
                }
            }
            if trade.kind != .dividend {
                labeled("Quantité", "number") { field("0,2640", width: 88, get: { trade.quantity }, set: { trade.quantity = $0; trade.refreshFees() }) }
                labeled("Prix (\(symbol))", "tag") { field("121,23", width: 64, get: { trade.price }, set: { trade.price = $0; trade.refreshFees() }) }
                labeled("Frais", "scissors") { field("1,07", width: 52, get: { trade.fees }, set: { trade.setFees($0) }) }
                    .help("Frais affichés par Revolut ; le total se calcule tout seul")
                labeled("Total (\(symbol))", "sum") { field("30,94", width: 64, get: { trade.total }, set: { trade.setTotal($0) }) }
                    .help("Montant total Revolut, frais compris (« Débit total » ou « Crédit total ») ; les frais se calculent tout seuls")
            } else {
                labeled("Reçu (\(symbol))", "banknote") { ThemedField(placeholder: "0,00", text: $trade.total, alignment: .trailing).frame(width: 90) }
            }
            if currency != "EUR" {
                labeled("Taux", "dollarsign") {
                    HStack(spacing: 3) {
                        ThemedField(placeholder: "taux", text: $trade.rate, alignment: .trailing).frame(width: 60)
                        Button { download(currency) } label: {
                            if downloading { ProgressView().controlSize(.mini) } else { Image(systemName: "arrow.down.circle") }
                        }
                        .buttonStyle(.borderless)
                        .disabled(downloading)
                        .help("Télécharger le taux officiel de la BCE à la date de l'opération (\(Day.format(date)))")
                        Button { converting = true } label: { Image(systemName: "eurosign.arrow.circlepath") }
                            .buttonStyle(.borderless)
                            .help("Calculer le taux d'après un change EUR → USD de Revolut")
                            .popover(isPresented: $converting) {
                                RateConverter { r in
                                    trade.rate = PortfolioMath.format(r, scale: 6, maxFraction: 6)
                                    converting = false
                                }
                            }
                    }
                }
                .overlay(alignment: .bottomLeading) {
                    if let rateNote {
                        Text(rateNote).font(theme.font(9.5)).foregroundStyle(theme.palette.registerSecondaryText.color)
                            .fixedSize().offset(y: 14)
                    }
                }
            }
        }
        .onAppear { _ = try? PortfolioStore.removeUnusedDuplicates(in: account, context: context) }
    }

    private func field(_ placeholder: String, width: CGFloat, get: @escaping () -> String, set: @escaping (String) -> Void) -> some View {
        ThemedField(placeholder: placeholder, text: Binding(get: get, set: set), alignment: .trailing).frame(width: width)
    }

    /// Taux de la BCE du jour de l'opération (ou du dernier jour coté avant).
    private func download(_ currency: String) {
        downloading = true
        rateNote = nil
        let day = date
        Task {
            do {
                let r = try await ExchangeRates.fetch(date: day, currency: currency)
                trade.rate = PortfolioMath.format(r.rateMicros, scale: 6, maxFraction: 6)
                rateNote = "BCE du \(Day.format(r.date))"
            } catch {
                rateNote = "Échec : \(error.localizedDescription)"
            }
            downloading = false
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
