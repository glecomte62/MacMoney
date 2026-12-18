import SwiftData
import SwiftUI

/// Création ou modification d'un titre (nom, symbole, ISIN, devise) ; suppression d'un titre sans opération.
struct SecurityEditorSheet: View {
    var account: Account
    var security: Security?
    var onSaved: (Security) -> Void = { _ in }
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Environment(\.theme) private var theme
    @State private var name = ""
    @State private var symbol = ""
    @State private var isin = ""
    @State private var currency = "USD"
    @State private var error: String?

    var body: some View {
        let p = theme.palette
        VStack(alignment: .leading, spacing: 12) {
            ThemedTitle(text: security == nil ? "Nouveau titre" : "Titre « \(security?.label ?? "") »")
            Grid(alignment: .leading, horizontalSpacing: 10, verticalSpacing: 8) {
                GridRow { Text("Nom"); ThemedField(placeholder: "Apple, ETF Monde…", text: $name).frame(width: 260) }
                GridRow { Text("Symbole"); ThemedField(placeholder: "AAPL", text: $symbol).frame(width: 120) }
                GridRow { Text("ISIN"); ThemedField(placeholder: "facultatif", text: $isin).frame(width: 200) }
                GridRow {
                    Text("Devise")
                    Picker("", selection: $currency) {
                        Text("Dollar (USD)").tag("USD")
                        Text("Euro (EUR)").tag("EUR")
                    }
                    .pickerStyle(.segmented).labelsHidden().frame(width: 240)
                    .disabled(!(security?.trades.isEmpty ?? true))
                }
            }
            if let error { Text(error).foregroundStyle(p.debit.color).font(theme.font(11)) }
            HStack {
                if let security, security.trades.isEmpty {
                    Button("Supprimer le titre", role: .destructive) { delete(security) }.buttonStyle(ThemedButtonStyle())
                }
                Spacer()
                Button("Annuler") { dismiss() }.buttonStyle(ThemedButtonStyle()).keyboardShortcut(.cancelAction)
                Button(security == nil ? "Ajouter" : "Enregistrer") { save() }
                    .buttonStyle(ThemedButtonStyle(prominent: true)).keyboardShortcut(.defaultAction)
            }
        }
        .font(theme.bodyFont)
        .foregroundStyle(p.registerText.color)
        .padding(16)
        .frame(width: 440)
        .themedSurface(.inspector)
        .onAppear {
            guard let security else { return }
            name = security.name; symbol = security.symbol; isin = security.isin; currency = security.currency
        }
    }

    private func save() {
        do {
            if let security {
                try PortfolioStore.update(security, name: name, symbol: symbol, isin: isin, currency: currency, context: context)
                onSaved(security)
            } else {
                let s = try PortfolioStore.createSecurity(in: account, name: name, symbol: symbol, isin: isin, currency: currency, context: context)
                onSaved(s)
            }
            dismiss()
        } catch { self.error = error.localizedDescription }
    }

    private func delete(_ s: Security) {
        do { try PortfolioStore.deleteSecurity(s, context: context); dismiss() } catch { self.error = error.localizedDescription }
    }
}
