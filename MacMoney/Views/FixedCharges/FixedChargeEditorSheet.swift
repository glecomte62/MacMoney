import SwiftData
import SwiftUI

/// Création ou modification d'une charge fixe.
struct FixedChargeEditorSheet: View {
    var charge: FixedCharge?
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Environment(\.theme) private var theme

    @State private var name = ""
    @State private var kind = FixedChargeKind.monthly
    @State private var amount = ""
    @State private var monthTexts = Array(repeating: "", count: 12)
    @State private var matchText = ""
    @State private var category = ""
    @State private var hasDueDay = false
    @State private var dueDay = 5
    @State private var active = true
    @State private var error: String?
    @State private var loaded = false

    var body: some View {
        let p = theme.palette
        VStack(alignment: .leading, spacing: 14) {
            ThemedTitle(text: charge == nil ? "Nouvelle charge fixe" : "Modifier la charge")
            Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 10) {
                GridRow { Text("Intitulé"); ThemedField(placeholder: "Loyer, énergie…", text: $name) }
                GridRow {
                    Text("Type")
                    Picker("", selection: $kind) { ForEach(FixedChargeKind.allCases) { Text($0.label).tag($0) } }
                        .pickerStyle(.segmented).labelsHidden().fixedSize()
                }
                if kind == .monthly {
                    GridRow { Text("Montant mensuel"); ThemedField(placeholder: "0,00", text: $amount, alignment: .trailing).frame(width: 120) }
                } else {
                    GridRow(alignment: .top) {
                        Text("Montant par mois")
                        LazyVGrid(columns: Array(repeating: GridItem(.fixed(84), spacing: 8), count: 6), alignment: .leading, spacing: 6) {
                            ForEach(0..<12, id: \.self) { i in
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(FixedChargesView.monthNames[i]).font(theme.font(10)).foregroundStyle(p.registerSecondaryText.color)
                                    ThemedField(placeholder: "", text: $monthTexts[i], alignment: .trailing)
                                }
                            }
                        }
                    }
                }
                GridRow {
                    Text("Rapprocher avec")
                    VStack(alignment: .leading, spacing: 4) {
                        ThemedField(placeholder: "texte du bénéficiaire (ex. « ENGIE »)", text: $matchText)
                        Text("Opérations du compte des frais fixes dont le bénéficiaire ou le mémo contient ce texte…")
                            .font(theme.font(10)).foregroundStyle(p.registerSecondaryText.color)
                    }
                }
                GridRow { Text("… ou la catégorie"); CategoryField(text: $category, excluding: nil) }
                GridRow {
                    Text("Jour habituel")
                    HStack(spacing: 8) {
                        Toggle("Le", isOn: $hasDueDay).toggleStyle(.checkbox)
                        if hasDueDay {
                            Stepper(value: $dueDay, in: 1...31) { Text("\(dueDay)").monospacedDigit().frame(width: 24) }
                            Text("du mois (non passée 5 jours après)").foregroundStyle(p.registerSecondaryText.color)
                        } else {
                            Text("fin du mois").foregroundStyle(p.registerSecondaryText.color)
                        }
                    }
                }
                GridRow { Text(""); Toggle("Active", isOn: $active).toggleStyle(.checkbox) }
            }
            .font(theme.font(12)).foregroundStyle(p.registerText.color)
            if let error { Text(error).font(theme.font(11)).foregroundStyle(p.debit.color) }
            HStack {
                if let charge {
                    Button("Supprimer…") { context.delete(charge); try? context.save(); dismiss() }
                        .buttonStyle(ThemedButtonStyle(prominent: false))
                }
                Spacer()
                Button("Annuler") { dismiss() }.buttonStyle(ThemedButtonStyle(prominent: false)).keyboardShortcut(.cancelAction)
                Button(charge == nil ? "Créer" : "Enregistrer", action: save)
                    .buttonStyle(ThemedButtonStyle(prominent: true)).keyboardShortcut(.defaultAction)
                    .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
            }
        }
        .padding(20)
        .frame(width: 680)
        .themedSurface(.inspector)
        .onAppear(perform: load)
    }

    private func load() {
        guard !loaded else { return }
        loaded = true
        guard let c = charge else { return }
        name = c.name
        kind = c.kind
        amount = c.amountCents == 0 ? "" : Money.format(c.amountCents)
        for (m, v) in c.monthAmounts { monthTexts[m - 1] = Money.format(v) }
        matchText = c.matchText
        category = c.category?.path ?? ""
        hasDueDay = c.dueDay != nil
        dueDay = c.dueDay ?? 5
        active = c.active
    }

    private func save() {
        do {
            var monthAmounts: [Int: Int] = [:]
            var monthly = 0
            if kind == .monthly {
                guard let v = Money.parse(amount.isEmpty ? "0" : amount) else { error = "Montant illisible."; return }
                monthly = abs(v)
            } else {
                for (i, t) in monthTexts.enumerated() where !t.trimmingCharacters(in: .whitespaces).isEmpty {
                    guard let v = Money.parse(t) else { error = "Montant illisible en \(FixedChargesView.monthNames[i])."; return }
                    if v != 0 { monthAmounts[i + 1] = abs(v) }
                }
            }
            let c = charge ?? {
                let n = FixedCharge(name: name, kind: kind)
                context.insert(n)
                n.order = (try? context.fetch(FetchDescriptor<FixedCharge>()).count) ?? 0
                return n
            }()
            c.name = name.trimmingCharacters(in: .whitespaces)
            c.kind = kind
            c.amountCents = monthly
            c.monthAmounts = monthAmounts
            c.matchText = matchText.trimmingCharacters(in: .whitespaces)
            c.category = category.isEmpty ? nil : try CategoryPath.resolve(category, in: context, create: false)
            c.dueDay = hasDueDay ? dueDay : nil
            c.active = active
            try context.save()
            dismiss()
        } catch {
            context.rollback()
            self.error = error.localizedDescription
        }
    }
}
