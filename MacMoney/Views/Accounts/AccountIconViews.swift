import AppKit
import SwiftData
import SwiftUI

/// Icône d'un compte : son image (logo) si elle existe, sinon son symbole.
struct AccountIconView: View {
    var account: Account
    var size: CGFloat = 16

    var body: some View {
        if let data = account.iconImageData, let image = NSImage(data: data) {
            Image(nsImage: image).resizable().interpolation(.high).scaledToFit()
                .frame(width: size, height: size)
                .clipShape(RoundedRectangle(cornerRadius: size * 0.22, style: .continuous))
                .accessibilityHidden(true)
        } else {
            Image(systemName: account.displaySymbol).frame(width: size, height: size)
                .accessibilityHidden(true)
        }
    }
}

/// Choix de l'icône : logo de la banque (cherché sur son site), image à soi, ou symbole.
struct AccountIconPicker: View {
    var accountName: String
    var kind: AccountKind
    @Binding var symbolName: String?
    @Binding var imageData: Data?
    /// Nom de la banque affiché en tête du registre ; vide = reconnu d'après le nom du compte.
    @Binding var bankName: String
    @Environment(\.theme) private var theme
    @State private var search = ""
    @State private var site = ""
    @State private var suggested = ""
    @State private var searching = false
    @State private var status: String?
    @State private var statusIsError = false

    var body: some View {
        let p = theme.palette
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                preview
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 6) {
                        Menu("Banque") {
                            ForEach(["Belgique", "France", "En ligne"], id: \.self) { country in
                                Section(country) {
                                    ForEach(BankDirectory.banks.filter { $0.country == country }) { bank in
                                        Button(bank.name) { site = bank.domain; bankName = bank.name; findLogo() }
                                    }
                                }
                            }
                        }
                        .menuStyle(.button).fixedSize()
                        ThemedField(placeholder: "site de la banque (ex. kbc.be)", text: $site).frame(width: 190)
                        Button(searching ? "Recherche…" : "Chercher le logo", action: findLogo)
                            .buttonStyle(ThemedButtonStyle()).disabled(searching || BankLogo.normalizeDomain(site) == nil)
                    }
                    HStack(spacing: 6) {
                        Button("Image…", action: chooseImage).buttonStyle(ThemedButtonStyle())
                        if imageData != nil {
                            Button("Retirer l'image") { imageData = nil; status = nil }.buttonStyle(ThemedButtonStyle())
                        }
                        Button("Symbole du type") { symbolName = nil; imageData = nil; status = nil }
                            .buttonStyle(ThemedButtonStyle(prominent: symbolName == nil && imageData == nil))
                    }
                    HStack(spacing: 6) {
                        Text("Nom de la banque :").font(theme.font(11)).foregroundStyle(p.registerSecondaryText.color)
                        ThemedField(placeholder: BankDirectory.match(accountName: accountName)?.name ?? "ex. KBC", text: $bankName)
                            .frame(width: 190)
                            .help("Affiché avec le logo en tête du registre. Vide : banque reconnue dans le nom du compte ou la liaison bancaire.")
                    }
                    if let status {
                        Text(status).font(theme.font(11)).foregroundStyle((statusIsError ? p.debit : p.registerSecondaryText).color)
                            .lineLimit(2)
                    }
                }
            }
            ThemedField(placeholder: "Rechercher un symbole (banque, voiture, maison…)", text: $search)
            ScrollView {
                LazyVGrid(columns: Array(repeating: GridItem(.fixed(28), spacing: 4), count: 15), spacing: 4) {
                    ForEach(AccountIcon.symbolChoices(search: search), id: \.self) { s in
                        Button { symbolName = s; imageData = nil; status = nil } label: {
                            Image(systemName: s).frame(width: 26, height: 24)
                                .background(RoundedRectangle(cornerRadius: 5)
                                    .fill(imageData == nil && (symbolName ?? kind.symbol) == s ? theme.accent.color.opacity(0.35) : .clear))
                        }
                        .buttonStyle(.plain)
                        .help(s)
                    }
                }
                .padding(4)
            }
            .frame(height: 120)
            .background(PaperBackground())
        }
        // Le nom du compte peut arriver après l'apparition (fiche qui se remplit) ou changer pendant la saisie :
        // le site proposé suit, tant que l'utilisateur ne l'a pas modifié.
        .onChange(of: accountName, initial: true) {
            let suggestion = BankDirectory.match(accountName: accountName)?.domain ?? ""
            if site.isEmpty || site == suggested { site = suggestion }
            suggested = suggestion
        }
    }

    private var preview: some View {
        Group {
            if let data = imageData, let image = NSImage(data: data) {
                Image(nsImage: image).resizable().interpolation(.high).scaledToFit()
                    .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
            } else {
                Image(systemName: symbolName ?? kind.symbol).font(.system(size: 26))
            }
        }
        .frame(width: 44, height: 44)
        .padding(4)
        .background(RoundedRectangle(cornerRadius: 10).fill(theme.palette.paperAlt.color))
        .accessibilityLabel("Aperçu de l'icône")
    }

    private func findLogo() {
        guard let domain = BankLogo.normalizeDomain(site), !searching else { return }
        searching = true
        statusIsError = false
        status = "Recherche du logo sur \(domain)…"
        Task {
            let data = await BankLogo.find(domain: domain, fetch: BankLogo.fetchFromNetwork)
            searching = false
            if let data {
                imageData = data
                if bankName.trimmingCharacters(in: .whitespaces).isEmpty,
                   let bank = BankDirectory.banks.first(where: { $0.domain == domain }) { bankName = bank.name }
                status = "Logo trouvé sur \(domain)."
            } else {
                statusIsError = true
                status = "Pas de logo trouvé sur \(domain). Vérifiez l'adresse, ou choisissez une image (« Image… »)."
            }
        }
    }

    private func chooseImage() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.image, .pdf]
        panel.message = "Choisissez une image (logo, photo…)"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        if let data = try? Data(contentsOf: url), let thumb = AccountIcon.thumbnail(from: data) {
            imageData = thumb
            statusIsError = false
            status = nil
        } else {
            statusIsError = true
            status = "Image illisible."
        }
    }
}

/// Feuille « Changer l'icône… » (clic droit sur un compte).
struct AccountIconSheet: View {
    var account: Account
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Environment(\.theme) private var theme
    @State private var symbolName: String?
    @State private var imageData: Data?
    @State private var bankName = ""
    @State private var error: String?

    var body: some View {
        let p = theme.palette
        VStack(alignment: .leading, spacing: 10) {
            ThemedTitle(text: "Icône de « \(account.name) »")
            AccountIconPicker(accountName: account.name, kind: account.kind, symbolName: $symbolName, imageData: $imageData,
                              bankName: $bankName)
            if let error { Text(error).foregroundStyle(p.debit.color) }
            HStack {
                Spacer()
                Button("Annuler") { dismiss() }.keyboardShortcut(.cancelAction).buttonStyle(ThemedButtonStyle())
                Button("Enregistrer", action: save).keyboardShortcut(.defaultAction).buttonStyle(ThemedButtonStyle(prominent: true))
            }
        }
        .font(theme.bodyFont)
        .foregroundStyle(p.registerText.color)
        .padding(16).frame(width: 600)
        .themedSurface(.inspector)
        .onAppear { symbolName = account.symbolName; imageData = account.iconImageData; bankName = account.bankName }
    }

    private func save() {
        account.symbolName = symbolName
        account.iconImageData = imageData
        account.bankName = bankName.trimmingCharacters(in: .whitespaces)
        do { try context.save(); dismiss() } catch { context.rollback(); self.error = error.localizedDescription }
    }
}
