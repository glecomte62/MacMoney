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
    @State private var fieldHeight: CGFloat = 22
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
                .overlay(GeometryReader { g in Color.clear.preference(key: FieldHeightKey.self, value: g.size.height) })
                .onPreferenceChange(FieldHeightKey.self) { fieldHeight = $0 }
                .measuresFieldTop()
                .preference(key: SuggestionsOpenKey.self, value: showSuggestions)
        }
    }

    /// Menu hiérarchique en AppKit : les menus SwiftUI de macOS n'affichent pas les icônes des éléments.
    private var menu: some View {
        // Listes lues seulement à l'ouverture du menu, pas à chaque rendu de la fiche.
        CategoryMenuButton(roots: { roots }, accounts: { otherAccounts }, onChoose: choose)
            .frame(width: 18, height: 18).padding(.trailing, 3)
            .help("Choisir une catégorie ou un virement dans la liste")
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
            .modifier(AboveField(fieldHeight: fieldHeight))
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

/// Où ouvrir une liste de suggestions : par défaut au-dessus du champ ; dans un espace nommé (liste défilante
/// qui coupe ce qui dépasse), en dessous quand il n'y a pas la place au-dessus.
enum SuggestionPlacement {
    static let space = "suggestionSpace"
}

private struct SuggestionSpaceKey: EnvironmentKey { static let defaultValue: String? = nil }
private struct SuggestionFieldTopKey: EnvironmentKey { static let defaultValue: CGFloat? = nil }

extension EnvironmentValues {
    /// Espace de coordonnées dans lequel les listes de suggestions doivent rester visibles.
    var suggestionSpace: String? {
        get { self[SuggestionSpaceKey.self] }
        set { self[SuggestionSpaceKey.self] = newValue }
    }
    /// Haut du champ dans cet espace (mesuré par le champ, hors de la liste décalée).
    fileprivate var suggestionFieldTop: CGFloat? {
        get { self[SuggestionFieldTopKey.self] }
        set { self[SuggestionFieldTopKey.self] = newValue }
    }
}

/// Mesure le haut du champ dans l'espace des suggestions et le transmet à sa liste.
private struct MeasuresFieldTop: ViewModifier {
    @Environment(\.suggestionSpace) private var space
    @State private var top: CGFloat?

    func body(content: Content) -> some View {
        if let space {
            content
                .background(GeometryReader { g in
                    Color.clear
                        .onAppear { top = g.frame(in: .named(space)).minY }
                        .onChange(of: g.frame(in: .named(space)).minY) { top = g.frame(in: .named(space)).minY }
                })
                .environment(\.suggestionFieldTop, top)
        } else {
            content
        }
    }
}

extension View {
    fileprivate func measuresFieldTop() -> some View { modifier(MeasuresFieldTop()) }
}

/// Vrai quand un champ affiche sa liste de suggestions (la ligne qui le contient passe alors au premier plan).
struct SuggestionsOpenKey: PreferenceKey {
    static let defaultValue = false
    static func reduce(value: inout Bool, nextValue: () -> Bool) { value = value || nextValue() }
}

private struct FieldHeightKey: PreferenceKey {
    static let defaultValue: CGFloat = 22
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = nextValue() }
}

/// Place une liste de suggestions juste au-dessus du champ qui la porte (overlay aligné en haut) : sa hauteur est
/// mesurée puis la liste est remontée d'autant. Au-dessus, elle recouvre les lignes précédentes de la fiche, dessinées
/// avant elle (vers le bas, les champs suivants passeraient par-dessus).
/// Dans un espace de suggestions (boîte « À valider »), elle s'ouvre dessous si elle serait coupée au-dessus.
struct AboveField: ViewModifier {
    @Environment(\.suggestionFieldTop) private var fieldTop
    @State private var height: CGFloat = 0
    /// Hauteur du champ, pour ouvrir la liste juste en dessous.
    var fieldHeight: CGFloat = 22

    /// En dessous seulement si la liste au-dessus sortirait de l'espace visible (première ligne d'une liste).
    private var below: Bool { (fieldTop ?? .infinity) < height + 2 }

    func body(content: Content) -> some View {
        content
            .background(GeometryReader { g in
                Color.clear
                    .onAppear { height = g.size.height }
                    .onChange(of: g.size.height) { height = g.size.height }
            })
            .offset(y: below ? fieldHeight + 2 : -height - 2)
            .opacity(height == 0 ? 0 : 1)
    }
}

/// Bouton « ⌄ » qui ouvre le menu des catégories (icône colorée de chaque catégorie) et des virements (logo ou
/// symbole du compte, dans sa couleur).
struct CategoryMenuButton: NSViewRepresentable {
    var roots: () -> [Category]
    var accounts: () -> [Account]
    var onChoose: (String) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(parent: self) }

    func makeNSView(context: Context) -> NSButton {
        let image = NSImage(systemSymbolName: "chevron.down", accessibilityDescription: "Choisir dans la liste")?
            .withSymbolConfiguration(.init(pointSize: 10, weight: .bold))
        let button = NSButton(image: image ?? NSImage(), target: context.coordinator, action: #selector(Coordinator.open(_:)))
        button.isBordered = false
        button.contentTintColor = .secondaryLabelColor
        return button
    }

    func updateNSView(_ button: NSButton, context: Context) { context.coordinator.parent = self }

    @MainActor
    final class Coordinator: NSObject {
        var parent: CategoryMenuButton
        init(parent: CategoryMenuButton) { self.parent = parent }

        @objc func open(_ sender: NSButton) {
            let menu = NSMenu()
            for c in parent.roots() { menu.addItem(item(c)) }
            let accounts = parent.accounts()
            if !accounts.isEmpty {
                menu.addItem(.separator())
                let transfers = NSMenuItem(title: "Virement vers…", action: nil, keyEquivalent: "")
                Self.decorate(transfers, CategoryMenuLabel.image(symbol: "arrow.left.arrow.right", colorHex: nil))
                let sub = NSMenu()
                for a in accounts {
                    let name = "[\(a.name)]"
                    let entry = NSMenuItem(title: name, action: #selector(pick(_:)), keyEquivalent: "")
                    entry.target = self
                    entry.representedObject = name
                    Self.decorate(entry, Self.accountImage(a))
                    sub.addItem(entry)
                }
                transfers.submenu = sub
                menu.addItem(transfers)
            }
            // Vers le haut (le champ est en bas de la fenêtre) ; macOS le garde dans l'écran.
            menu.popUp(positioning: nil, at: NSPoint(x: 0, y: sender.bounds.height + menu.size.height + 4), in: sender)
        }

        /// Catégorie sans enfant : un choix ; avec enfants : un sous-menu qui commence par la catégorie elle-même.
        func item(_ c: Category) -> NSMenuItem {
            let image = CategoryMenuLabel.image(symbol: c.displaySymbol, colorHex: c.displayColorHex)
            let children = c.children.sorted { ($0.order, $0.name) < ($1.order, $1.name) }
            let choice = NSMenuItem(title: c.name, action: #selector(pick(_:)), keyEquivalent: "")
            choice.target = self
            choice.representedObject = c.path
            Self.decorate(choice, image)
            guard !children.isEmpty else { return choice }
            let parentItem = NSMenuItem(title: c.name, action: nil, keyEquivalent: "")
            Self.decorate(parentItem, image)
            let sub = NSMenu()
            sub.addItem(choice)
            sub.addItem(.separator())
            for child in children { sub.addItem(item(child)) }
            parentItem.submenu = sub
            return parentItem
        }

        @objc func pick(_ sender: NSMenuItem) {
            if let path = sender.representedObject as? String { parent.onChoose(path) }
        }

        /// Icône dans le titre de l'élément (image intégrée au texte) : ce macOS n'affiche pas `NSMenuItem.image`.
        static func decorate(_ item: NSMenuItem, _ image: NSImage?) {
            guard let image else { return }
            let attachment = NSTextAttachment()
            attachment.image = image
            let font = NSFont.menuFont(ofSize: 0)
            // Carré fixe, icône centrée : les titres restent alignés quelle que soit la largeur du symbole.
            let side = font.capHeight + 6
            let box = NSImage(size: NSSize(width: side, height: side), flipped: false) { rect in
                let s = image.size
                let scale = min(rect.width / max(s.width, 1), rect.height / max(s.height, 1), 1.2)
                let w = s.width * scale, h = s.height * scale
                image.draw(in: NSRect(x: (rect.width - w) / 2, y: (rect.height - h) / 2, width: w, height: h))
                return true
            }
            attachment.image = box
            attachment.bounds = NSRect(x: 0, y: (font.capHeight - side) / 2, width: side, height: side)
            let title = NSMutableAttributedString(attachment: attachment)
            title.append(NSAttributedString(string: "  " + item.title, attributes: [.font: font]))
            item.attributedTitle = title
        }

        /// Logo du compte s'il en a un, sinon son symbole dans sa couleur.
        static func accountImage(_ a: Account) -> NSImage? {
            if let data = a.iconImageData, let logo = NSImage(data: data) {
                return NSImage(size: NSSize(width: 16, height: 16), flipped: false) { rect in
                    logo.draw(in: rect)
                    return true
                }
            }
            return CategoryMenuLabel.image(symbol: a.displaySymbol, colorHex: a.displayColorHex)
        }
    }
}
