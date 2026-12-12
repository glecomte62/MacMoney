import SwiftData
import SwiftUI

/// Nouvelle catégorie (category == nil, rangée sous `parent`) ou modification : nom, icône, couleur.
struct CategoryEditorSheet: View {
    var category: Category?
    var parent: Category?
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Environment(\.theme) private var theme
    @State private var name = ""
    @State private var symbolName: String?
    @State private var colorHex: UInt32?
    @State private var search = ""
    @State private var error: String?

    /// Icône qu'aurait la catégorie sans choix : déduite du nom saisi, sinon celle du parent.
    private var automaticSymbol: String {
        CategoryIcons.symbol(forName: name) ?? (category?.parent ?? parent)?.displaySymbol ?? CategoryIcons.neutral
    }

    var body: some View {
        let p = theme.palette
        VStack(alignment: .leading, spacing: 10) {
            ThemedTitle(text: category == nil ? "Nouvelle catégorie" : "Modifier la catégorie")
            if let where_ = (category?.parent ?? parent)?.path {
                Text("Dans : \(where_)").foregroundStyle(p.registerSecondaryText.color)
            }
            Grid(alignment: .leading, horizontalSpacing: 10, verticalSpacing: 8) {
                GridRow { Text("Nom"); ThemedField(placeholder: "Alimentation", text: $name) }
                GridRow {
                    Text("Couleur")
                    HStack(spacing: 5) {
                        swatch(nil)
                        ForEach(AccountPalette.defaults, id: \.self) { swatch($0) }
                    }
                }
                GridRow {
                    Text("Icône")
                    HStack(spacing: 8) {
                        CategoryIconView(symbol: symbolName ?? automaticSymbol, colorHex: colorHex, size: 18)
                        Button("Automatique") { symbolName = nil }
                            .buttonStyle(ThemedButtonStyle(prominent: symbolName == nil))
                        ThemedField(placeholder: "Rechercher une icône (voiture, santé…)", text: $search)
                    }
                }
            }
            ScrollView {
                LazyVGrid(columns: Array(repeating: GridItem(.fixed(30), spacing: 4), count: 14), spacing: 4) {
                    ForEach(SymbolCatalog.search(search), id: \.self) { s in
                        Button { symbolName = s } label: {
                            Image(systemName: s).frame(width: 28, height: 26)
                                .background(RoundedRectangle(cornerRadius: 5)
                                    .fill(symbolName == s ? theme.accent.color.opacity(0.35) : .clear))
                        }
                        .buttonStyle(.plain)
                        .help(s)
                    }
                }
                .padding(4)
            }
            .frame(height: 220)
            .background(p.paperAlt.color)

            if let error { Text(error).foregroundStyle(p.debit.color) }
            HStack {
                Spacer()
                Button("Annuler") { dismiss() }.keyboardShortcut(.cancelAction).buttonStyle(ThemedButtonStyle())
                Button(category == nil ? "Créer" : "Enregistrer", action: save).keyboardShortcut(.defaultAction)
                    .buttonStyle(ThemedButtonStyle(prominent: true))
            }
        }
        .font(theme.bodyFont)
        .foregroundStyle(p.registerText.color)
        .padding(16).frame(width: 520)
        .themedSurface(.inspector)
        .onAppear {
            guard let c = category else { return }
            name = c.name
            symbolName = c.symbolName
            colorHex = c.colorHex.flatMap(Hex.parse)
        }
    }

    private func swatch(_ value: UInt32?) -> some View {
        Button { colorHex = value } label: {
            Circle()
                .fill(value.map { Color(hex: $0) } ?? theme.palette.registerSecondaryText.color.opacity(0.25))
                .overlay(Circle().strokeBorder(theme.accent.color, lineWidth: colorHex == value ? 2 : 0))
                .frame(width: 16, height: 16)
        }
        .buttonStyle(.plain)
        .help(value == nil ? "Couleur du parent ou du thème" : Hex.format(value!))
    }

    private func save() {
        do {
            let c: Category
            if let category {
                try CategoryStore.rename(category, to: name, context: context)
                c = category
            } else {
                c = try CategoryStore.create(name: name, parent: parent, context: context)
            }
            c.symbolName = symbolName
            c.colorHex = colorHex.map(Hex.format)
            try context.save()
            dismiss()
        } catch {
            context.rollback()
            self.error = error.localizedDescription
        }
    }
}
