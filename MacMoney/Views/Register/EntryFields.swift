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
    @State private var highlighted = 0
    @FocusState private var focused: Bool

    private var suggestions: [String] {
        PayeeCompleter.suggestions(text, in: payees.map { ($0.name, $0.useCount) }).filter { $0 != text }
    }

    var body: some View {
        ThemedField(placeholder: "Bénéficiaire", text: $text)
            .focused($focused)
            .onChange(of: text) {
                highlighted = 0
                showSuggestions = focused && !suggestions.isEmpty
            }
            .onChange(of: focused) { if !focused { showSuggestions = false } }
            .onKeyPress(.downArrow) { move(1) }
            .onKeyPress(.upArrow) { move(-1) }
            .onKeyPress(.return) { accept() }
            .onKeyPress(.tab) { accept() }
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
            .zIndex(10)
        }
    }

    private func move(_ delta: Int) -> KeyPress.Result {
        guard showSuggestions else { return .ignored }
        let count = min(suggestions.count, 8)
        guard count > 0 else { return .ignored }
        highlighted = (highlighted + delta + count) % count
        return .handled
    }

    private func accept() -> KeyPress.Result {
        let items = Array(suggestions.prefix(8))
        guard showSuggestions, highlighted < items.count else { return .ignored }
        choose(items[highlighted])
        return .handled
    }

    private func choose(_ name: String) {
        text = name
        showSuggestions = false
        if let p = payees.first(where: { $0.name == name }) { onChoose(p) }
    }
}

/// Catégorie (« Parent › Enfant ») ou virement (« [Compte] »), saisie libre ou menu.
struct CategoryField: View {
    @Binding var text: String
    var excluding: Account
    @Query(sort: \Category.name) private var categories: [Category]
    @Query(sort: \Account.name) private var accounts: [Account]

    private var choices: [String] {
        categories.map(\.path).sorted()
            + accounts.filter { $0.persistentModelID != excluding.persistentModelID }.map { "[\($0.name)]" }
    }

    var body: some View {
        ThemedField(placeholder: "Catégorie ou [Compte]", text: $text)
            .overlay(alignment: .trailing) {
                Menu("") { ForEach(choices, id: \.self) { c in Button(c) { text = c } } }
                    .menuStyle(.borderlessButton).menuIndicator(.visible).frame(width: 18).padding(.trailing, 3)
            }
    }
}
