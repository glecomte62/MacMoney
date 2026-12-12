import SwiftData
import SwiftUI

struct ReconcileSheet: View {
    var account: Account
    var clearedCents: Int
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var statementText = ""
    @State private var error: String?

    private var statement: Int? { Money.parse(statementText) }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Rapprocher « \(account.name) »").font(Win95.fontBold)
            Text("Pointez dans le registre les opérations qui figurent sur le relevé, puis saisissez son solde de fin.")
            HStack { Text("Solde du relevé :"); Win95Field(placeholder: "0,00", text: $statementText, alignment: .trailing).frame(width: 140) }
            Text("Solde pointé : \(Money.format(clearedCents, currency: true))")
            if let s = statement {
                let diff = Reconciliation.difference(clearedCents: clearedCents, statementCents: s)
                Text(diff == 0 ? "Différence : 0,00 € — le compte est rapproché."
                               : "Différence : \(Money.format(diff, currency: true))")
                    .font(Win95.fontBold).foregroundStyle(diff == 0 ? Win95.credit : Win95.debit)
            }
            if let error { Text(error).foregroundStyle(Win95.debit) }
            HStack {
                Spacer()
                Button("Annuler") { dismiss() }.buttonStyle(Win95ButtonStyle()).keyboardShortcut(.cancelAction)
                Button("Terminer") {
                    do { try Reconciliation.finish(account: account, context: context); dismiss() }
                    catch { self.error = error.localizedDescription }
                }
                .buttonStyle(Win95ButtonStyle())
                .disabled(statement.map { Reconciliation.difference(clearedCents: clearedCents, statementCents: $0) != 0 } ?? true)
                .keyboardShortcut(.defaultAction)
            }
        }
        .font(Win95.font).padding(14).frame(width: 420).background(Win95.face)
    }
}
