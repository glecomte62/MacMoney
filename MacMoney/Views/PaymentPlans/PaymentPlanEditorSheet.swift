import SwiftData
import SwiftUI

/// Création d'un plan (formulaire + mensualités proposées, modifiables) ou modification de ses renseignements.
struct PaymentPlanEditorSheet: View {
    var plan: PaymentPlan?
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Environment(\.theme) private var theme
    @Query(sort: [SortDescriptor(\Account.order), SortDescriptor(\Account.name)]) private var accounts: [Account]
    @State private var name = ""
    @State private var payee = ""
    @State private var iban = ""
    @State private var reference = ""
    @State private var category = ""
    @State private var accountKey = ""
    @State private var total = ""
    @State private var count = 6
    @State private var first = Day.normalize(Date())
    @State private var rows: [Row] = []
    @State private var error: String?

    struct Row: Identifiable {
        var id: Int
        var date: Date
        var amount: String
    }

    var body: some View {
        let p = theme.palette
        let choices = accounts.filter { $0.kind != .loan && !$0.hidden }
        VStack(alignment: .leading, spacing: 12) {
            ThemedTitle(text: plan == nil ? "Nouveau plan de paiement" : "Modifier le plan")
            Grid(alignment: .leading, horizontalSpacing: 10, verticalSpacing: 8) {
                GridRow { Text("Nom"); ThemedField(placeholder: "Taxe 2026…", text: $name) }
                GridRow { Text("Bénéficiaire"); ThemedField(placeholder: "Bénéficiaire", text: $payee) }
                GridRow { Text("IBAN"); ThemedField(placeholder: "facultatif", text: $iban) }
                GridRow { Text("Communication"); ThemedField(placeholder: "facultatif", text: $reference) }
                GridRow { Text("Catégorie"); CategoryField(text: $category, excluding: nil) }
                GridRow {
                    Text("Compte")
                    Picker("", selection: $accountKey) {
                        Text("— à choisir —").tag("")
                        ForEach(choices) { Text($0.name).tag($0.key) }
                    }.labelsHidden().fixedSize().frame(width: 280, alignment: .leading)
                }
                if plan == nil {
                    GridRow {
                        Text("Montant total")
                        HStack { ThemedField(placeholder: "0,00", text: $total).frame(width: 120); Text("€") }
                    }
                    GridRow {
                        Text("Première date")
                        DatePicker("", selection: $first, displayedComponents: .date).labelsHidden().fixedSize()
                    }
                    GridRow {
                        Text("Mensualités")
                        Stepper(value: $count, in: 1...60) { Text("\(count)") }.fixedSize()
                    }
                }
            }
            if plan == nil {
                Text("Mensualités proposées (modifiables)").font(theme.font(12, weight: .semibold))
                ScrollView {
                    VStack(spacing: 4) {
                        ForEach($rows) { $row in
                            HStack {
                                Text("\(row.id)").frame(width: 28, alignment: .leading)
                                DatePicker("", selection: $row.date, displayedComponents: .date).labelsHidden().fixedSize()
                                ThemedField(placeholder: "0,00", text: $row.amount, alignment: .trailing).frame(width: 110)
                                Text("€")
                                Spacer()
                            }
                        }
                    }
                }
                .frame(height: 180)
                Text(sumText).font(theme.font(11)).foregroundStyle(p.registerSecondaryText.color)
            }
            if let error { Text(error).foregroundStyle(p.debit.color).font(theme.font(11)) }
            HStack {
                Spacer()
                Button("Annuler") { dismiss() }.buttonStyle(ThemedButtonStyle()).keyboardShortcut(.cancelAction)
                Button(plan == nil ? "Créer le plan" : "Enregistrer") { save() }
                    .buttonStyle(ThemedButtonStyle(prominent: true)).keyboardShortcut(.defaultAction)
                    .disabled(accountKey.isEmpty || payee.trimmingCharacters(in: .whitespaces).isEmpty)
            }
        }
        .font(theme.bodyFont)
        .foregroundStyle(p.registerText.color)
        .padding(16)
        .frame(width: 560)
        .themedSurface(.inspector)
        .onAppear(perform: load)
        .onChange(of: total) { regenerate() }
        .onChange(of: count) { regenerate() }
        .onChange(of: first) { regenerate() }
    }

    private var sumText: String {
        let sum = rows.compactMap { Money.parse($0.amount) }.reduce(0, +)
        guard let t = Money.parse(total) else { return "Somme : \(Money.format(sum, currency: true))" }
        return sum == t ? "Somme : \(Money.format(sum, currency: true)) ✓"
                        : "Somme : \(Money.format(sum, currency: true)) — écart de \(Money.format(t - sum, currency: true)) avec le total"
    }

    private func load() {
        if let plan {
            name = plan.name; payee = plan.payee; iban = plan.iban; reference = plan.reference
            category = plan.category?.path ?? ""
            accountKey = plan.accountKey ?? ""
        } else {
            accountKey = accounts.first { $0.kind == .checking && !$0.hidden }?.key ?? ""
            regenerate()
        }
    }

    private func regenerate() {
        let cents = Money.parse(total) ?? 0
        let amounts = PaymentPlanMath.split(totalCents: cents, count: count)
        rows = zip(PaymentPlanMath.monthlyDates(first: first, count: count), amounts).enumerated()
            .map { Row(id: $0.offset + 1, date: $0.element.0, amount: Money.format($0.element.1)) }
    }

    private func save() {
        do {
            if let plan {
                try PaymentPlanStore.updateDetails(plan, name: name, payee: payee, iban: iban, reference: reference,
                                                   categoryPath: category, context: context)
                if accountKey != plan.accountKey { try PaymentPlanStore.move(plan, toAccountKey: accountKey, context: context) }
            } else {
                guard let cents = Money.parse(total) else { error = "Montant total illisible."; return }
                var parsed: [(date: Date, amountCents: Int)] = []
                for r in rows {
                    guard let a = Money.parse(r.amount) else { error = "Montant illisible à la ligne \(r.id)."; return }
                    parsed.append((r.date, a))
                }
                _ = try PaymentPlanStore.create(PaymentPlanStore.Draft(name: name, payee: payee, iban: iban, reference: reference,
                                                                       categoryPath: category, accountKey: accountKey,
                                                                       totalCents: cents, rows: parsed), context: context)
            }
            dismiss()
        } catch {
            self.error = error.localizedDescription
        }
    }
}
