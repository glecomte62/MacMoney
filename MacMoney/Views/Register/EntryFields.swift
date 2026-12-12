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
            .alignmentGuide(.top) { $0[.bottom] }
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

/// Catégorie (« Parent › Enfant ») ou virement (« [Compte] »), saisie libre ou menu.
struct CategoryField: View {
    @Binding var text: String
    var excluding: Account?
    @Query(sort: \Category.name) private var categories: [Category]
    @Query(sort: \Account.name) private var accounts: [Account]

    private var sortedCategories: [Category] { categories.sorted { $0.path < $1.path } }
    private var otherAccounts: [Account] { accounts.filter { $0.persistentModelID != excluding?.persistentModelID } }

    /// Catégorie correspondant au texte saisi (même chemin, sans tenir compte de la casse ni des accents).
    private var matched: Category? {
        let key = CategoryPath.normalizedKey(text)
        guard !key.isEmpty else { return nil }
        return categories.first { CategoryPath.normalizedKey($0.path) == key }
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
                .overlay(alignment: .trailing) {
                    Menu("") {
                        ForEach(sortedCategories) { c in
                            Button { text = c.path } label: { Label(c.path, systemImage: c.displaySymbol) }
                        }
                        if !otherAccounts.isEmpty { Divider() }
                        ForEach(otherAccounts) { a in
                            Button { text = "[\(a.name)]" } label: { Label("[\(a.name)]", systemImage: a.displaySymbol) }
                        }
                    }
                    .menuStyle(.borderlessButton).menuIndicator(.visible).frame(width: 18).padding(.trailing, 3)
                }
        }
    }
}
