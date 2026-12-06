import SwiftData
import SwiftUI

struct EntryLine: View {
    var account: Account
    var onSaved: (UUID) -> Void
    @Environment(\.modelContext) private var context
    @Query(sort: \Payee.name) private var payees: [Payee]
    @Query(sort: \Category.name) private var categories: [Category]
    @Query(sort: \Account.name) private var accounts: [Account]
    @State private var entry = RegisterEntry.empty()
    @State private var showSuggestions = false
    @State private var highlighted = 0
    @State private var error: String?
    @FocusState private var focus: Field?

    enum Field: Hashable { case number, payee, category, memo, debit, credit }

    private var suggestions: [String] {
        PayeeCompleter.suggestions(entry.payee, in: payees.map { ($0.name, $0.useCount) })
            .filter { $0 != entry.payee }
    }

    private var categoryChoices: [String] {
        categories.map(\.path).sorted() + accounts.filter { $0.persistentModelID != account.persistentModelID }.map { "[\($0.name)]" }
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 2) {
                DatePicker("", selection: $entry.date, displayedComponents: .date)
                    .labelsHidden().datePickerStyle(.field).font(Win95.font)
                    .frame(width: RegisterColumns.date)
                Win95Field(placeholder: "N°", text: $entry.number).frame(width: RegisterColumns.number).focused($focus, equals: .number)
                Win95Field(placeholder: "Bénéficiaire", text: $entry.payee)
                    .frame(width: RegisterColumns.payee)
                    .focused($focus, equals: .payee)
                    .onChange(of: entry.payee) {
                        highlighted = 0
                        showSuggestions = focus == .payee && !suggestions.isEmpty
                    }
                    .onChange(of: focus) { if focus != .payee { showSuggestions = false } }
                    .onKeyPress(.downArrow) { moveHighlight(1) }
                    .onKeyPress(.upArrow) { moveHighlight(-1) }
                    .onKeyPress(.return) { acceptHighlighted() }
                    .onKeyPress(.tab) { acceptHighlighted() }
                    .onKeyPress(.escape) {
                        guard showSuggestions else { return .ignored }
                        showSuggestions = false
                        return .handled
                    }
                    .overlay(alignment: .top) { suggestionList }
                Win95Field(placeholder: "Catégorie ou [Compte]", text: $entry.category)
                    .frame(width: RegisterColumns.category)
                    .focused($focus, equals: .category)
                    .overlay(alignment: .trailing) {
                        Menu("") { ForEach(categoryChoices, id: \.self) { c in Button(c) { entry.category = c } } }
                            .menuStyle(.borderlessButton).frame(width: 18).padding(.trailing, 2)
                    }
                Win95Field(placeholder: "Mémo", text: $entry.memo).focused($focus, equals: .memo)
                Win95Field(placeholder: "Débit", text: $entry.debit, alignment: .trailing)
                    .frame(width: RegisterColumns.amount).focused($focus, equals: .debit)
                Spacer().frame(width: RegisterColumns.mark)
                Win95Field(placeholder: "Crédit", text: $entry.credit, alignment: .trailing)
                    .frame(width: RegisterColumns.amount).focused($focus, equals: .credit)
                Button("Enregistrer", action: save).buttonStyle(Win95ButtonStyle())
                    .keyboardShortcut(.defaultAction)
                    .frame(width: RegisterColumns.balance)
            }
            .padding(4)
            if let error {
                Text(error).font(Win95.font).foregroundStyle(Win95.debit).frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 6)
            }
        }
        .background(Win95.face)
        .overlay(alignment: .top) { Rectangle().fill(Win95.shadow).frame(height: 1) }
    }

    /// Liste affichée au-dessus du champ (la ligne de saisie est en bas du registre) ; ne prend jamais le focus.
    @ViewBuilder private var suggestionList: some View {
        if showSuggestions {
            let items = Array(suggestions.prefix(8))
            VStack(alignment: .leading, spacing: 0) {
                ForEach(Array(items.enumerated()), id: \.offset) { i, name in
                    Text(name).font(Win95.font)
                        .padding(.horizontal, 4).padding(.vertical, 2)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(i == highlighted ? Win95.navy : Color.white)
                        .foregroundStyle(i == highlighted ? Color.white : Color.black)
                        .contentShape(Rectangle())
                        .onTapGesture { choosePayee(name) }
                }
            }
            .border(Win95.darkShadow)
            .fixedSize(horizontal: false, vertical: true)
            .alignmentGuide(.top) { $0[.bottom] }
            .zIndex(10)
        }
    }

    private func moveHighlight(_ delta: Int) -> KeyPress.Result {
        guard showSuggestions else { return .ignored }
        let count = min(suggestions.count, 8)
        guard count > 0 else { return .ignored }
        highlighted = (highlighted + delta + count) % count
        return .handled
    }

    private func acceptHighlighted() -> KeyPress.Result {
        let items = Array(suggestions.prefix(8))
        guard showSuggestions, highlighted < items.count else { return .ignored }
        choosePayee(items[highlighted])
        return .handled
    }

    private func choosePayee(_ name: String) {
        entry.payee = name
        showSuggestions = false
        if entry.category.isEmpty, let p = payees.first(where: { $0.name == name }), let c = p.lastCategory {
            entry.category = c.path
        }
        focus = .debit
    }

    private func save() {
        do {
            let draft = try entry.draft(account: account, context: context)
            let t = try TransactionStore.create(draft, in: account, context: context)
            let keepDate = entry.date
            entry = RegisterEntry.empty(date: keepDate)
            error = nil
            focus = .payee
            showSuggestions = false
            onSaved(t.uid)
        } catch {
            self.error = error.localizedDescription
        }
    }
}
