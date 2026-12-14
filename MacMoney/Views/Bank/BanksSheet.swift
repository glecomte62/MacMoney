import AppKit
import SwiftData
import SwiftUI

/// Fenêtre « Banques » : configuration Enable Banking, comptes reliés, synchronisation.
struct BanksSheet: View {
    var onDone: (String) -> Void = { _ in }
    /// Pour les essais d'affichage : force l'état configuré ou non.
    var assumeConfigured: Bool?
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Environment(\.theme) private var theme
    @Query(sort: \BankLink.createdAt) private var links: [BankLink]

    @State private var configured = BankSync.isConfigured
    @State private var showSetup = false
    @State private var keyReady = BankSync.isConfigured
    @State private var connecting = false
    @State private var reconnect: BankLink?
    @State private var busy = false
    @State private var message: String?
    @State private var error: String?

    var body: some View {
        let p = theme.palette
        VStack(alignment: .leading, spacing: 14) {
            ThemedTitle(text: "Banques")
            if !configured || showSetup {
                BankSetupView(onKeyInstalled: { keyReady = true })
            } else {
                Text("Les nouvelles opérations des comptes reliés arrivent dans « À valider » de chaque compte, comme un relevé importé.")
                    .font(theme.font(12)).foregroundStyle(p.registerSecondaryText.color)
                if links.isEmpty {
                    EmptyStateView(title: "Aucun compte relié",
                                   message: "« Relier un compte… » ouvre la page de votre banque pour autoriser la lecture de vos comptes.")
                        .frame(maxWidth: .infinity, minHeight: 160)
                } else {
                    VStack(spacing: 0) {
                        ForEach(links) { link in
                            BankLinkRow(link: link, onReconnect: { reconnect = link; connecting = true }, onUnlink: { unlink(link) })
                            Divider()
                        }
                    }
                    .background(p.paper.color)
                    .clipShape(RoundedRectangle(cornerRadius: theme.style.cornerRadius, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: theme.style.cornerRadius, style: .continuous).strokeBorder(p.fieldBorder.color))
                }
            }
            if let message { Text(message).font(theme.font(12)).foregroundStyle(p.registerText.color).fixedSize(horizontal: false, vertical: true) }
            if let error { Text(error).font(theme.font(12)).foregroundStyle(p.debit.color).fixedSize(horizontal: false, vertical: true) }
            HStack {
                if configured && !showSetup {
                    Button("Configuration…") { showSetup = true }.buttonStyle(ThemedButtonStyle())
                    Button("Relier un compte…") { reconnect = nil; connecting = true }.buttonStyle(ThemedButtonStyle())
                }
                Spacer()
                if busy { ProgressView().controlSize(.small) }
                Button("Fermer") { dismiss() }.buttonStyle(ThemedButtonStyle()).keyboardShortcut(.cancelAction)
                if !configured || showSetup {
                    Button("Terminer") { configured = true; showSetup = false }
                        .buttonStyle(ThemedButtonStyle(prominent: true)).disabled(!keyReady)
                } else {
                    Button("Synchroniser maintenant", action: sync).buttonStyle(ThemedButtonStyle(prominent: true))
                        .disabled(busy || links.isEmpty).keyboardShortcut(.defaultAction)
                }
            }
        }
        .padding(22)
        .frame(width: 720)
        .themedSurface(.inspector)
        .onAppear { if let assumeConfigured { configured = assumeConfigured; keyReady = assumeConfigured } }
        .sheet(isPresented: $connecting) {
            BankConnectSheet(reconnecting: reconnect, onLinked: { n in message = "\(n) compte(s) relié(s). Cliquez « Synchroniser maintenant »." })
        }
    }

    private func sync() {
        busy = true; error = nil; message = nil
        Task {
            do {
                let outcomes = await BankSync.syncAll(context: context, client: try BankSync.client())
                message = BankSync.message(outcomes)
                onDone(message ?? "")
            } catch { self.error = error.localizedDescription }
            busy = false
        }
    }

    private func unlink(_ link: BankLink) {
        Task { await BankSync.unlink(link, context: context, client: try? BankSync.client()) }
    }
}

/// Une liaison : banque, compte bancaire, compte Mac Money, dernière synchronisation, soldes, autorisation.
struct BankLinkRow: View {
    var link: BankLink
    var onReconnect: () -> Void
    var onUnlink: () -> Void
    @Environment(\.theme) private var theme
    @State private var confirm = false

    var body: some View {
        let p = theme.palette
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: "building.columns.fill").foregroundStyle(theme.accent.color).frame(width: 22)
            VStack(alignment: .leading, spacing: 3) {
                Text("\(link.aspspName) → \(link.account?.name ?? "compte supprimé")").font(theme.font(13, weight: .semibold))
                Text(link.label.isEmpty ? link.accountUID : link.label).font(theme.font(11)).foregroundStyle(p.registerSecondaryText.color)
                Text(status).font(theme.font(11)).foregroundStyle(statusColor)
                let received = BankSync.lastReceived(link.accountUID)
                if !received.isEmpty {
                    Label("Dernière réception : " + received, systemImage: "tray.and.arrow.down")
                        .font(theme.font(10.5)).foregroundStyle(p.registerSecondaryText.color)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if !link.lastError.isEmpty, !link.needsReconnect {
                    Text(link.lastError).font(theme.font(11)).foregroundStyle(p.debit.color).fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer()
            if let bank = link.bankBalanceCents {
                let all = BankStatement.decode(link.bankBalances)
                VStack(alignment: .trailing, spacing: 3) {
                    Text("Banque" + (all.first.map { " (\(BankStatement.label($0.type)))" } ?? "") + " : \(Money.format(bank, currency: true))")
                        .font(theme.font(12)).monospacedDigit()
                        .help(all.isEmpty ? "Type de solde inconnu : il sera noté à la prochaine synchronisation."
                              : "Solde envoyé par la banque (type \(all[0].type)).")
                    // Autres soldes envoyés (disponible, réservations comprises…) et écart avec le principal.
                    ForEach(Array(all.dropFirst().enumerated()), id: \.offset) { _, b in
                        let gap = b.cents - bank
                        Text("\(BankStatement.label(b.type).prefix(1).uppercased() + BankStatement.label(b.type).dropFirst()) : \(Money.format(b.cents, currency: true))"
                             + (gap == 0 ? "" : " (\(gap > 0 ? "+" : "")\(Money.format(gap, currency: true)))"))
                            .font(theme.font(10.5)).monospacedDigit().foregroundStyle(p.registerSecondaryText.color)
                            .help(gap < 0 ? "Écart : opérations en cours à la banque (paiements par carte réservés…) pas encore envoyées." : "")
                    }
                    if let a = link.account {
                        let own = ReportSource.balance(a, before: Day.make(2999, 1, 1))
                        Text("Mac Money : \(Money.format(own, currency: true))").font(theme.font(11)).monospacedDigit()
                            .foregroundStyle(own == bank ? p.registerSecondaryText.color : p.debit.color)
                    }
                }
            }
            Menu {
                Button("Reconnecter…", action: onReconnect)
                Button("Délier…", role: .destructive) { confirm = true }
            } label: { Image(systemName: "ellipsis.circle") }
                .menuStyle(.borderlessButton).fixedSize()
        }
        .padding(10)
        .confirmationDialog("Délier ce compte ?", isPresented: $confirm) {
            Button("Délier", role: .destructive, action: onUnlink)
        } message: { Text("Les opérations déjà reçues restent dans Mac Money. L'autorisation est retirée chez Enable Banking.") }
    }

    private var status: String {
        let last = link.lastSync.map { "Synchronisé le \(Day.format($0))" } ?? "Jamais synchronisé"
        switch BankSync.consent(link) {
        case .ok: return last + (link.validUntil.map { " · autorisation jusqu'au \(Day.format($0))" } ?? "")
        case .expiresSoon(let d): return last + " · l'autorisation expire dans \(d) jour(s) : reconnectez"
        case .expired: return "Autorisation expirée : « Reconnecter… »"
        }
    }

    private var statusColor: Color {
        switch BankSync.consent(link) {
        case .ok: theme.palette.registerSecondaryText.color
        case .expiresSoon: Color(red: 0.80, green: 0.55, blue: 0.05)
        case .expired: theme.palette.debit.color
        }
    }
}

/// Assistant de configuration : application Enable Banking, clé privée, adresse de retour.
struct BankSetupView: View {
    var onKeyInstalled: () -> Void
    @Environment(\.theme) private var theme
    @State private var appID = BankSync.applicationID
    @State private var redirect = BankSync.redirectURL
    @State private var keyInstalled = BankSync.isConfigured
    @State private var check: String?
    @State private var error: String?
    @State private var busy = false

    var body: some View {
        let p = theme.palette
        VStack(alignment: .leading, spacing: 12) {
            step(1, "Créer l'application sur le portail Enable Banking") {
                Text("« Applications » › nouvelle application, environnement **Production**, nom « Mac Money », clé **générée par le navigateur** (le fichier `<identifiant>.pem` est téléchargé). Ajoutez cette adresse de retour :")
                HStack {
                    ThemedField(placeholder: BankSync.defaultRedirect, text: $redirect).frame(width: 330)
                    Button("Copier") {
                        NSPasteboard.general.clearContents(); NSPasteboard.general.setString(redirect, forType: .string)
                    }.buttonStyle(ThemedButtonStyle())
                    Button("Ouvrir le portail") { NSWorkspace.shared.open(URL(string: "https://enablebanking.com/cp/applications")!) }
                        .buttonStyle(ThemedButtonStyle())
                }
                Text(verbatim: "Si le portail refuse « macmoney:// », enregistrez une adresse https (par ex. https://localhost/macmoney) et mettez la même ici : vous collerez l'adresse affichée après l'autorisation.")
                    .font(theme.font(11)).foregroundStyle(p.registerSecondaryText.color)
            }
            step(2, "Donner la clé à Mac Money") {
                Text("Choisissez le fichier `.pem` téléchargé : la clé est rangée dans le Trousseau du Mac, pas dans les données de Mac Money. Vous pouvez ensuite supprimer le fichier.")
                HStack {
                    Button(keyInstalled ? "Changer la clé…" : "Choisir la clé…", action: chooseKey).buttonStyle(ThemedButtonStyle())
                    Text("Identifiant :").foregroundStyle(p.registerSecondaryText.color)
                    ThemedField(placeholder: "rempli d'après le nom du fichier", text: $appID).frame(width: 300)
                }
                if keyInstalled { Label("Clé enregistrée dans le Trousseau", systemImage: "checkmark.seal.fill").foregroundStyle(Color(red: 0.18, green: 0.62, blue: 0.31)) }
            }
            step(3, "Activer l'application en liant vos comptes") {
                Text("Sur le portail, « Activate by linking accounts » : choisissez KBC, Crelan… et autorisez vos comptes. Seuls ces comptes seront lisibles (mode gratuit, usage personnel).")
                HStack {
                    Button("Vérifier la configuration", action: verify).buttonStyle(ThemedButtonStyle()).disabled(!keyInstalled || busy)
                    if busy { ProgressView().controlSize(.small) }
                    if let check { Text(check).font(theme.font(12)) }
                }
            }
            if let error { Text(error).font(theme.font(12)).foregroundStyle(p.debit.color) }
        }
        .font(theme.font(12))
        .onChange(of: redirect) { _, v in UserDefaults.standard.set(v.trimmingCharacters(in: .whitespaces), forKey: BankSync.redirectKey) }
        .foregroundStyle(p.registerText.color)
    }

    private func step(_ n: Int, _ title: String, @ViewBuilder content: () -> some View) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Text("\(n)").font(theme.font(14, weight: .bold)).foregroundStyle(.white)
                .frame(width: 26, height: 26).background(Circle().fill(theme.accent.color))
            VStack(alignment: .leading, spacing: 6) {
                Text(title).font(theme.font(13, weight: .semibold))
                content()
            }
            .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func chooseKey() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.init(filenameExtension: "pem") ?? .data, .data]
        panel.directoryURL = FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first
        panel.prompt = "Utiliser cette clé"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            let pem = try String(contentsOf: url, encoding: .utf8)
            appID = try BankSync.installKey(pem: pem, fileName: url.lastPathComponent, applicationID: appID)
            keyInstalled = true
            error = nil
            onKeyInstalled()
        } catch {
            self.error = error.localizedDescription + (BankJWT.applicationID(fromFileName: url.lastPathComponent) == nil && appID.isEmpty
                ? " Indiquez l'identifiant de l'application (affiché sur le portail)." : "")
        }
    }

    private func verify() {
        busy = true; check = nil; error = nil
        Task {
            do {
                let app = try await BankSync.client().application()
                let active = app.active == true
                check = "\(app.name ?? "Application") · \(app.environment ?? "?") · \(active ? "active" : "pas encore active (étape 3)")"
                if let urls = app.redirect_urls, !urls.contains(redirect.trimmingCharacters(in: .whitespaces)) {
                    error = "L'adresse de retour ci-dessus n'est pas enregistrée sur le portail (enregistrées : \(urls.joined(separator: ", ")))."
                }
            } catch { self.error = error.localizedDescription }
            busy = false
        }
    }
}
