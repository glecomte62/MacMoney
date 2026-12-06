import SwiftData
import SwiftUI

struct TransactionEditor: View {
    var transaction: Transaction
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \Category.name) private var categories: [Category]
    @State private var draft: TransactionDraft?
    @State private var amountTexts: [String] = []
    @State private var error: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Modifier l'opération").font(Win95.fontBold)
            if let binding = Binding($draft) {
                Grid(alignment: .leading, horizontalSpacing: 8, verticalSpacing: 6) {
                    GridRow { Text("Date"); DatePicker("", selection: binding.date, displayedComponents: .date).labelsHidden() }
                    GridRow { Text("Bénéficiaire"); Win95Field(placeholder: "", text: binding.payee) }
                    GridRow { Text("N°"); Win95Field(placeholder: "", text: binding.number) }
                    GridRow { Text("Mémo"); Win95Field(placeholder: "", text: binding.memo) }
                    GridRow {
                        Text("Statut")
                        Picker("", selection: binding.status) {
                            Text("Non pointée").tag(TransactionStatus.none)
                            Text("Pointée").tag(TransactionStatus.cleared)
                            Text("Rapprochée").tag(TransactionStatus.reconciled)
                        }.labelsHidden().fixedSize()
                    }
                }
                if let other = binding.wrappedValue.transferAccount {
                    Text("Virement avec « \(other.name) » — montant (négatif = sortie) :")
                    Win95Field(placeholder: "Montant", text: amountBinding(0), alignment: .trailing).frame(width: 140)
                } else {
                    Text("Ventilations (montant négatif = dépense)").font(Win95.fontBold)
                    Win95Panel(style: .sunken) {
                        VStack(spacing: 2) {
                            ForEach(binding.splits.indices, id: \.self) { i in
                                HStack {
                                    Picker("", selection: binding.splits[i].category) {
                                        Text("— Aucune —").tag(Category?.none)
                                        ForEach(categories.sorted { $0.path < $1.path }) { c in Text(c.path).tag(Optional(c)) }
                                    }.labelsHidden().frame(width: 240)
                                    Win95Field(placeholder: "Mémo", text: binding.splits[i].memo)
                                    Win95Field(placeholder: "Montant", text: amountBinding(i), alignment: .trailing).frame(width: 100)
                                    Button("−") { removeSplit(i) }.buttonStyle(Win95ButtonStyle()).disabled(binding.wrappedValue.splits.count == 1)
                                }
                            }
                        }.padding(4)
                    }
                    HStack {
                        Button("Ajouter une ligne") { addSplit() }.buttonStyle(Win95ButtonStyle())
                        Spacer()
                        Text("Total : \(Money.format(totalCents, currency: true))").font(Win95.fontBold)
                    }
                }
            }
            if let error { Text(error).foregroundStyle(Win95.debit) }
            HStack {
                Button("Supprimer", role: .destructive) {
                    do { try TransactionStore.delete(transaction, context: context); dismiss() }
                    catch { self.error = error.localizedDescription }
                }.buttonStyle(Win95ButtonStyle())
                Spacer()
                Button("Annuler") { dismiss() }.buttonStyle(Win95ButtonStyle()).keyboardShortcut(.cancelAction)
                Button("OK", action: save).buttonStyle(Win95ButtonStyle()).keyboardShortcut(.defaultAction)
            }
        }
        .font(Win95.font)
        .padding(14)
        .frame(width: 620)
        .background(Win95.face)
        .onAppear {
            let d = TransactionStore.draft(from: transaction, context: context)
            draft = d
            amountTexts = d.splits.map { Money.format($0.amountCents) }
        }
    }

    private var totalCents: Int { amountTexts.compactMap(Money.parse).reduce(0, +) }

    private func amountBinding(_ i: Int) -> Binding<String> {
        Binding(get: { i < amountTexts.count ? amountTexts[i] : "" },
                set: { if i < amountTexts.count { amountTexts[i] = $0 } })
    }

    private func addSplit() {
        draft?.splits.append(.init(amountCents: 0, category: nil, memo: ""))
        amountTexts.append("")
    }

    private func removeSplit(_ i: Int) {
        guard var d = draft, d.splits.count > 1, i < d.splits.count else { return }
        d.splits.remove(at: i)
        amountTexts.remove(at: i)
        draft = d
    }

    private func save() {
        guard var d = draft else { return }
        var parts: [TransactionDraft.Part] = []
        for (i, part) in d.splits.enumerated() {
            guard let cents = Money.parse(amountTexts[i]) else { error = "Montant illisible à la ligne \(i + 1)."; return }
            parts.append(.init(amountCents: cents, category: part.category, memo: part.memo))
        }
        d.splits = parts
        do { try TransactionStore.update(transaction, with: d, context: context); dismiss() }
        catch { self.error = error.localizedDescription }
    }
}
