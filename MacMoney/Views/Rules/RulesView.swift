import SwiftData
import SwiftUI

/// Règles d'import : renommer le bénéficiaire et proposer une catégorie selon le libellé.
struct RulesView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.theme) private var theme
    @Query(sort: \ImportRule.order) private var rules: [ImportRule]
    @State private var editing: ImportRule?
    @State private var creating = false
    @State private var error: String?

    var body: some View {
        let p = theme.palette
        VStack(alignment: .leading, spacing: 12) {
            ThemedTitle(text: "Règles d'import")
            Text("À l'import d'un relevé, la première règle active dont le motif apparaît dans le libellé ou la communication renomme le bénéficiaire et propose la catégorie. Sans règle, la dernière catégorie du bénéficiaire est proposée.")
                .foregroundStyle(p.registerSecondaryText.color)
            if rules.isEmpty {
                EmptyStateView(title: "Aucune règle", message: "« Nouvelle règle… », ou clic droit sur une ligne « À valider ».", value: 50)
                    .frame(minHeight: 260)
            } else {
                ScrollView {
                    VStack(spacing: 0) {
                        ForEach(Array(rules.enumerated()), id: \.element.persistentModelID) { i, rule in
                            row(rule, index: i).background((i % 2 == 0 ? p.paperAlt : p.paper).color)
                        }
                    }
                }
                .background(PaperBackground())
                .frame(maxWidth: 820)
            }
            HStack {
                Button("Nouvelle règle…") { creating = true }.buttonStyle(ThemedButtonStyle(prominent: true))
                if let error { Text(error).foregroundStyle(p.debit.color) }
            }
            Spacer()
        }
        .font(theme.bodyFont)
        .foregroundStyle(p.registerText.color)
        .padding(20)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .themedSurface(.window)
        .navigationTitle("Règles")
        .sheet(item: $editing) { RuleEditorSheet(rule: $0) }
        .sheet(isPresented: $creating) { RuleEditorSheet(rule: nil) }
    }

    private func row(_ rule: ImportRule, index: Int) -> some View {
        let p = theme.palette
        return HStack(spacing: 10) {
            Toggle("", isOn: Binding(get: { rule.enabled }, set: { rule.enabled = $0; save() })).labelsHidden()
            Text("« \(rule.pattern) »").fontWeight(.semibold).frame(width: 200, alignment: .leading).lineLimit(1)
            Image(systemName: "arrow.right").foregroundStyle(p.registerSecondaryText.color)
            Text(rule.renameTo.isEmpty ? "(bénéficiaire inchangé)" : rule.renameTo).lineLimit(1)
                .foregroundStyle((rule.renameTo.isEmpty ? p.registerSecondaryText : p.registerText).color)
                .frame(width: 200, alignment: .leading)
            Text(rule.categoryText.isEmpty ? "—" : rule.categoryText).lineLimit(1).frame(maxWidth: .infinity, alignment: .leading)
            Button { move(index, by: -1) } label: { Image(systemName: "chevron.up") }.buttonStyle(.borderless).disabled(index == 0)
                .accessibilityLabel("Monter")
            Button { move(index, by: 1) } label: { Image(systemName: "chevron.down") }.buttonStyle(.borderless)
                .disabled(index == rules.count - 1).accessibilityLabel("Descendre")
            Button("Modifier…") { editing = rule }.buttonStyle(ThemedButtonStyle())
        }
        .opacity(rule.enabled ? 1 : 0.55)
        .padding(.horizontal, 10).padding(.vertical, 5 + theme.rowPadding)
    }

    private func move(_ index: Int, by delta: Int) {
        var list = rules
        let target = index + delta
        guard list.indices.contains(index), list.indices.contains(target) else { return }
        list.swapAt(index, target)
        for (i, r) in list.enumerated() { r.order = i }
        save()
    }

    private func save() {
        do { try context.save() } catch { context.rollback(); self.error = error.localizedDescription }
    }
}

/// Création ou modification d'une règle ; à l'enregistrement, elle s'applique aux lignes en attente.
struct RuleEditorSheet: View {
    struct Prefill { var pattern: String; var renameTo: String; var categoryText: String }

    var rule: ImportRule?
    var prefill: Prefill? = nil
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Environment(\.theme) private var theme
    @State private var pattern = ""
    @State private var renameTo = ""
    @State private var category = ""
    @State private var error: String?
    @State private var confirmDelete = false

    var body: some View {
        let p = theme.palette
        VStack(alignment: .leading, spacing: 10) {
            ThemedTitle(text: rule == nil ? "Nouvelle règle" : "Modifier la règle")
            Grid(alignment: .leading, horizontalSpacing: 10, verticalSpacing: 8) {
                GridRow { Text("Si le libellé contient"); ThemedField(placeholder: "ex. delhaize", text: $pattern) }
                GridRow { Text("Renommer en"); ThemedField(placeholder: "(laisser vide pour garder le libellé)", text: $renameTo) }
                GridRow { Text("Catégorie"); CategoryField(text: $category, excluding: nil) }
            }
            Text("Sans tenir compte des majuscules ni des accents.").font(theme.font(11)).foregroundStyle(p.registerSecondaryText.color)
            if let error { Text(error).foregroundStyle(p.debit.color) }
            HStack {
                if rule != nil {
                    Button("Supprimer…") { confirmDelete = true }.buttonStyle(ThemedButtonStyle())
                }
                Spacer()
                Button("Annuler") { dismiss() }.keyboardShortcut(.cancelAction).buttonStyle(ThemedButtonStyle())
                Button("Enregistrer", action: save).keyboardShortcut(.defaultAction).buttonStyle(ThemedButtonStyle(prominent: true))
                    .disabled(pattern.trimmingCharacters(in: .whitespaces).isEmpty)
            }
        }
        .font(theme.bodyFont)
        .foregroundStyle(p.registerText.color)
        .padding(16).frame(width: 500)
        .themedSurface(.inspector)
        .onAppear {
            pattern = rule?.pattern ?? prefill?.pattern ?? ""
            renameTo = rule?.renameTo ?? prefill?.renameTo ?? ""
            category = rule?.categoryText ?? prefill?.categoryText ?? ""
        }
        .confirmationDialog("Supprimer cette règle ?", isPresented: $confirmDelete) {
            Button("Supprimer", role: .destructive, action: delete)
        }
    }

    private func save() {
        let target: ImportRule
        if let rule {
            target = rule
        } else {
            let last = (try? context.fetch(FetchDescriptor<ImportRule>()))?.map(\.order).max() ?? -1
            target = ImportRule(pattern: "", order: last + 1)
            context.insert(target)
        }
        target.pattern = pattern.trimmingCharacters(in: .whitespaces)
        target.renameTo = renameTo.trimmingCharacters(in: .whitespaces)
        target.categoryText = category.trimmingCharacters(in: .whitespaces)
        do {
            try ImportInbox.apply(target, context: context)
            dismiss()
        } catch {
            context.rollback()
            self.error = "Règle non enregistrée : \(error.localizedDescription)"
        }
    }

    private func delete() {
        guard let rule else { return }
        context.delete(rule)
        do { try context.save(); dismiss() } catch { context.rollback(); self.error = error.localizedDescription }
    }
}
