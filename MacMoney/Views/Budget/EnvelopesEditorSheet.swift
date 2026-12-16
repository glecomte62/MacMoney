import SwiftData
import SwiftUI

/// Feuille « Modifier les enveloppes… » : plafonds, ordre, ajout, propositions sur 6 mois, réglages de la mise de côté.
struct EnvelopesEditorSheet: View {
    var proposeOnOpen = false
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Environment(\.theme) private var theme
    @Environment(DataCache.self) private var cache
    @Query(sort: \BudgetEnvelope.order) private var envelopes: [BudgetEnvelope]
    @Query(sort: [SortDescriptor(\Account.order), SortDescriptor(\Account.name)]) private var accounts: [Account]
    @State private var newCategory = ""
    @State private var newCap = ""
    @State private var caps: [UUID: String] = [:]
    @State private var suggestions: [Budget.Suggestion] = []
    @State private var chosen: Set<String> = []
    @State private var suggestedCaps: [String: String] = [:]
    @State private var showingSuggestions = false
    @State private var setup: BudgetSetup?
    @State private var error: String?

    var body: some View {
        let p = theme.palette
        VStack(alignment: .leading, spacing: 12) {
            ThemedTitle(text: showingSuggestions ? "Propositions (6 derniers mois)" : "Enveloppes")
            if showingSuggestions { suggestionList } else { envelopeList; addRow; settings }
            if let error { Text(error).foregroundStyle(p.debit.color).font(theme.font(11)) }
            HStack {
                if showingSuggestions {
                    Button("Retour") { showingSuggestions = false }.buttonStyle(ThemedButtonStyle())
                    Spacer()
                    Button("Ajouter les \(chosen.count) enveloppe(s)") { addChosen() }
                        .buttonStyle(ThemedButtonStyle(prominent: true)).disabled(chosen.isEmpty)
                } else {
                    Button("Proposer à partir des 6 derniers mois") { propose() }.buttonStyle(ThemedButtonStyle())
                    Spacer()
                    Button("Terminé") { commitCaps(); if error == nil { dismiss() } }
                        .buttonStyle(ThemedButtonStyle(prominent: true)).keyboardShortcut(.defaultAction)
                }
            }
        }
        .font(theme.bodyFont)
        .foregroundStyle(p.registerText.color)
        .padding(16)
        .frame(width: 720, height: 600, alignment: .topLeading)
        .themedSurface(.inspector)
        .onAppear {
            setup = try? BudgetStore.setup(context: context)
            if proposeOnOpen { propose() }
        }
    }

    private var envelopeList: some View {
        let p = theme.palette
        return List {
            ForEach(envelopes) { e in
                HStack {
                    if let c = e.category { CategoryIconView(category: c); Text(c.path) } else { Text("Catégorie supprimée") }
                    Spacer()
                    ThemedField(placeholder: "Plafond", text: Binding(
                        get: { caps[e.uid] ?? Money.format(e.monthlyCents) },
                        set: { caps[e.uid] = $0 }))
                        .frame(width: 100)
                        .onSubmit { commitCaps() }
                    Text("€ / mois").foregroundStyle(p.registerSecondaryText.color)
                    Button(role: .destructive) { run { try BudgetStore.remove(e, context: context) } } label: {
                        Image(systemName: "trash")
                    }
                    .buttonStyle(.borderless)
                }
            }
            .onMove { from, to in run { try BudgetStore.move(from: from, to: to, context: context) } }
        }
        .frame(minHeight: 240)
        .scrollContentBackground(.hidden)
        .background(p.paper.color)
    }

    private var addRow: some View {
        HStack {
            CategoryField(text: $newCategory)
            ThemedField(placeholder: "Plafond", text: $newCap).frame(width: 100)
            Button("Ajouter") { addOne() }.buttonStyle(ThemedButtonStyle())
                .disabled(newCategory.trimmingCharacters(in: .whitespaces).isEmpty || (Money.parse(newCap) ?? 0) <= 0)
        }
    }

    @ViewBuilder private var settings: some View {
        if let setup {
            let p = theme.palette
            VStack(alignment: .leading, spacing: 6) {
                Text("Mise de côté en fin de mois").fontWeight(.semibold)
                HStack {
                    Text("Depuis")
                    Picker("", selection: Binding(get: { setup.fromAccountKey ?? "" },
                                                  set: { setup.fromAccountKey = $0.isEmpty ? nil : $0; saveSetup() })) {
                        Text("—").tag("")
                        ForEach(accounts.filter { $0.kind != .loan && !$0.hidden }) { Text($0.name).tag($0.key) }
                    }
                    .labelsHidden().frame(width: 220)
                    Text("vers")
                    Picker("", selection: Binding(get: { setup.savingsAccountKey ?? "" },
                                                  set: { setup.savingsAccountKey = $0.isEmpty ? nil : $0; saveSetup() })) {
                        Text("— à choisir —").tag("")
                        ForEach(accounts.filter { $0.kind != .loan && !$0.hidden }) { Text($0.name).tag($0.key) }
                    }
                    .labelsHidden().frame(width: 220)
                }
                HStack {
                    Text("Budget suivi depuis")
                    Picker("", selection: Binding(get: { setup.startYear * 100 + setup.startMonth },
                                                  set: { setup.startYear = $0 / 100; setup.startMonth = $0 % 100; saveSetup() })) {
                        ForEach(ReportMonth(containing: Date()).lastMonths(24).reversed()) { Text($0.title).tag($0.id) }
                    }
                    .labelsHidden().frame(width: 180)
                    Text("(aucune mise de côté proposée avant ce mois)").foregroundStyle(p.registerSecondaryText.color)
                }
            }
        }
    }

    private var suggestionList: some View {
        let p = theme.palette
        return Group {
            if suggestions.isEmpty {
                Text("Aucune proposition : pas assez de dépenses régulières sur les 6 derniers mois (hors charges fixes, crédits, assurances, épargne, impôts et enveloppes existantes).")
                    .foregroundStyle(p.registerSecondaryText.color)
                Spacer()
            } else {
                List(suggestions) { s in
                    HStack {
                        Toggle("", isOn: Binding(get: { chosen.contains(s.id) },
                                                 set: { if $0 { chosen.insert(s.id) } else { chosen.remove(s.id) } }))
                            .toggleStyle(.checkbox).labelsHidden()
                        Text(s.id)
                        Spacer()
                        Text("moy. \(Money.format(s.averageCents, currency: true)) · \(s.months)/6 mois")
                            .foregroundStyle(p.registerSecondaryText.color)
                        ThemedField(placeholder: "Plafond", text: Binding(get: { suggestedCaps[s.id] ?? Money.format(s.capCents) },
                                                                         set: { suggestedCaps[s.id] = $0 }))
                            .frame(width: 100)
                    }
                }
                .scrollContentBackground(.hidden)
                .background(p.paper.color)
            }
        }
    }

    private func propose() {
        let entries = cache.value("budget.entries") { BudgetSource.entries(context: context) }
        suggestions = BudgetSource.suggestions(entries: entries, current: ReportMonth(containing: Date()), context: context)
        chosen = []
        suggestedCaps = [:]
        showingSuggestions = true
    }

    private func addChosen() {
        run {
            for s in suggestions where chosen.contains(s.id) {
                guard let c = try CategoryPath.resolve(s.id, in: context, create: false) else { continue }
                if envelopes.contains(where: { $0.category?.persistentModelID == c.persistentModelID }) { continue }
                try BudgetStore.add(category: c, capCents: Money.parse(suggestedCaps[s.id] ?? "") ?? s.capCents, context: context)
            }
            showingSuggestions = false
        }
        if error != nil { propose() }
    }

    private func addOne() {
        run {
            guard let c = try CategoryPath.resolve(newCategory, in: context, create: false) else {
                error = "Catégorie introuvable : choisissez-la dans la liste."
                return
            }
            try BudgetStore.add(category: c, capCents: Money.parse(newCap) ?? 0, context: context)
            newCategory = ""
            newCap = ""
        }
    }

    private func commitCaps() {
        run {
            var invalid: [UUID] = []
            for e in envelopes {
                guard let text = caps[e.uid] else { continue }
                guard let cents = Money.parse(text), cents > 0 else {
                    invalid.append(e.uid)
                    error = "Plafond illisible ou nul : \(e.category?.path ?? "catégorie supprimée")"
                    continue
                }
                if cents != e.monthlyCents { try BudgetStore.setCap(e, cents: cents, context: context) }
            }
            // Les textes invalides restent affichés pour être corrigés.
            caps = caps.filter { invalid.contains($0.key) }
        }
    }

    private func saveSetup() { run { try context.save() } }

    private func run(_ action: () throws -> Void) {
        error = nil
        do { try action() } catch { self.error = error.localizedDescription }
    }
}
