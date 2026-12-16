import SwiftData
import SwiftUI

/// Feuille « Mettre de côté » : crée le virement du reste du mois vers le livret (montant modifiable).
struct SaveAsideSheet: View {
    var month: ReportMonth
    var amountCents: Int
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Environment(\.theme) private var theme
    @Query(sort: [SortDescriptor(\Account.order), SortDescriptor(\Account.name)]) private var accounts: [Account]
    @State private var amount = ""
    @State private var fromKey = ""
    @State private var toKey = ""
    @State private var error: String?

    var body: some View {
        let p = theme.palette
        let choices = accounts.filter { $0.kind != .loan && !$0.hidden }
        VStack(alignment: .leading, spacing: 12) {
            ThemedTitle(text: "Mettre de côté — \(month.title)")
            Text("Crée un virement non pointé ; faites le vrai virement dans votre banque, la synchronisation le reconnaîtra.")
                .font(theme.font(11)).foregroundStyle(p.registerSecondaryText.color)
                .fixedSize(horizontal: false, vertical: true)
            Grid(alignment: .leading, horizontalSpacing: 10, verticalSpacing: 8) {
                GridRow {
                    Text("Montant")
                    HStack { ThemedField(placeholder: "0,00", text: $amount).frame(width: 120); Text("€") }
                }
                GridRow {
                    Text("Depuis")
                    Picker("", selection: $fromKey) {
                        Text("— à choisir —").tag("")
                        ForEach(choices) { Text($0.name).tag($0.key) }
                    }.labelsHidden().frame(width: 260)
                }
                GridRow {
                    Text("Vers")
                    Picker("", selection: $toKey) {
                        Text("— à choisir —").tag("")
                        ForEach(choices) { Text($0.name).tag($0.key) }
                    }.labelsHidden().frame(width: 260)
                }
                GridRow { Text("Date"); Text(Day.format(Date())) }
            }
            if let error { Text(error).foregroundStyle(p.debit.color).font(theme.font(11)) }
            HStack {
                Spacer()
                Button("Annuler") { dismiss() }.buttonStyle(ThemedButtonStyle()).keyboardShortcut(.cancelAction)
                Button("Valider") { validate() }.buttonStyle(ThemedButtonStyle(prominent: true)).keyboardShortcut(.defaultAction)
                    .disabled(fromKey.isEmpty || toKey.isEmpty)
            }
        }
        .font(theme.bodyFont)
        .foregroundStyle(p.registerText.color)
        .padding(16)
        .frame(width: 480)
        .themedSurface(.inspector)
        .onAppear {
            amount = Money.format(amountCents)
            if let s = try? BudgetStore.setup(context: context) {
                fromKey = s.fromAccountKey ?? ""
                toKey = s.savingsAccountKey ?? ""
            }
        }
    }

    private func validate() {
        guard let cents = Money.parse(amount) else { error = "Montant illisible."; return }
        guard let from = accounts.first(where: { $0.key == fromKey }), let to = accounts.first(where: { $0.key == toKey }) else {
            error = "Choisissez les deux comptes."
            return
        }
        do {
            try BudgetStore.saveAside(month: month, amountCents: cents, from: from, to: to, date: Date(), context: context)
            // Succès : le livret choisi ici devient celui des prochains mois.
            if let s = try? BudgetStore.setup(context: context) {
                s.fromAccountKey = fromKey
                s.savingsAccountKey = toKey
                try? context.save()
            }
            dismiss()
        } catch {
            self.error = error.localizedDescription
        }
    }
}
