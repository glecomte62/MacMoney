import SwiftData
import SwiftUI

/// Clôture anticipée : un paiement du reste dû (modifiable) remplace les mensualités restantes.
struct PaymentPlanCloseSheet: View {
    var plan: PaymentPlan
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Environment(\.theme) private var theme
    @Query(sort: [SortDescriptor(\Account.order), SortDescriptor(\Account.name)]) private var accounts: [Account]
    @State private var date = Day.normalize(Date())
    @State private var amount = ""
    @State private var accountKey = ""
    @State private var error: String?

    var body: some View {
        let p = theme.palette
        let choices = accounts.filter { $0.kind != .loan && !$0.hidden }
        VStack(alignment: .leading, spacing: 12) {
            ThemedTitle(text: "Clôturer « \(plan.name.isEmpty ? plan.payee : plan.name) »")
            Text("Les mensualités encore à payer sont remplacées par un seul paiement. Une date passée ou d'aujourd'hui crée un paiement validé ; une date future, une opération prévue.")
                .font(theme.font(11)).foregroundStyle(p.registerSecondaryText.color)
                .fixedSize(horizontal: false, vertical: true)
            Grid(alignment: .leading, horizontalSpacing: 10, verticalSpacing: 8) {
                GridRow {
                    Text("Montant")
                    HStack { ThemedField(placeholder: "0,00", text: $amount, alignment: .trailing).frame(width: 120); Text("€") }
                }
                GridRow { Text("Date"); DatePicker("", selection: $date, displayedComponents: .date).labelsHidden().fixedSize() }
                GridRow {
                    Text("Compte")
                    Picker("", selection: $accountKey) {
                        Text("— à choisir —").tag("")
                        ForEach(choices) { Text($0.name).tag($0.key) }
                    }.labelsHidden().fixedSize().frame(width: 260, alignment: .leading)
                }
            }
            if let error { Text(error).foregroundStyle(p.debit.color).font(theme.font(11)) }
            HStack {
                Spacer()
                Button("Annuler") { dismiss() }.buttonStyle(ThemedButtonStyle()).keyboardShortcut(.cancelAction)
                Button("Clôturer") { save() }.buttonStyle(ThemedButtonStyle(prominent: true)).keyboardShortcut(.defaultAction)
                    .disabled(accountKey.isEmpty)
            }
        }
        .font(theme.bodyFont)
        .foregroundStyle(p.registerText.color)
        .padding(16)
        .frame(width: 480)
        .themedSurface(.inspector)
        .onAppear {
            amount = Money.format(PaymentPlanStore.remainingCents(plan, context: context))
            accountKey = plan.accountKey ?? ""
        }
    }

    private func save() {
        guard let cents = Money.parse(amount) else { error = "Montant illisible."; return }
        do {
            try PaymentPlanStore.close(plan, date: date, accountKey: accountKey, amountCents: cents, context: context)
            dismiss()
        } catch {
            self.error = error.localizedDescription
        }
    }
}
