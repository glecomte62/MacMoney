import AppKit
import SwiftUI

/// « Logo du bénéficiaire… » : mot repère, logo cherché sur un site, image à soi, symbole, ou « Pas de logo ».
struct PayeeLogoSheet: View {
    var payee: String
    @Environment(\.dismiss) private var dismiss
    @Environment(\.theme) private var theme
    @Environment(PayeeLogos.self) private var logos: PayeeLogos?
    @State private var pattern = ""
    @State private var site = ""
    @State private var imageData: Data?
    @State private var symbolName: String?
    @State private var disabled = false
    @State private var hasManual = false
    @State private var searching = false
    @State private var status: String?
    @State private var error: String?

    static let symbols = ["cart.fill", "fork.knife", "cup.and.saucer.fill", "car.fill", "fuelpump.fill", "tram.fill",
                          "house.fill", "bolt.fill", "cross.case.fill", "pills.fill", "gift.fill", "person.fill",
                          "building.columns.fill", "tshirt.fill", "gamecontroller.fill", "graduationcap.fill"]

    var body: some View {
        let p = theme.palette
        VStack(alignment: .leading, spacing: 12) {
            ThemedTitle(text: "Logo du bénéficiaire")
            Text(payee).font(theme.font(11)).foregroundStyle(p.registerSecondaryText.color).lineLimit(2)
            Grid(alignment: .leading, horizontalSpacing: 10, verticalSpacing: 8) {
                GridRow {
                    Text("Mot repère")
                    VStack(alignment: .leading, spacing: 2) {
                        ThemedField(placeholder: "ex. delhaize", text: $pattern).frame(width: 220)
                        Text("Toutes les opérations dont le libellé contient ce mot auront ce logo.")
                            .font(theme.font(10)).foregroundStyle(p.registerSecondaryText.color)
                    }
                }
                GridRow {
                    Text("Site")
                    HStack {
                        ThemedField(placeholder: "ex. delhaize.be", text: $site).frame(width: 220)
                        Button(searching ? "Recherche…" : "Chercher le logo", action: findLogo)
                            .buttonStyle(ThemedButtonStyle()).disabled(searching || BankLogo.normalizeDomain(site) == nil)
                    }
                }
                GridRow {
                    Text("Ou")
                    HStack {
                        Button("Image…", action: chooseImage).buttonStyle(ThemedButtonStyle())
                        Menu("Symbole") {
                            ForEach(Self.symbols, id: \.self) { s in
                                Button { symbolName = s; imageData = nil; disabled = false } label: { Label(s, systemImage: s) }
                            }
                        }
                        .menuStyle(.button).fixedSize()
                        Toggle("Pas de logo", isOn: $disabled)
                    }
                }
            }
            HStack(spacing: 10) {
                Text("Aperçu").foregroundStyle(p.registerSecondaryText.color)
                preview
                if let status { Text(status).font(theme.font(11)).foregroundStyle(p.registerSecondaryText.color) }
            }
            if let error { Text(error).foregroundStyle(p.debit.color).font(theme.font(11)) }
            HStack {
                if hasManual {
                    Button("Retirer mon réglage") { remove() }.buttonStyle(ThemedButtonStyle())
                }
                Spacer()
                Button("Annuler") { dismiss() }.buttonStyle(ThemedButtonStyle()).keyboardShortcut(.cancelAction)
                Button("Enregistrer") { save() }.buttonStyle(ThemedButtonStyle(prominent: true)).keyboardShortcut(.defaultAction)
                    .disabled(logos == nil)
            }
        }
        .font(theme.bodyFont)
        .foregroundStyle(p.registerText.color)
        .padding(16)
        .frame(width: 520)
        .themedSurface(.inspector)
        .onAppear(perform: load)
    }

    @ViewBuilder private var preview: some View {
        Group {
            if disabled {
                Image(systemName: "nosign").foregroundStyle(theme.palette.registerSecondaryText.color)
            } else if let data = imageData, let image = NSImage(data: data) {
                Image(nsImage: image).resizable().interpolation(.high).scaledToFit()
                    .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
            } else if let symbolName {
                Image(systemName: symbolName).font(.system(size: 20))
            } else {
                Image(systemName: "questionmark.square.dashed").foregroundStyle(theme.palette.registerSecondaryText.color)
            }
        }
        .frame(width: 32, height: 32)
    }

    private func load() {
        pattern = PayeeLogoMatch.suggestedPattern(payee)
        site = MerchantDirectory.match(payee: payee)?.domain ?? ""
        if let m = logos?.manual(pattern: pattern) {
            hasManual = true
            site = m.domain.isEmpty ? site : m.domain
            imageData = m.imageData
            symbolName = m.symbolName
            disabled = m.isDisabled
        }
    }

    private func findLogo() {
        guard let domain = BankLogo.normalizeDomain(site), !searching else { return }
        searching = true
        status = "Recherche sur \(domain)…"
        Task {
            let data = await BankLogo.find(domain: domain, fetch: BankLogo.fetchFromNetwork)
            searching = false
            if let data {
                imageData = data; symbolName = nil; disabled = false
                status = "Logo trouvé sur \(domain)."
            } else {
                status = "Pas de logo trouvé sur \(domain) : essayez une image."
            }
        }
    }

    private func chooseImage() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.image, .pdf]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        if let data = try? Data(contentsOf: url), let thumb = AccountIcon.thumbnail(from: data) {
            imageData = thumb; symbolName = nil; disabled = false
            status = nil
        } else {
            error = "Image illisible."
        }
    }

    private func save() {
        do {
            try logos?.setManual(pattern: pattern, domain: site, imageData: imageData, symbolName: symbolName, disabled: disabled)
            dismiss()
        } catch {
            self.error = error.localizedDescription
        }
    }

    private func remove() {
        do {
            try logos?.removeManual(pattern: pattern)
            dismiss()
        } catch {
            self.error = error.localizedDescription
        }
    }
}

/// Demande d'ouverture de la feuille (libellé de l'opération choisie).
struct PayeeLogoRequest: Identifiable {
    var payee: String
    let id = UUID()
}
