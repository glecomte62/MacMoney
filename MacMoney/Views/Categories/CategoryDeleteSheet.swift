import SwiftData
import SwiftUI

/// Suppression d'une catégorie : nombre d'opérations concernées, catégorie de remplacement.
struct CategoryDeleteSheet: View {
    var category: Category
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Environment(\.theme) private var theme
    @Query(sort: \Category.name) private var categories: [Category]
    @State private var replacement: Category?
    @State private var count = 0
    @State private var error: String?

    private var choices: [Category] {
        categories.filter { $0.persistentModelID != category.persistentModelID }.sorted { $0.path < $1.path }
    }

    var body: some View {
        let p = theme.palette
        VStack(alignment: .leading, spacing: 10) {
            ThemedTitle(text: "Supprimer « \(category.name) » ?")
            Text(count == 0 ? "Aucune opération n'utilise cette catégorie."
                 : "\(count) opération\(count > 1 ? "s utilisent" : " utilise") cette catégorie.")
            if count > 0 {
                Picker("Les reporter sur", selection: $replacement) {
                    Text("— Aucune catégorie —").tag(Category?.none)
                    ForEach(choices) { c in Label(c.path, systemImage: c.displaySymbol).tag(Optional(c)) }
                }
            }
            if !category.children.isEmpty {
                Text("Ses sous-catégories remontent d'un niveau.").foregroundStyle(p.registerSecondaryText.color)
            }
            Text("Une sauvegarde est faite avant la suppression.").foregroundStyle(p.registerSecondaryText.color)
            if let error { Text(error).foregroundStyle(p.debit.color) }
            HStack {
                Spacer()
                Button("Annuler") { dismiss() }.keyboardShortcut(.cancelAction).buttonStyle(ThemedButtonStyle())
                // Action destructrice : jamais mise en avant.
                Button("Supprimer", role: .destructive, action: delete).buttonStyle(ThemedButtonStyle())
            }
        }
        .font(theme.bodyFont)
        .foregroundStyle(p.registerText.color)
        .padding(16).frame(width: 480)
        .themedSurface(.inspector)
        .onAppear { count = CategoryStore.usageCount(category, context: context) }
    }

    private func delete() {
        // Sauvegarde d'abord : sans elle, pas de suppression.
        if let store = context.container.configurations.first?.url, FileManager.default.fileExists(atPath: store.path) {
            do { try Backup.run(storeURL: store, reason: "avant-suppression-categorie") }
            catch { self.error = "Catégorie non supprimée : \(error.localizedDescription)"; return }
        }
        do {
            try CategoryStore.delete(category, replacement: replacement, context: context)
            // L'annulation viserait une catégorie disparue.
            context.undoManager?.removeAllActions()
            dismiss()
        } catch {
            self.error = error.localizedDescription
        }
    }
}
