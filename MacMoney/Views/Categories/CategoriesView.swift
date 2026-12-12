import SwiftData
import SwiftUI

/// Écran Catégories : arbre avec icônes, glisser-déposer pour ranger, menus pour créer, modifier, supprimer.
struct CategoriesView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.theme) private var theme
    @Query private var categories: [Category]
    @State private var collapsed: Set<PersistentIdentifier> = []
    @State private var counts: [PersistentIdentifier: Int] = [:]
    @State private var selection: PersistentIdentifier?
    @State private var editing: EditRequest?
    @State private var deleting: Category?
    @State private var error: String?
    @State private var info: String?

    /// Fichier iCompta habituel s'il existe, sinon choisi par l'utilisateur ; sauvegarde puis fusion.
    private func importFromICompta() {
        var source = IComptaCategoryImport.defaultSource
        if !FileManager.default.fileExists(atPath: source.path) {
            let panel = NSOpenPanel()
            panel.message = "Choisissez le fichier iCompta (.cdb)"
            panel.allowedContentTypes = [.init(filenameExtension: "cdb") ?? .data]
            guard panel.runModal() == .OK, let url = panel.url else { return }
            source = url
        }
        do {
            try context.save()
            try ImportInbox.backup(context: context, reason: "avant-import-categories-icompta")
            info = IComptaCategoryImport.message(try IComptaCategoryImport.merge(source: source, context: context))
            refresh()
        } catch {
            self.error = "Catégories non reprises : \(error.localizedDescription)"
        }
    }

    struct EditRequest: Identifiable {
        var category: Category?
        var parent: Category?
        let id = UUID()
    }

    var body: some View {
        let p = theme.palette
        VStack(spacing: 0) {
            HStack {
                ThemedTitle(text: "Catégories")
                Spacer()
                Button("Reprendre les catégories d'iCompta…", action: importFromICompta)
                    .buttonStyle(ThemedButtonStyle(prominent: categories.count < 5))
                    .help("Ajoute les catégories d'iCompta qui manquent (hiérarchie, type, couleur), sans toucher aux comptes ni aux opérations.")
                Button("Nouvelle catégorie…") { editing = EditRequest(category: nil, parent: nil) }
                    .buttonStyle(ThemedButtonStyle(prominent: categories.count >= 5))
            }
            .padding(12)
            rootDropZone
            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(CategoryTree.rows(categories, collapsed: collapsed)) { row in rowView(row) }
                }
            }
            ThemedStatusBar(cells: ["\(categories.count) catégories",
                                    "Glisser une catégorie sur une autre pour l'y ranger"])
        }
        .foregroundStyle(p.registerText.color)
        .background(PaperBackground())
        .onAppear { counts = CategoryStore.usageCounts(context: context) }
        .sheet(item: $editing, onDismiss: refresh) { r in CategoryEditorSheet(category: r.category, parent: r.parent) }
        .sheet(item: $deleting, onDismiss: refresh) { CategoryDeleteSheet(category: $0) }
        .alert("Catégories d'iCompta", isPresented: Binding(get: { info != nil }, set: { if !$0 { info = nil } })) {
            Button("OK") {}
        } message: { Text(info ?? "") }
        .alert("Erreur", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
            Button("OK") {}
        } message: { Text(error ?? "") }
    }

    /// Zone de dépôt « premier niveau ».
    private var rootDropZone: some View {
        Text("Déposer ici pour ranger au premier niveau")
            .font(theme.font(11))
            .foregroundStyle(theme.palette.registerSecondaryText.color)
            .frame(maxWidth: .infinity).padding(.vertical, 4)
            .background(theme.palette.paperAlt.color)
            .dropDestination(for: String.self) { tokens, _ in drop(tokens, into: nil) }
    }

    private func rowView(_ row: CategoryTree.Row) -> some View {
        let c = row.category
        let isSelected = selection == row.id
        return HStack(spacing: 6) {
            Group {
                if row.hasChildren {
                    Button { toggle(row.id) } label: {
                        Image(systemName: collapsed.contains(row.id) ? "chevron.right" : "chevron.down")
                            .font(.system(size: 10, weight: .bold)).frame(width: 14)
                    }
                    .buttonStyle(.plain)
                } else {
                    Color.clear.frame(width: 14)
                }
            }
            CategoryIconView(category: c, size: 13)
            Text(c.name).lineLimit(1)
            if c.kind == .income {
                Text("revenu").font(theme.font(10)).foregroundStyle(theme.palette.credit.color)
            }
            Spacer()
            Text("\(counts[row.id] ?? 0)").monospacedDigit().foregroundStyle(theme.palette.registerSecondaryText.color)
                .help("Opérations dans cette catégorie")
        }
        .font(theme.bodyFont)
        .padding(.leading, 12 + CGFloat(row.depth) * 18).padding(.trailing, 12)
        .padding(.vertical, 3 + theme.rowPadding)
        .background(isSelected ? theme.accent.color.opacity(0.25) : Color.clear)
        .contentShape(Rectangle())
        .onTapGesture(count: 2) { editing = EditRequest(category: c, parent: nil) }
        .onTapGesture { selection = row.id }
        .draggable(CategoryStore.token(c) ?? "")
        .dropDestination(for: String.self) { tokens, _ in drop(tokens, into: c) }
        .contextMenu {
            Button("Modifier…") { editing = EditRequest(category: c, parent: nil) }
            Button("Nouvelle sous-catégorie…") { editing = EditRequest(category: nil, parent: c) }
            if c.parent != nil { Button("Ranger au premier niveau") { move(c, to: nil) } }
            Divider()
            Button("Supprimer…", role: .destructive) { deleting = c }
        }
    }

    private func toggle(_ id: PersistentIdentifier) {
        if collapsed.contains(id) { collapsed.remove(id) } else { collapsed.insert(id) }
    }

    private func drop(_ tokens: [String], into parent: Category?) -> Bool {
        guard let token = tokens.first, let c = CategoryStore.category(token: token, context: context) else { return false }
        move(c, to: parent)
        return true
    }

    private func move(_ c: Category, to parent: Category?) {
        do { try CategoryStore.move(c, to: parent, context: context) } catch { self.error = error.localizedDescription }
        refresh()
    }

    private func refresh() { counts = CategoryStore.usageCounts(context: context) }
}
