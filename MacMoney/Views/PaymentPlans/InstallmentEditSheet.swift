import SwiftData
import SwiftUI

/// Date et montant d'une mensualité ; le reste dû peut être réparti sur les suivantes.
struct InstallmentEditSheet: View {
    var installment: PaymentPlanInstallment
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Environment(\.theme) private var theme
    @State private var date = Date()
    @State private var amount = ""
    @State private var spread = true
    @State private var error: String?

    var body: some View {
        let p = theme.palette
        VStack(alignment: .leading, spacing: 12) {
            ThemedTitle(text: "Mensualité \(installment.number)")
            Grid(alignment: .leading, horizontalSpacing: 10, verticalSpacing: 8) {
                GridRow { Text("Date"); DatePicker("", selection: $date, displayedComponents: .date).labelsHidden().fixedSize() }
                GridRow {
                    Text("Montant")
                    HStack { ThemedField(placeholder: "0,00", text: $amount, alignment: .trailing).frame(width: 120); Text("€") }
                }
            }
            Toggle("Répartir le reste sur les mensualités suivantes", isOn: $spread)
            if let error { Text(error).foregroundStyle(p.debit.color).font(theme.font(11)) }
            HStack {
                Spacer()
                Button("Annuler") { dismiss() }.buttonStyle(ThemedButtonStyle()).keyboardShortcut(.cancelAction)
                Button("Enregistrer") { save() }.buttonStyle(ThemedButtonStyle(prominent: true)).keyboardShortcut(.defaultAction)
            }
        }
        .font(theme.bodyFont)
        .foregroundStyle(p.registerText.color)
        .padding(16)
        .frame(width: 420)
        .themedSurface(.inspector)
        .onAppear { date = installment.date; amount = Money.format(installment.amountCents) }
    }

    private func save() {
        guard let cents = Money.parse(amount) else { error = "Montant illisible."; return }
        do {
            try PaymentPlanStore.update(installment, date: date, amountCents: cents, rebalance: spread, context: context)
            dismiss()
        } catch {
            self.error = error.localizedDescription
        }
    }
}
