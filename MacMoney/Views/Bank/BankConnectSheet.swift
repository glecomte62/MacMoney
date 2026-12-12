import AppKit
import SwiftData
import SwiftUI

/// Relier (ou reconnecter) : banque → autorisation dans le navigateur → comptes bancaires → comptes Mac Money.
struct BankConnectSheet: View {
    var reconnecting: BankLink?
    var onLinked: (Int) -> Void
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Environment(\.theme) private var theme
    @Query(sort: [SortDescriptor(\Account.order), SortDescriptor(\Account.name)]) private var accounts: [Account]

    enum Step { case bank, browser, accounts }
    @State private var step = Step.bank
    @State private var banks: [EnableBankingClient.ASPSP] = []
    @State private var search = ""
    @State private var chosen: EnableBankingClient.ASPSP?
    @State private var state = UUID().uuidString
    @State private var pasted = ""
    @State private var session: EnableBankingClient.Session?
    @State private var choices: [String: String] = [:]
    @State private var busy = false
    @State private var error: String?
    private let callback = BankCallback.shared

    var body: some View {
        let p = theme.palette
        VStack(alignment: .leading, spacing: 14) {
            ThemedTitle(text: reconnecting == nil ? "Relier un compte bancaire" : "Reconnecter \(reconnecting?.aspspName ?? "")")
            switch step {
            case .bank: bankStep
            case .browser: browserStep
            case .accounts: accountsStep
            }
            if let error { Text(error).font(theme.font(12)).foregroundStyle(p.debit.color).fixedSize(horizontal: false, vertical: true) }
            HStack {
                Spacer()
                if busy { ProgressView().controlSize(.small) }
                Button("Annuler") { dismiss() }.buttonStyle(ThemedButtonStyle()).keyboardShortcut(.cancelAction)
                switch step {
                case .bank:
                    Button("Ouvrir la page de la banque", action: authorize).buttonStyle(ThemedButtonStyle(prominent: true))
                        .disabled(chosen == nil || busy).keyboardShortcut(.defaultAction)
                case .browser:
                    Button("Continuer") { finish(pasted) }.buttonStyle(ThemedButtonStyle(prominent: true))
                        .disabled(pasted.isEmpty || busy).keyboardShortcut(.defaultAction)
                case .accounts:
                    Button("Relier", action: link).buttonStyle(ThemedButtonStyle(prominent: true))
                        .disabled(choices.values.allSatisfy(\.isEmpty)).keyboardShortcut(.defaultAction)
                }
            }
        }
        .font(theme.font(12))
        .foregroundStyle(p.registerText.color)
        .padding(22)
        .frame(width: 620)
        .themedSurface(.inspector)
        .task { await loadBanks() }
        .onChange(of: callback.url) { _, url in
            if let url, step == .browser { callback.url = nil; finish(url.absoluteString) }
        }
    }

    private var filtered: [EnableBankingClient.ASPSP] {
        let q = ImportPipeline.normalize(search)
        return q.isEmpty ? banks : banks.filter { ImportPipeline.normalize($0.name).contains(q) }
    }

    private var bankStep: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Choisissez votre banque (Belgique) :")
            ThemedField(placeholder: "Rechercher (KBC, Crelan…)", text: $search)
            List(filtered, selection: Binding(get: { chosen?.id }, set: { id in chosen = banks.first { $0.id == id } })) { b in
                HStack {
                    Image(systemName: "building.columns")
                    Text(b.name)
                    Spacer()
                    if let s = b.maximum_consent_validity { Text("autorisation \(s / 86_400) j").font(theme.font(11)).foregroundStyle(theme.palette.registerSecondaryText.color) }
                }
                .tag(b.id)
            }
            .frame(height: 220)
        }
    }

    private var browserStep: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("La page de \(chosen?.name ?? "la banque") est ouverte dans votre navigateur. Identifiez-vous et autorisez l'accès à vos comptes.")
            Text("Mac Money reprend la main automatiquement. Sinon, copiez l'adresse complète affichée par le navigateur à la fin et collez-la ici :")
                .foregroundStyle(theme.palette.registerSecondaryText.color)
            ThemedField(placeholder: "https://…?code=…&state=…", text: $pasted)
        }
    }

    private var accountsStep: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Comptes autorisés chez \(chosen?.name ?? "la banque") : associez chacun à un compte Mac Money.")
            Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 8) {
                ForEach(session?.accounts ?? []) { remote in
                    GridRow {
                        Text(remote.label.isEmpty ? remote.uid : remote.label).lineLimit(1)
                        Picker("", selection: Binding(get: { choices[remote.uid] ?? "" }, set: { choices[remote.uid] = $0 })) {
                            Text("Ne pas relier").tag("")
                            ForEach(accounts.filter { !$0.hidden }) { Text($0.name).tag($0.key) }
                        }
                        .labelsHidden().frame(width: 230)
                    }
                }
            }
            if session?.accounts.isEmpty == true {
                Text("Aucun compte reçu : en mode gratuit, seuls les comptes liés sur le portail (« Activate by linking accounts ») sont transmis.")
                    .foregroundStyle(theme.palette.debit.color)
            }
        }
    }

    private func loadBanks() async {
        if let r = reconnecting { chosen = .init(name: r.aspspName, country: r.country) }
        busy = true
        do {
            banks = try await BankSync.client().aspsps(country: "BE").sorted { $0.name.localizedCompare($1.name) == .orderedAscending }
            if let r = reconnecting { chosen = banks.first { $0.name == r.aspspName } ?? chosen }
        } catch { self.error = error.localizedDescription }
        busy = false
    }

    private func authorize() {
        guard let bank = chosen else { return }
        busy = true; error = nil
        Task {
            do {
                let days = max(1, min((bank.maximum_consent_validity ?? 7_776_000) / 86_400, 180)) - 1
                let until = Calendar.current.date(byAdding: .day, value: days, to: Date()) ?? Date()
                let url = try await BankSync.client().startAuthorization(aspsp: bank, validUntil: until, redirectURL: BankSync.redirectURL, state: state)
                step = .browser
                NSWorkspace.shared.open(url)
            } catch { self.error = error.localizedDescription }
            busy = false
        }
    }

    private func finish(_ text: String) {
        let r = EnableBankingClient.callback(text)
        if let e = r.error { error = "La banque a refusé ou annulé : \(e)"; return }
        guard let code = r.code else { error = "Adresse sans code d'autorisation : copiez l'adresse complète."; return }
        guard r.state == nil || r.state == state else { error = "Cette adresse ne correspond pas à cette demande : recommencez."; return }
        busy = true; error = nil
        Task {
            do {
                let s = try await BankSync.client().createSession(code: code)
                session = s
                for remote in s.accounts {
                    if let r = reconnecting, r.label == remote.label || s.accounts.count == 1, let key = r.account?.key { choices[remote.uid] = key; continue }
                    let iban = remote.account_id?.iban.map { $0.filter { !$0.isWhitespace } } ?? ""
                    if !iban.isEmpty, let a = accounts.first(where: { !$0.number.isEmpty && iban.hasSuffix($0.number.filter { $0.isNumber }) }) { choices[remote.uid] = a.key }
                }
                step = .accounts
            } catch { self.error = error.localizedDescription }
            busy = false
        }
    }

    private func link() {
        guard let session, let bank = chosen else { return }
        var map: [String: Account] = [:]
        for (uid, key) in choices where !key.isEmpty { map[uid] = accounts.first { $0.key == key } }
        do {
            let n = try BankSync.link(session: session, choices: map, aspsp: bank, context: context)
            onLinked(n)
            dismiss()
        } catch { self.error = error.localizedDescription }
    }
}
