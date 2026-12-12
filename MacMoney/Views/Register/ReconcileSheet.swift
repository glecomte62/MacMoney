import SwiftData
import SwiftUI

struct ReconcileSheet: View {
    var account: Account
    var clearedCents: Int
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Environment(\.theme) private var theme
    @State private var statementText = ""
    @State private var error: String?

    private var statement: Int? { Money.parse(statementText) }

    var body: some View {
        let p = theme.palette
        VStack(alignment: .leading, spacing: 10) {
            ThemedTitle(text: "Rapprocher « \(account.name) »")
            Text("Pointez dans le registre les opérations qui figurent sur le relevé, puis saisissez son solde de fin.")
            HStack {
                Text("Solde du relevé :")
                ThemedField(placeholder: "0,00", text: $statementText, alignment: .trailing).frame(width: 140)
            }
            Text("Solde pointé : \(Money.format(clearedCents, currency: true))")
            if let s = statement {
                let diff = Reconciliation.difference(clearedCents: clearedCents, statementCents: s)
                Text(diff == 0 ? "Différence : 0,00 € — le compte est rapproché."
                               : "Différence : \(Money.format(diff, currency: true))")
                    .font(theme.font(12, weight: .semibold))
                    .foregroundStyle((diff == 0 ? p.credit : p.debit).color)
            }
            if let error { Text(error).foregroundStyle(p.debit.color) }
            HStack {
                Spacer()
                Button("Annuler") { dismiss() }.buttonStyle(ThemedButtonStyle()).keyboardShortcut(.cancelAction)
                Button("Terminer") {
                    do { try Reconciliation.finish(account: account, context: context); dismiss() }
                    catch { self.error = error.localizedDescription }
                }
                .buttonStyle(ThemedButtonStyle(prominent: true))
                .disabled(statement.map { Reconciliation.difference(clearedCents: clearedCents, statementCents: $0) != 0 } ?? true)
                .keyboardShortcut(.defaultAction)
            }
        }
        .font(theme.bodyFont)
        .foregroundStyle(p.registerText.color)
        .padding(16).frame(width: 440)
        .themedSurface(.inspector)
    }
}
