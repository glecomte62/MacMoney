import SwiftData
import SwiftUI

/// En-tête d'un compte Placements : espèces, valeur des titres, valeur totale, plus-value latente.
struct PortfolioHeaderView: View {
    var account: Account
    @Environment(\.theme) private var theme

    var body: some View {
        let p = theme.palette
        let s = PortfolioStore.summary(account)
        let cash = AccountBalance.fromTransactions(account)
        HStack(spacing: 22) {
            cell("Espèces", Money.format(cash, currency: true), color: (cash < 0 ? p.debit : p.registerText).color)
            cell("Titres", Money.format(s.securitiesCents, currency: true), color: p.registerText.color)
            cell("Valeur totale", Money.format(cash + s.securitiesCents, currency: true), color: p.registerText.color, bold: true)
            cell("Plus-value latente", GainText.signed(s.unrealizedCents) + GainText.percent(s.unrealizedCents, of: s.costCents),
                 color: (s.unrealizedCents < 0 ? p.debit : p.credit).color)
            Spacer()
            if s.missingPrice {
                Label("Cours manquant", systemImage: "exclamationmark.triangle.fill").foregroundStyle(p.debit.color)
            } else if s.stale {
                Label("Cours à mettre à jour", systemImage: "clock.badge.exclamationmark").foregroundStyle(Color.orange)
            }
        }
        .font(theme.font(12))
        .padding(.horizontal, 16).padding(.vertical, 8)
        .background(p.paperAlt.color)
    }

    private func cell(_ title: String, _ value: String, color: Color, bold: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(title.uppercased()).font(theme.font(10, weight: .semibold)).foregroundStyle(theme.palette.registerSecondaryText.color)
            Text(value).font(theme.font(14, weight: bold ? .bold : .semibold)).monospacedDigit().foregroundStyle(color)
        }
    }
}

/// Textes des plus-values : « +12,34 € », « (+5,1 %) ».
enum GainText {
    static func signed(_ cents: Int) -> String { (cents > 0 ? "+" : "") + Money.format(cents, currency: true) }

    static func percent(_ cents: Int, of base: Int) -> String {
        guard base > 0 else { return "" }
        let v = Double(cents) / Double(base) * 100
        return " (" + (v > 0 ? "+" : "") + v.formatted(.number.precision(.fractionLength(1)).locale(Locale(identifier: "fr_FR"))) + " %)"
    }

    /// Montant en devise (× 10⁶) signé : « +12,34 $ ».
    static func signedForeign(_ micros: Int, currency: String) -> String {
        let cents = Int((Double(micros) / 10_000).rounded())
        return (cents > 0 ? "+" : "") + Money.format(cents) + Money.nbsp + (currency == "USD" ? "$" : currency)
    }

    /// Gain ou perte « comme le courtier » : en dollars puis en euros pour un titre en dollars, en euros sinon.
    static func both(cents: Int, micros: Int?, currency: String) -> String {
        guard currency != "EUR", let micros else { return signed(cents) }
        return "\(signedForeign(micros, currency: currency)) (\(signed(cents)))"
    }

    /// Phrase d'un titre vendu : « NVDA vendu : perte de 9,05 $ (−8,42 €) ».
    static func closedSentence(_ line: PortfolioStore.Line) -> String {
        let p = line.position
        let currency = line.security.currency
        let word = p.realizedCents < 0 ? "perte" : "gain"
        let euros = Money.format(abs(p.realizedCents), currency: true)
        if currency == "EUR" { return "\(line.security.label) vendu : \(word) de \(euros)" }
        let foreign = Money.format(abs(Int((Double(p.realizedMicros) / 10_000).rounded()))) + Money.nbsp + "$"
        return "\(line.security.label) vendu : \(word) de \(foreign) (\(euros))"
    }
}

/// Panneau Portefeuille d'un compte Placements : une ligne par titre, cours modifiables, taux EUR/USD.
struct PortfolioView: View {
    var account: Account
    /// Ouvre l'opération dans le registre du compte.
    var onOpenTransaction: (UUID) -> Void
    @Environment(\.modelContext) private var context
    @Environment(\.theme) private var theme
    @State private var rateText = ""
    @State private var error: String?
    @State private var editing: Security?
    @State private var creating = false
    @State private var showing: Security?
    @State private var showsClosed = true
    @State private var converting = false
    @State private var downloading = false

    private let widths: [CGFloat] = [100, 110, 110, 50, 110, 200, 90]

    var body: some View {
        let p = theme.palette
        let s = PortfolioStore.summary(account)
        let cash = AccountBalance.fromTransactions(account)
        VStack(alignment: .leading, spacing: 10) {
            toolbar
            if let error { Text(error).font(theme.font(11)).foregroundStyle(p.debit.color) }
            VStack(spacing: 0) {
                header
                if s.open.isEmpty {
                    Text("Aucun titre détenu. Saisissez un achat dans le registre (fiche › Achat).")
                        .foregroundStyle(p.registerSecondaryText.color).padding(16)
                }
                ForEach(Array(s.open.enumerated()), id: \.element.id) { i, line in row(line, stripe: i % 2 == 1) }
                totalRow("Titres", value: s.securitiesCents, unrealized: s.unrealizedCents, cost: s.costCents, dividends: s.dividendsCents)
                HStack {
                    Text("Espèces")
                    Spacer()
                    Text(Money.format(cash, currency: true)).monospacedDigit().frame(width: widths[4], alignment: .trailing)
                    Color.clear.frame(width: widths[5] + widths[6], height: 1)
                }
                .padding(.horizontal, 10).padding(.vertical, 5)
                HStack {
                    Text("Valeur du compte").fontWeight(.bold)
                    Spacer()
                    Text(Money.format(cash + s.securitiesCents, currency: true)).fontWeight(.bold).monospacedDigit()
                        .frame(width: widths[4], alignment: .trailing)
                    Color.clear.frame(width: widths[5] + widths[6], height: 1)
                }
                .padding(.horizontal, 10).padding(.vertical, 6)
                .overlay(alignment: .top) { Rectangle().fill(p.paperLine.color).frame(height: 1) }
            }
            .background(PaperBackground())
            .clipShape(RoundedRectangle(cornerRadius: theme.style.cornerRadius, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: theme.style.cornerRadius, style: .continuous).strokeBorder(p.fieldBorder.color))
            if !s.closed.isEmpty {
                DisclosureGroup(isExpanded: $showsClosed) {
                    VStack(spacing: 0) {
                        ForEach(s.closed) { line in
                            HStack {
                                Text(line.security.label).fontWeight(.semibold)
                                Text(line.security.name).foregroundStyle(p.registerSecondaryText.color)
                                Spacer()
                                Text(GainText.closedSentence(line))
                                    .foregroundStyle((line.position.realizedCents < 0 ? p.debit : p.credit).color)
                                Text("Dividendes \(Money.format(line.position.dividendsCents, currency: true))")
                                    .foregroundStyle(p.registerSecondaryText.color)
                            }
                            .monospacedDigit()
                            .padding(.horizontal, 10).padding(.vertical, 4)
                            .contentShape(Rectangle())
                            .onTapGesture(count: 2) { showing = line.security }
                        }
                    }
                } label: {
                    Text("Titres vendus (\(s.closed.count)) — gain ou perte réalisé").font(theme.font(12, weight: .semibold))
                }
            }
            if !s.unused.isEmpty {
                HStack(spacing: 8) {
                    Text("Titres sans opération :").foregroundStyle(p.registerSecondaryText.color)
                    ForEach(s.unused) { sec in
                        Button { editing = sec } label: { Text(sec.label) }.buttonStyle(ThemedButtonStyle()).controlSize(.small)
                            .help("Modifier ou supprimer ce titre")
                    }
                }
                .font(theme.font(11.5))
            }
            Text("Gain / perte : ce que valent vos titres au cours saisi, moins ce qu’ils vous ont coûté (frais compris). Tapez le cours du jour dans sa cellule puis ↩. Double-cliquez un titre pour voir ses opérations.")
                .font(theme.font(10.5)).foregroundStyle(p.registerSecondaryText.color)
            Spacer(minLength: 0)
        }
        .font(theme.font(12.5))
        .foregroundStyle(p.registerText.color)
        .padding(14)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(p.paperAlt.color)
        .onAppear {
            _ = try? PortfolioStore.removeUnusedDuplicates(in: account, context: context)
            loadRate()
        }
        .sheet(item: $editing) { SecurityEditorSheet(account: account, security: $0) }
        .sheet(isPresented: $creating) { SecurityEditorSheet(account: account, security: nil) }
        .sheet(item: $showing) { sec in
            SecurityTradesSheet(security: sec) { uid in showing = nil; onOpenTransaction(uid) }
        }
    }

    private var usesDollars: Bool { account.securities.contains { $0.currency == "USD" } }

    private var toolbar: some View {
        let p = theme.palette
        let r = PortfolioStore.rate("USD", context: context)
        return HStack(spacing: 8) {
            if usesDollars || r != nil {
                Text("1 € =")
                ThemedField(placeholder: "1,08", text: $rateText, alignment: .trailing)
                    .frame(width: 80)
                    .onSubmit(saveRate)
                Text("$")
                Button("Enregistrer le taux", action: saveRate).buttonStyle(ThemedButtonStyle()).controlSize(.small)
                Button { downloadToday() } label: {
                    Label(downloading ? "…" : "Taux BCE du jour", systemImage: "arrow.down.circle")
                }
                .buttonStyle(ThemedButtonStyle()).controlSize(.small).disabled(downloading)
                .help("Télécharger le dernier taux officiel de la Banque centrale européenne")
                Button("€ → $…") { converting = true }.buttonStyle(ThemedButtonStyle()).controlSize(.small)
                    .help("Calculer le taux d'après un change EUR → USD de Revolut")
                    .popover(isPresented: $converting) {
                        RateConverter { r in
                            rateText = PortfolioMath.format(r, scale: 6, maxFraction: 6)
                            converting = false
                            saveRate()
                        }
                    }
                if let r {
                    Text("saisi le \(Day.format(r.date))")
                        .font(theme.font(11))
                        .foregroundStyle((PortfolioStore.isStale(r.date, today: Date()) ? Color.orange : p.registerSecondaryText.color))
                } else {
                    Text("taux à saisir").font(theme.font(11)).foregroundStyle(p.debit.color)
                }
            }
            Spacer()
            Button { creating = true } label: { Label("Nouveau titre…", systemImage: "plus") }.buttonStyle(ThemedButtonStyle())
        }
    }

    private var header: some View {
        let p = theme.palette
        return HStack(spacing: 0) {
            Text("Titre").frame(maxWidth: .infinity, alignment: .leading)
            Text("Quantité").frame(width: widths[0], alignment: .trailing)
            Text("Prix de revient").frame(width: widths[1], alignment: .trailing)
            Text("Cours").frame(width: widths[2], alignment: .trailing)
            Text("").frame(width: widths[3])
            Text("Valeur").frame(width: widths[4], alignment: .trailing)
            Text("Gain / perte").frame(width: widths[5], alignment: .trailing)
            Text("Dividendes").frame(width: widths[6], alignment: .trailing)
        }
        .font(theme.font(10.5, weight: .semibold))
        .foregroundStyle(p.registerSecondaryText.color)
        .padding(.horizontal, 10).padding(.vertical, 6)
        .background(p.paper.color)
        .overlay(alignment: .bottom) { Rectangle().fill(p.paperLine.color).frame(height: 1) }
    }

    private func row(_ line: PortfolioStore.Line, stripe: Bool) -> some View {
        let p = theme.palette
        let sec = line.security
        let pos = line.position
        return HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 1) {
                Text(sec.label).fontWeight(.semibold)
                if sec.name != sec.label { Text(sec.name).font(theme.font(10.5)).foregroundStyle(p.registerSecondaryText.color) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Text(PortfolioMath.format(pos.quantityE8, scale: 8, maxFraction: 6)).frame(width: widths[0], alignment: .trailing)
            Text(pos.averageCostCents.map { Money.format($0, currency: true) } ?? "—").frame(width: widths[1], alignment: .trailing)
            PriceCell(security: sec, onError: { error = $0 }).frame(width: widths[2], alignment: .trailing)
            VStack(spacing: 0) {
                Text(sec.currency == "USD" ? "$" : "€")
                if line.priceStale, sec.priceMicros != nil {
                    Image(systemName: "clock").font(.system(size: 9)).foregroundStyle(Color.orange)
                        .help("Cours du \(sec.priceDate.map(Day.format) ?? "?") : à mettre à jour")
                }
            }
            .frame(width: widths[3])
            Text(line.valueCents.map { Money.format($0, currency: true) } ?? "cours ?")
                .foregroundStyle(line.valueCents == nil ? p.debit.color : p.registerText.color)
                .frame(width: widths[4], alignment: .trailing)
            Text(line.unrealizedCents.map { GainText.both(cents: $0, micros: line.unrealizedMicros, currency: sec.currency) } ?? "—")
                .foregroundStyle(((line.unrealizedCents ?? 0) < 0 ? p.debit : p.credit).color)
                .lineLimit(1).minimumScaleFactor(0.8)
                .frame(width: widths[5], alignment: .trailing)
            Text(pos.dividendsCents == 0 ? "—" : Money.format(pos.dividendsCents, currency: true))
                .frame(width: widths[6], alignment: .trailing)
        }
        .monospacedDigit()
        .padding(.horizontal, 10).padding(.vertical, 4 + theme.rowPadding)
        .background(theme.alternatingRows && stripe ? p.paperAlt.color : Color.clear)
        .contentShape(Rectangle())
        .onTapGesture(count: 2) { showing = sec }
        .contextMenu {
            Button("Opérations du titre…") { showing = sec }
            Button("Modifier le titre…") { editing = sec }
        }
    }

    private func totalRow(_ title: String, value: Int, unrealized: Int, cost: Int, dividends: Int) -> some View {
        let p = theme.palette
        return HStack(spacing: 0) {
            Text(title).fontWeight(.semibold).frame(maxWidth: .infinity, alignment: .leading)
            Text(Money.format(cost, currency: true)).foregroundStyle(p.registerSecondaryText.color)
                .frame(width: widths[0] + widths[1], alignment: .trailing)
                .help("Coût des titres détenus")
            Color.clear.frame(width: widths[2] + widths[3], height: 1)
            Text(Money.format(value, currency: true)).fontWeight(.semibold).frame(width: widths[4], alignment: .trailing)
            Text(GainText.signed(unrealized) + GainText.percent(unrealized, of: cost))
                .foregroundStyle((unrealized < 0 ? p.debit : p.credit).color)
                .lineLimit(1).minimumScaleFactor(0.8)
                .frame(width: widths[5], alignment: .trailing)
            Text(Money.format(dividends, currency: true)).frame(width: widths[6], alignment: .trailing)
        }
        .monospacedDigit()
        .padding(.horizontal, 10).padding(.vertical, 6)
        .overlay(alignment: .top) { Rectangle().fill(p.paperLine.color).frame(height: 1) }
    }

    private func loadRate() {
        rateText = PortfolioStore.rate("USD", context: context).map { PortfolioMath.format($0.ratePerEurMicros, scale: 6, maxFraction: 6) } ?? ""
    }

    private func downloadToday() {
        downloading = true
        Task {
            do {
                let r = try await ExchangeRates.fetch(date: Date(), currency: "USD")
                try PortfolioStore.setRate("USD", micros: r.rateMicros, date: r.date, context: context)
                error = nil
                loadRate()
            } catch { self.error = "Taux non téléchargé : \(error.localizedDescription)" }
            downloading = false
        }
    }

    private func saveRate() {
        guard let v = PortfolioMath.parse(rateText, scale: 6), v > 0 else { error = "Taux illisible (ex. 1,08)."; return }
        do { try PortfolioStore.setRate("USD", micros: v, date: Date(), context: context); error = nil; loadRate() }
        catch { self.error = error.localizedDescription }
    }
}

/// Cours d'un titre, modifiable sur place ; enregistré avec la date du jour.
private struct PriceCell: View {
    var security: Security
    var onError: (String?) -> Void
    @Environment(\.modelContext) private var context
    @State private var text = ""

    var body: some View {
        ThemedField(placeholder: "à saisir", text: $text, alignment: .trailing)
            .frame(width: 96)
            .onSubmit(save)
            .onAppear(perform: load)
            .onChange(of: security.priceMicros) { load() }
            .help(security.priceDate.map { "Cours du \(Day.format($0))" } ?? "Saisissez le cours puis ↩")
    }

    private func load() {
        text = security.priceMicros.map { PortfolioMath.format($0, scale: 6, maxFraction: 4) } ?? ""
    }

    private func save() {
        guard let v = PortfolioMath.parse(text, scale: 6), v > 0 else { onError("Cours illisible."); return }
        do { try PortfolioStore.setPrice(security, micros: v, date: Date(), context: context); onError(nil) }
        catch { onError(error.localizedDescription) }
    }
}

/// Opérations d'un titre ; double-clic pour l'ouvrir dans le registre.
struct SecurityTradesSheet: View {
    var security: Security
    var onOpen: (UUID) -> Void
    @Environment(\.dismiss) private var dismiss
    @Environment(\.theme) private var theme

    private var rows: [(trade: SecurityTrade, t: Transaction)] {
        security.trades.compactMap { tr in tr.transaction.map { (tr, $0) } }
            .sorted { ($0.t.date, $0.t.sortIndex) > ($1.t.date, $1.t.sortIndex) }
    }

    var body: some View {
        let p = theme.palette
        let symbol = security.currency == "USD" ? "$" : "€"
        VStack(alignment: .leading, spacing: 10) {
            ThemedTitle(text: "\(security.label) — opérations")
            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(Array(rows.enumerated()), id: \.offset) { i, r in
                        HStack {
                            Text(Day.format(r.t.date)).frame(width: 70, alignment: .leading)
                            Text(label(r.trade.kind)).frame(width: 80, alignment: .leading)
                            Text(r.trade.kind == .dividend ? "" : PortfolioMath.format(r.trade.quantityE8, scale: 8, maxFraction: 6))
                                .frame(width: 80, alignment: .trailing)
                            Text("\(PortfolioMath.format(r.trade.unitPriceMicros, scale: 6, maxFraction: 4)) \(symbol)")
                                .frame(width: 100, alignment: .trailing)
                            Spacer()
                            Text(Money.format(r.t.amountCents, currency: true))
                                .foregroundStyle((r.t.amountCents < 0 ? p.debit : p.credit).color)
                            if r.t.isPlanned { Text("prévue").font(theme.font(10)).foregroundStyle(p.registerSecondaryText.color) }
                        }
                        .monospacedDigit()
                        .padding(.horizontal, 8).padding(.vertical, 4)
                        .background((i % 2 == 1 ? p.paperAlt : p.paper).color)
                        .contentShape(Rectangle())
                        .onTapGesture(count: 2) { onOpen(r.t.uid); dismiss() }
                    }
                }
            }
            .frame(minHeight: 160, maxHeight: 420)
            .overlay(Rectangle().strokeBorder(p.fieldBorder.color))
            HStack {
                Text("Double-cliquez une opération pour l'ouvrir dans le registre.")
                    .font(theme.font(10.5)).foregroundStyle(p.registerSecondaryText.color)
                Spacer()
                Button("Fermer") { dismiss() }.buttonStyle(ThemedButtonStyle()).keyboardShortcut(.cancelAction)
            }
        }
        .font(theme.font(12.5))
        .foregroundStyle(p.registerText.color)
        .padding(16)
        .frame(width: 560)
        .themedSurface(.inspector)
    }

    private func label(_ k: SecurityTradeKind) -> String {
        switch k {
        case .buy: "Achat"
        case .sell: "Vente"
        case .dividend: "Dividende"
        }
    }
}
