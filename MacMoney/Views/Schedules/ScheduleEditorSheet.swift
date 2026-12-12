import SwiftData
import SwiftUI

/// Création ou modification d'une échéance (une ventilation ; une échéance ventilée reprise d'iCompta garde ses
/// ventilations, seuls les autres champs sont modifiables).
struct ScheduleEditorSheet: View {
    var schedule: ScheduledTransaction?
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Environment(\.theme) private var theme
    @Query(sort: [SortDescriptor(\Account.order), SortDescriptor(\Account.name)]) private var accounts: [Account]

    @State private var accountKey = ""
    @State private var payee = ""
    @State private var category = ""
    @State private var debit = ""
    @State private var credit = ""
    @State private var memo = ""
    @State private var first = Day.normalize(Date())
    @State private var once = false
    @State private var every = 1
    @State private var unit = RecurrenceUnit.month
    @State private var limited = false
    @State private var count = 12
    @State private var error: String?
    @State private var loaded = false

    private var account: Account? { accounts.first { $0.key == accountKey } }
    private var isSplit: Bool { (schedule?.splits.count ?? 0) > 1 }

    var body: some View {
        let p = theme.palette
        VStack(alignment: .leading, spacing: 14) {
            ThemedTitle(text: schedule == nil ? "Nouvelle échéance" : "Modifier l'échéance")
            Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 10) {
                GridRow {
                    Text("Compte")
                    Picker("", selection: $accountKey) {
                        ForEach(accounts.filter { !$0.hidden || $0.key == accountKey }) { Text($0.name).tag($0.key) }
                    }
                    .labelsHidden().fixedSize()
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                GridRow { Text("Bénéficiaire"); PayeeField(text: $payee, onChoose: { p in if category.isEmpty, let c = p.lastCategory { category = c.path } }) }
                if isSplit {
                    GridRow {
                        Text("Montant")
                        Text("\(Money.format(schedule?.amountCents ?? 0, currency: true)) — échéance ventilée (\(schedule?.splits.count ?? 0) lignes), reprise telle quelle")
                            .foregroundStyle(p.registerSecondaryText.color)
                    }
                } else {
                    GridRow { Text("Catégorie"); CategoryField(text: $category, excluding: account) }
                    GridRow {
                        Text("Débit")
                        HStack(spacing: 10) {
                            ThemedField(placeholder: "0,00", text: $debit, alignment: .trailing).frame(width: 120)
                            Text("Crédit")
                            ThemedField(placeholder: "0,00", text: $credit, alignment: .trailing).frame(width: 120)
                        }
                    }
                }
                GridRow { Text("Mémo"); ThemedField(placeholder: "", text: $memo) }
                GridRow {
                    Text(once ? "Date" : "Première date")
                    DatePicker("", selection: $first, displayedComponents: .date).labelsHidden().fixedSize()
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                GridRow {
                    Text("Répétition")
                    HStack(spacing: 8) {
                        Toggle("Une seule fois", isOn: $once).toggleStyle(.checkbox)
                        if !once {
                            Text("tous les")
                            Stepper(value: $every, in: 1...99) { Text("\(every)").monospacedDigit().frame(width: 24) }
                            Picker("", selection: $unit) {
                                ForEach(RecurrenceUnit.allCases) { Text($0.noun(plural: every > 1)).tag($0) }
                            }
                            .labelsHidden().frame(width: 110)
                        }
                    }
                }
                if !once {
                    GridRow {
                        Text("Fin")
                        HStack(spacing: 8) {
                            Toggle("Après", isOn: $limited).toggleStyle(.checkbox)
                            if limited {
                                Stepper(value: $count, in: 1...999) { Text("\(count)").monospacedDigit().frame(width: 34) }
                                Text("occurrences au total")
                            } else {
                                Text("sans fin").foregroundStyle(p.registerSecondaryText.color)
                            }
                        }
                    }
                }
            }
            .font(theme.font(12)).foregroundStyle(p.registerText.color)
            Text(preview).font(theme.font(11)).foregroundStyle(p.registerSecondaryText.color)
            if let error { Text(error).font(theme.font(11)).foregroundStyle(p.debit.color) }
            HStack {
                Spacer()
                Button("Annuler") { dismiss() }.buttonStyle(ThemedButtonStyle(prominent: false)).keyboardShortcut(.cancelAction)
                Button(schedule == nil ? "Créer" : "Enregistrer", action: save)
                    .buttonStyle(ThemedButtonStyle(prominent: true)).keyboardShortcut(.defaultAction)
                    .disabled(account == nil)
            }
        }
        .padding(20)
        .frame(width: 620)
        .themedSurface(.inspector)
        .onAppear(perform: load)
    }

    private var recurrence: Recurrence {
        Recurrence(first: first, unit: unit, every: once ? 0 : every, count: once ? nil : (limited ? count : nil))
    }

    private var preview: String {
        let r = recurrence
        let dates = (0..<(r.isOnce ? 1 : 3)).filter { !r.isFinished(next: $0) }.map { Day.format(r.date(at: $0)) }
        return "\(r.label) : \(dates.joined(separator: ", "))\(r.isOnce || (r.total ?? 99) <= 3 ? "" : "…")"
    }

    private func load() {
        guard !loaded else { return }
        loaded = true
        guard let s = schedule else {
            accountKey = accounts.first { !$0.hidden }?.key ?? ""
            return
        }
        accountKey = s.account?.key ?? ""
        payee = s.payee
        memo = s.memo
        first = s.firstDate
        once = s.every <= 0
        every = max(1, s.every)
        unit = s.unit
        limited = s.count != nil
        count = s.count ?? 12
        if let part = s.orderedSplits.first, s.splits.count == 1 {
            category = part.transferAccount.map { "[\($0.name)]" } ?? part.category?.path ?? ""
            let text = Money.format(abs(part.amountCents))
            if part.amountCents < 0 { debit = text } else { credit = text }
        }
    }

    private func save() {
        guard let account else { return }
        do {
            var parts: [TransactionStore.GeneratedPart] = []
            if !isSplit {
                let entry = RegisterEntry(date: first, number: "", payee: payee, category: category, memo: memo, debit: debit, credit: credit)
                let draft = try entry.draft(account: account, context: context)
                var cat = draft.splits[0].category
                if let path = draft.pendingCategoryPath { cat = try CategoryPath.resolve(path, in: context, create: true) }
                parts = [(draft.splits[0].amountCents, cat, draft.transferAccount, "")]
            }
            let s = schedule ?? {
                let n = ScheduledTransaction(account: account, payee: payee, firstDate: first)
                context.insert(n)
                return n
            }()
            let restart = schedule == nil || recurrence != s.recurrence || account.persistentModelID != s.account?.persistentModelID
            s.account = account
            s.payee = payee.trimmingCharacters(in: .whitespaces)
            s.memo = memo
            s.firstDate = Day.normalize(first)
            s.every = once ? 0 : every
            s.unit = unit
            s.count = once ? nil : (limited ? count : nil)
            if !isSplit { s.setSplits(parts) }
            try context.save()
            if restart { try ScheduleEngine.restart(s, context: context) } else { try ScheduleEngine.regenerate(s, context: context) }
            dismiss()
        } catch {
            context.rollback()
            self.error = error.localizedDescription
        }
    }
}
