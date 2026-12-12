import SwiftData
import SwiftUI

/// Fiche du bas : modifie l'opération sélectionnée ou, sans sélection, saisit une nouvelle opération.
/// Enregistrement par Entrée / « Enregistrer », et automatiquement quand on passe à une autre opération.
struct TransactionInspector: View {
    var account: Account
    var transaction: Transaction?
    /// Révision du registre : une opération modifiée ailleurs (pointage) est relue si la fiche n'a pas de changement en cours.
    var revision: Int
    var onSaved: (UUID) -> Void
    var onEditSplits: (Transaction) -> Void
    @Environment(\.modelContext) private var context
    @Environment(\.theme) private var theme
    @State private var entry = RegisterEntry.empty()
    @State private var original: RegisterEntry?
    @State private var loaded: Transaction?
    @State private var complex = false
    @State private var wasReconciled = false
    @State private var unlocked = false
    @State private var error: String?
    @FocusState private var focus: Field?

    enum Field: Hashable { case debit }

    private var locked: Bool { wasReconciled && !unlocked }
    private var dirty: Bool { loaded != nil && original != nil && original != entry }

    var body: some View {
        let p = theme.palette
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(title).font(theme.font(14, weight: .semibold, title: true)).foregroundStyle(p.registerText.color)
                if dirty { Text("modifiée").font(theme.font(11)).foregroundStyle(p.registerSecondaryText.color) }
                Spacer()
                if wasReconciled {
                    Toggle("Modifier quand même", isOn: $unlocked).font(theme.font(11))
                        .help("Cette opération est rapprochée : la modifier peut fausser le rapprochement.")
                }
            }
            if complex, let t = loaded { splitSummary(t) } else { form }
            if let error { Text(error).font(theme.font(11)).foregroundStyle(p.debit.color) }
        }
        .padding(10)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .themedSurface(.inspector)
        .onAppear { load(transaction) }
        .onChange(of: transaction?.uid) { _, _ in
            let failure = (dirty ? loaded : nil).flatMap { persist(into: $0) }
            load(transaction)
            error = failure
        }
        .onChange(of: revision) { if !dirty { load(transaction) } }
    }

    private var title: String {
        guard let t = loaded else { return "Nouvelle opération" }
        return "Opération du \(Day.format(t.date))"
    }

    private var form: some View {
        let p = theme.palette
        return Grid(alignment: .leading, horizontalSpacing: 8, verticalSpacing: 6) {
            GridRow {
                label("Date")
                DatePicker("", selection: $entry.date, displayedComponents: .date).labelsHidden().datePickerStyle(.field)
                label("Valeur")
                Text(loaded?.valueDate.map(Day.format) ?? "—").foregroundStyle(p.registerSecondaryText.color)
                label("N°")
                ThemedField(placeholder: "", text: $entry.number).frame(width: 90)
                label("Statut")
                Picker("", selection: $entry.status) {
                    Text("Non pointée").tag(TransactionStatus.none)
                    Text("Pointée").tag(TransactionStatus.cleared)
                    if wasReconciled { Text("Rapprochée").tag(TransactionStatus.reconciled) }
                }
                .labelsHidden().fixedSize()
            }
            GridRow {
                label("Bénéficiaire")
                PayeeField(text: $entry.payee) { payee in
                    if entry.category.isEmpty, let c = payee.lastCategory { entry.category = c.path }
                    focus = .debit
                }
                .gridCellColumns(3)
                label("Catégorie")
                CategoryField(text: $entry.category, excluding: account).gridCellColumns(3)
            }
            GridRow {
                label("Débit")
                ThemedField(placeholder: "0,00", text: $entry.debit, alignment: .trailing).frame(width: 110)
                    .focused($focus, equals: .debit)
                label("Crédit")
                ThemedField(placeholder: "0,00", text: $entry.credit, alignment: .trailing).frame(width: 110)
                label("Mémo")
                ThemedField(placeholder: "", text: $entry.memo).gridCellColumns(3)
            }
            GridRow {
                Color.clear.gridCellUnsizedAxes([.horizontal, .vertical])
                HStack {
                    if let t = loaded {
                        Button("Ventiler…") { onEditSplits(t) }.buttonStyle(ThemedButtonStyle())
                    }
                    Spacer()
                    if dirty { Button("Annuler les modifications") { load(loaded) }.buttonStyle(ThemedButtonStyle()) }
                    Button("Enregistrer", action: save)
                        .buttonStyle(ThemedButtonStyle(prominent: true))
                        .keyboardShortcut(.defaultAction)
                }
                .gridCellColumns(7)
            }
        }
        .font(theme.bodyFont)
        .disabled(locked)
    }

    private func label(_ s: String) -> some View {
        Text(s).font(theme.font(11)).foregroundStyle(theme.palette.registerSecondaryText.color)
    }

    private func splitSummary(_ t: Transaction) -> some View {
        let p = theme.palette
        return VStack(alignment: .leading, spacing: 4) {
            Text("\(t.payee) — opération ventilée").foregroundStyle(p.registerText.color)
            ForEach(t.orderedSplits, id: \.persistentModelID) { s in
                HStack {
                    Text(s.category?.path ?? s.transferAccount.map { "[\($0.name)]" } ?? "— Sans catégorie —")
                    Text(s.memo).foregroundStyle(p.registerSecondaryText.color)
                    Spacer()
                    Text(Money.format(s.amountCents)).monospacedDigit()
                        .foregroundStyle((s.amountCents < 0 ? p.debit : p.credit).color)
                }
                .frame(maxWidth: 520)
            }
            Button("Modifier les ventilations…") { onEditSplits(t) }.buttonStyle(ThemedButtonStyle())
        }
        .font(theme.bodyFont)
    }

    private func load(_ t: Transaction?) {
        error = nil
        unlocked = false
        loaded = t
        guard let t else {
            entry = RegisterEntry.empty(date: entry.date)
            original = nil
            complex = false
            wasReconciled = false
            return
        }
        wasReconciled = t.status == .reconciled
        if let e = RegisterEntry.from(t, context: context) {
            entry = e
            original = e
            complex = false
        } else {
            original = nil
            complex = true
        }
    }

    /// Enregistre les changements en cours dans `t` (opération que l'on quitte). Renvoie le message d'erreur éventuel (changements perdus).
    private func persist(into t: Transaction) -> String? {
        do {
            let draft = try entry.draft(account: account, context: context)
            try TransactionStore.update(t, with: draft, context: context, allowReconciledPeer: unlocked)
            onSaved(t.uid)
            return nil
        } catch {
            return "Modifications de « \(t.payee) » non enregistrées : \(error.localizedDescription)"
        }
    }

    private func save() {
        do {
            let draft = try entry.draft(account: account, context: context)
            if let t = loaded {
                try TransactionStore.update(t, with: draft, context: context, allowReconciledPeer: unlocked)
                original = entry
                error = nil
                onSaved(t.uid)
            } else {
                let t = try TransactionStore.create(draft, in: account, context: context)
                entry = RegisterEntry.empty(date: entry.date)
                error = nil
                onSaved(t.uid)
            }
        } catch {
            self.error = error.localizedDescription
        }
    }
}
