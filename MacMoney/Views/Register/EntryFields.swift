import SwiftData
import SwiftUI

/// Champ bénéficiaire avec complétion ; la liste s'ouvre au-dessus du champ et ne prend jamais le focus.
struct PayeeField: View {
    @Binding var text: String
    /// Appelé quand une suggestion est choisie (pour reprendre la dernière catégorie du bénéficiaire).
    var onChoose: (Payee) -> Void
    @Query(sort: \Payee.name) private var payees: [Payee]
    @Environment(\.theme) private var theme
    @State private var showSuggestions = false
    @State private var highlighted = -1
    @State private var suppressNextChange = false
    @FocusState private var focused: Bool

    private var suggestions: [String] {
        PayeeCompleter.suggestions(text, in: payees.map { ($0.name, $0.useCount) }).filter { $0 != text }
    }

    var body: some View {
        ThemedField(placeholder: "Bénéficiaire", text: $text)
            .focused($focused)
            .onChange(of: text) {
                highlighted = -1
                if suppressNextChange { suppressNextChange = false; return }
                showSuggestions = focused && !suggestions.isEmpty
            }
            .onChange(of: focused) { if !focused { showSuggestions = false } }
            .onKeyPress(.downArrow) { move(1) }
            .onKeyPress(.upArrow) { move(-1) }
            .onKeyPress(.return) { accept(requireHighlight: true) }
            .onKeyPress(.tab) { accept(requireHighlight: false) }
            .onKeyPress(.escape) {
                guard showSuggestions else { return .ignored }
                showSuggestions = false
                return .handled
            }
            .overlay(alignment: .top) { list }
    }

    @ViewBuilder private var list: some View {
        if showSuggestions {
            let items = Array(suggestions.prefix(8))
            VStack(alignment: .leading, spacing: 0) {
                ForEach(Array(items.enumerated()), id: \.offset) { i, name in
                    Text(name).font(theme.bodyFont)
                        .padding(.horizontal, 6).padding(.vertical, 3)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(i == highlighted ? theme.accent.color : theme.palette.fieldBackground.color)
                        .foregroundStyle(i == highlighted ? Color.white : theme.palette.registerText.color)
                        .contentShape(Rectangle())
                        .onTapGesture { choose(name) }
                }
            }
            .overlay(Rectangle().strokeBorder(theme.palette.fieldBorder.color))
            .shadow(radius: 4)
            .fixedSize(horizontal: false, vertical: true)
            .modifier(AboveField())
        }
    }

    private func move(_ delta: Int) -> KeyPress.Result {
        guard showSuggestions else { return .ignored }
        let count = min(suggestions.count, 8)
        guard count > 0 else { return .ignored }
        highlighted = highlighted < 0 ? (delta > 0 ? 0 : count - 1) : (highlighted + delta + count) % count
        return .handled
    }

    /// Entrée n'accepte que si une suggestion est surlignée ; Tab prend la surlignée, sinon le bénéficiaire existant
    /// saisi exactement (sans tenir compte des majuscules ni des accents), sinon la première suggestion.
    private func accept(requireHighlight: Bool) -> KeyPress.Result {
        let items = Array(suggestions.prefix(8))
        guard showSuggestions, !items.isEmpty else { return .ignored }
        if requireHighlight && highlighted < 0 { return .ignored }
        if !requireHighlight && highlighted < 0, let exact = exactPayee {
            // Orthographe enregistrée du bénéficiaire et sa dernière catégorie (onChoose déplace le focus).
            choose(exact.name)
            return .handled
        }
        choose(items[highlighted >= 0 && highlighted < items.count ? highlighted : 0])
        return .handled
    }

    /// Bénéficiaire existant correspondant exactement au texte saisi.
    private var exactPayee: Payee? {
        let key = CategoryPath.key(text.trimmingCharacters(in: .whitespaces))
        guard !key.isEmpty else { return nil }
        return payees.first { CategoryPath.key($0.name) == key }
    }

    private func choose(_ name: String) {
        if name != text { suppressNextChange = true }
        text = name
        showSuggestions = false
        if let p = payees.first(where: { $0.name == name }) { onChoose(p) }
    }
}

/// Catégorie (« Parent › Enfant ») ou virement (« [Compte] ») : saisie avec suggestions (icône et couleur),
/// ou menu hiérarchique. La liste s'ouvre au-dessus du champ et ne prend jamais le focus.
struct CategoryField: View {
    @Binding var text: String
    var excluding: Account?
    @Query(sort: \Category.name) private var categories: [Category]
    @Query(sort: \Account.name) private var accounts: [Account]
    @Environment(\.theme) private var theme
    /// Tests de rendu : affiche la liste sans focus.
    var previewSuggestions = false
    @State private var showSuggestions = false
    @State private var highlighted = -1
    @State private var suppressNextChange = false
    @FocusState private var focused: Bool

    private var otherAccounts: [Account] { accounts.filter { $0.persistentModelID != excluding?.persistentModelID } }

    /// Catégorie correspondant au texte saisi (même chemin, sans tenir compte de la casse ni des accents).
    private var matched: Category? {
        let key = CategoryPath.normalizedKey(text)
        guard !key.isEmpty else { return nil }
        return categories.first { CategoryPath.normalizedKey($0.path) == key }
    }

    private var suggestions: [String] {
        if text.trimmingCharacters(in: .whitespaces).hasPrefix("[") {
            return CategoryCompleter.transferSuggestions(text, accounts: otherAccounts.map(\.name))
        }
        return CategoryCompleter.suggestions(text, paths: categories.map(\.path))
    }

    private var roots: [Category] {
        categories.filter { $0.parent == nil }.sorted { ($0.order, $0.name) < ($1.order, $1.name) }
    }

    var body: some View {
        HStack(spacing: 4) {
            if text.trimmingCharacters(in: .whitespaces).hasPrefix("[") {
                CategoryIconView(symbol: "arrow.left.arrow.right", colorHex: nil)
            } else if let c = matched {
                CategoryIconView(category: c)
            } else {
                CategoryIconView(symbol: CategoryIcons.neutral, colorHex: nil).opacity(0.35)
            }
            ThemedField(placeholder: "Catégorie ou [Compte]", text: $text)
                .focused($focused)
                .onChange(of: text) {
                    highlighted = -1
                    if suppressNextChange { suppressNextChange = false; return }
                    showSuggestions = focused && !suggestions.isEmpty
                }
                .onChange(of: focused) { if !focused { showSuggestions = false } }
                .onKeyPress(.downArrow) { move(1) }
                .onKeyPress(.upArrow) { move(-1) }
                .onKeyPress(.return) { accept(requireHighlight: true) }
                .onKeyPress(.tab) { accept(requireHighlight: false) }
                .onKeyPress(.escape) {
                    guard showSuggestions else { return .ignored }
                    showSuggestions = false
                    return .handled
                }
                .overlay(alignment: .trailing) { menu }
                .overlay(alignment: .top) { list }
        }
    }

    private var menu: some View {
        Menu("") {
            ForEach(roots) { menuItem($0) }
            if !otherAccounts.isEmpty {
                Divider()
                Menu("Virement vers…") {
                    ForEach(otherAccounts) { a in
                        Button { choose("[\(a.name)]") } label: { Label("[\(a.name)]", systemImage: a.displaySymbol) }
                    }
                }
            }
        }
        .menuStyle(.borderlessButton).menuIndicator(.visible).frame(width: 18).padding(.trailing, 3)
    }

    /// Catégorie sans enfant : un choix ; avec enfants : un sous-menu qui commence par la catégorie elle-même.
    private func menuItem(_ c: Category) -> AnyView {
        let children = c.children.sorted { ($0.order, $0.name) < ($1.order, $1.name) }
        if children.isEmpty {
            return AnyView(Button { choose(c.path) } label: { CategoryMenuLabel(title: c.name, category: c) })
        }
        return AnyView(Menu {
            Button { choose(c.path) } label: { CategoryMenuLabel(title: c.name, category: c) }
            Divider()
            ForEach(children) { menuItem($0) }
        } label: { CategoryMenuLabel(title: c.name, category: c) })
    }

    @ViewBuilder private var list: some View {
        if showSuggestions || (previewSuggestions && !suggestions.isEmpty) {
            let items = Array(suggestions.prefix(8))
            VStack(alignment: .leading, spacing: 0) {
                ForEach(Array(items.enumerated()), id: \.offset) { i, path in
                    let category = categories.first { $0.path == path }
                    HStack(spacing: 5) {
                        if let category {
                            CategoryIconView(category: category)
                        } else {
                            CategoryIconView(symbol: "arrow.left.arrow.right", colorHex: nil)
                        }
                        Text(path).font(theme.bodyFont)
                    }
                    .padding(.horizontal, 6).padding(.vertical, 3)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(i == highlighted ? theme.accent.color.opacity(0.35) : theme.palette.fieldBackground.color)
                    .foregroundStyle(theme.palette.registerText.color)
                    .contentShape(Rectangle())
                    .onTapGesture { choose(path) }
                }
            }
            .overlay(Rectangle().strokeBorder(theme.palette.fieldBorder.color))
            .shadow(radius: 4)
            .fixedSize(horizontal: false, vertical: true)
            .modifier(AboveField())
        }
    }

    private func move(_ delta: Int) -> KeyPress.Result {
        guard showSuggestions else { return .ignored }
        let count = min(suggestions.count, 8)
        guard count > 0 else { return .ignored }
        highlighted = highlighted < 0 ? (delta > 0 ? 0 : count - 1) : (highlighted + delta + count) % count
        return .handled
    }

    /// Entrée n'accepte que si une suggestion est surlignée ; Tab prend la surlignée, sinon la première.
    private func accept(requireHighlight: Bool) -> KeyPress.Result {
        let items = Array(suggestions.prefix(8))
        guard showSuggestions, !items.isEmpty else { return .ignored }
        if requireHighlight && highlighted < 0 { return .ignored }
        choose(items[highlighted >= 0 && highlighted < items.count ? highlighted : 0])
        return .handled
    }

    private func choose(_ value: String) {
        if value != text { suppressNextChange = true }
        text = value
        showSuggestions = false
        highlighted = -1
    }
}

/// Libellé d'un menu de catégories : icône dans la couleur de la catégorie (les menus macOS n'affichent la couleur
/// que pour une image non « modèle »).
struct CategoryMenuLabel: View {
    var title: String
    var category: Category

    var body: some View {
        Label {
            Text(title)
        } icon: {
            if let image = Self.image(symbol: category.displaySymbol, colorHex: category.displayColorHex) {
                Image(nsImage: image)
            } else {
                Image(systemName: category.displaySymbol)
            }
        }
    }

    static func image(symbol: String, colorHex: UInt32?) -> NSImage? {
        guard let base = NSImage(systemSymbolName: symbol, accessibilityDescription: nil) else { return nil }
        var config = NSImage.SymbolConfiguration(pointSize: 13, weight: .semibold)
        if let hex = colorHex { config = config.applying(NSImage.SymbolConfiguration(paletteColors: [NSColor(Color(hex: hex))])) }
        guard let image = base.withSymbolConfiguration(config) else { return nil }
        image.isTemplate = colorHex == nil
        return image
    }
}

/// Place une liste de suggestions juste au-dessus du champ qui la porte (overlay aligné en haut) : sa hauteur est
/// mesurée puis la liste est remontée d'autant. Au-dessus, elle recouvre les lignes précédentes de la fiche, dessinées
/// avant elle (vers le bas, les champs suivants passeraient par-dessus).
struct AboveField: ViewModifier {
    @State private var height: CGFloat = 0

    func body(content: Content) -> some View {
        content
            .background(GeometryReader { g in
                Color.clear
                    .onAppear { height = g.size.height }
                    .onChange(of: g.size.height) { height = g.size.height }
            })
            .offset(y: -height - 2)
            .opacity(height == 0 ? 0 : 1)
    }
}
