import SwiftData
import SwiftUI

struct SplitEditorSheet: View {
    var transaction: Transaction
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Environment(\.theme) private var theme
    @Query(sort: \Category.name) private var categories: [Category]
    @State private var draft: TransactionDraft?
    @State private var amountTexts: [UUID: String] = [:]
    @State private var unlocked = false
    @State private var wasReconciled = false
    @State private var peerBlocked = false
    @State private var confirmDelete = false
    @State private var error: String?

    var body: some View {
        let p = theme.palette
        VStack(alignment: .leading, spacing: 10) {
            ThemedTitle(text: "Ventilations de l'opération")
            if let binding = Binding($draft) {
                if wasReconciled || peerBlocked {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(wasReconciled
                             ? "Cette opération est rapprochée : la modifier peut fausser le rapprochement."
                             : "L'autre côté de ce virement est rapproché : le modifier peut fausser son rapprochement.")
                            .foregroundStyle(p.debit.color)
                        Toggle("Modifier quand même", isOn: $unlocked)
                    }
                }
                Text("\(binding.wrappedValue.payee) — \(Day.format(binding.wrappedValue.date))").foregroundStyle(p.registerSecondaryText.color)
                if let other = binding.wrappedValue.transferAccount {
                    Text("Virement avec « \(other.name) » — montant (négatif = sortie) :")
                    ThemedField(placeholder: "Montant", text: amountBinding(binding.wrappedValue.splits[0].id), alignment: .trailing)
                        .frame(width: 140).disabled(locked)
                } else {
                    Text("Montant négatif = dépense").font(theme.font(11)).foregroundStyle(p.registerSecondaryText.color)
                    VStack(spacing: 4) {
                        ForEach(binding.splits) { $part in
                            HStack {
                                Picker("", selection: Binding(
                                    get: { part.category },
                                    set: { part.category = $0; if $0 != nil { part.transferAccount = nil } })) {
                                    Text("— Aucune —").tag(Category?.none)
                                    ForEach(sortedCategories) { c in CategoryMenuLabel(title: c.path, category: c).tag(Optional(c)) }
                                }
                                .labelsHidden().frame(width: 240)
                                ThemedField(placeholder: "Mémo", text: $part.memo)
                                ThemedField(placeholder: "Montant", text: amountBinding(part.id), alignment: .trailing).frame(width: 100)
                                Button("−") { removeSplit(part.id) }.buttonStyle(ThemedButtonStyle())
                                    .disabled(binding.wrappedValue.splits.count == 1)
                            }
                        }
                    }
                    .padding(8).background(PaperBackground()).disabled(locked)
                    HStack {
                        Button("Ajouter une ligne") { addSplit() }.buttonStyle(ThemedButtonStyle()).disabled(locked)
                        Spacer()
                        Text("Total : \(Money.format(totalCents, currency: true))").font(theme.font(12, weight: .semibold))
                    }
                }
            }
            if let error { Text(error).foregroundStyle(p.debit.color) }
            HStack {
                Button("Supprimer l'opération", role: .destructive) { confirmDelete = true }
                    .buttonStyle(ThemedButtonStyle()).disabled(locked)
                Spacer()
                Button("Annuler") { dismiss() }.buttonStyle(ThemedButtonStyle()).keyboardShortcut(.cancelAction)
                Button("OK", action: save).buttonStyle(ThemedButtonStyle(prominent: true)).keyboardShortcut(.defaultAction)
            }
        }
        .font(theme.bodyFont)
        .foregroundStyle(p.registerText.color)
        .padding(16)
        .frame(width: 640)
        .themedSurface(.inspector)
        .confirmationDialog("Supprimer cette opération ?", isPresented: $confirmDelete) {
            Button("Supprimer", role: .destructive) {
                do { try TransactionStore.delete(transaction, context: context, allowReconciledPeer: unlocked); dismiss() }
                catch { handle(error) }
            }
            Button("Annuler", role: .cancel) {}
        } message: { Text("Cette action est définitive.") }
        .onAppear {
            let d = TransactionStore.draft(from: transaction, context: context)
            draft = d
            amountTexts = Dictionary(uniqueKeysWithValues: d.splits.map { ($0.id, Money.format($0.amountCents)) })
            wasReconciled = d.status == .reconciled
        }
    }

    private var locked: Bool { wasReconciled && !unlocked }
    private var sortedCategories: [Category] { categories.sorted { $0.path < $1.path } }
    private var totalCents: Int { (draft?.splits ?? []).compactMap { Money.parse(amountTexts[$0.id] ?? "") }.reduce(0, +) }

    private func amountBinding(_ id: UUID) -> Binding<String> {
        Binding(get: { amountTexts[id] ?? "" }, set: { amountTexts[id] = $0 })
    }

    private func addSplit() {
        let part = TransactionDraft.Part(amountCents: 0, category: nil, memo: "")
        draft?.splits.append(part)
        amountTexts[part.id] = ""
    }

    private func removeSplit(_ id: UUID) {
        guard var d = draft, d.splits.count > 1 else { return }
        d.splits.removeAll { $0.id == id }
        amountTexts[id] = nil
        draft = d
    }

    private func save() {
        guard var d = draft else { return }
        var parts: [TransactionDraft.Part] = []
        for (i, part) in d.splits.enumerated() {
            guard let cents = Money.parse(amountTexts[part.id] ?? "") else { error = "Montant illisible à la ligne \(i + 1)."; return }
            if cents == 0 { error = "Montant nul à la ligne \(i + 1)."; return }
            parts.append(.init(amountCents: cents, category: part.category, memo: part.memo,
                               transferAccount: part.category == nil ? part.transferAccount : nil))
        }
        d.splits = parts
        do { try TransactionStore.update(transaction, with: d, context: context, allowReconciledPeer: unlocked); dismiss() }
        catch { handle(error) }
    }

    private func handle(_ error: Error) {
        if let e = error as? TransactionStore.StoreError, e == .peerReconciled { peerBlocked = true }
        self.error = error.localizedDescription
    }
}
