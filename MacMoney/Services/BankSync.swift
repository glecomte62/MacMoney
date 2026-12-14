import Foundation
import SwiftData

/// Synchronisation bancaire : réglages, liaisons, récupération des opérations vers « À valider ».
@MainActor
enum BankSync {
    nonisolated static let applicationIDKey = "enableBanking.applicationID"
    nonisolated static let redirectKey = "enableBanking.redirectURL"
    nonisolated static let defaultRedirect = "macmoney://enablebanking"

    enum SyncError: Error, LocalizedError {
        case notConfigured
        var errorDescription: String? { "Synchronisation non configurée : importez la clé de votre application Enable Banking." }
    }

    /// Tests : jamais la vraie clé ni la vraie banque (lire le Trousseau ferait attendre une autorisation de macOS).
    nonisolated static var isRunningTests: Bool { ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil }

    nonisolated static var applicationID: String {
        isRunningTests ? "" : (UserDefaults.standard.string(forKey: applicationIDKey) ?? "")
    }
    nonisolated static var redirectURL: String {
        let v = UserDefaults.standard.string(forKey: redirectKey) ?? ""
        return v.isEmpty ? defaultRedirect : v
    }

    static var isConfigured: Bool { !applicationID.isEmpty && BankKeychain.load(account: applicationID) != nil }

    static func client(transport: EnableBankingClient.Transport? = nil) throws -> EnableBankingClient {
        guard !applicationID.isEmpty, let pem = BankKeychain.load(account: applicationID) else { throw SyncError.notConfigured }
        var c = EnableBankingClient(applicationID: applicationID, key: try BankJWT.privateKey(pem: pem))
        if let transport { c.transport = transport }
        return c
    }

    /// Clé choisie par l'utilisateur : vérifiée, rangée dans le Trousseau ; l'id vient du nom du fichier s'il n'est pas donné.
    static func installKey(pem: String, fileName: String, applicationID given: String) throws -> String {
        _ = try BankJWT.privateKey(pem: pem)
        let id = given.trimmingCharacters(in: .whitespaces).isEmpty ? (BankJWT.applicationID(fromFileName: fileName) ?? "") : given.trimmingCharacters(in: .whitespaces).lowercased()
        guard !id.isEmpty else { throw BankJWT.KeyError.unsupported }
        try BankKeychain.save(pem: pem, account: id)
        UserDefaults.standard.set(id, forKey: applicationIDKey)
        return id
    }

    enum Consent: Equatable { case ok, expiresSoon(days: Int), expired }

    /// Dernier résumé reçu de la banque pour une liaison (sans montant), gardé entre deux lancements.
    nonisolated static func lastReceived(_ accountUID: String) -> String {
        UserDefaults.standard.string(forKey: "bankSync.lastReceived." + accountUID) ?? ""
    }

    static func consent(_ link: BankLink, today: Date = Date()) -> Consent {
        if link.needsReconnect { return .expired }
        guard let until = link.validUntil else { return .ok }
        if until <= today { return .expired }
        let days = Calendar.current.dateComponents([.day], from: today, to: until).day ?? 0
        return days <= 14 ? .expiresSoon(days: days) : .ok
    }

    /// Crée (ou met à jour) les liaisons après l'autorisation.
    static func link(session: EnableBankingClient.Session, choices: [String: Account], aspsp: EnableBankingClient.ASPSP,
                     context: ModelContext) throws -> Int {
        let until = BankStatement.date(session.access?.valid_until)
        var n = 0
        for remote in session.accounts {
            guard let account = choices[remote.uid] else { continue }
            let existing = try context.fetch(FetchDescriptor<BankLink>()).first { $0.accountUID == remote.uid || ($0.account?.persistentModelID == account.persistentModelID && $0.aspspName == aspsp.name) }
            let link = existing ?? {
                let l = BankLink(account: account, aspspName: aspsp.name, country: aspsp.country, sessionID: session.session_id, accountUID: remote.uid)
                context.insert(l)
                return l
            }()
            link.account = account
            link.sessionID = session.session_id
            link.accountUID = remote.uid
            link.label = remote.label
            link.validUntil = until
            link.needsReconnect = false
            link.lastError = ""
            n += 1
        }
        try context.save()
        return n
    }

    struct Outcome: Equatable {
        var account: String
        var added = 0
        var duplicates = 0
        var recognized = 0
        var inProgress = 0
        /// Ce que la banque a envoyé (sans montant), pour comprendre une opération absente.
        var received = ""
        var error: String?
    }

    /// Une banque peut comptabiliser une opération plusieurs jours après sa date : on relit les 10 derniers jours
    /// (les lignes déjà connues sont écartées).
    static let overlapDays = 10

    /// Une liaison : opérations depuis la dernière synchronisation (moins `overlapDays` ; 90 jours la première fois), soldes.
    static func sync(_ link: BankLink, client: EnableBankingClient, context: ModelContext, today: Date = Date()) async -> Outcome {
        var outcome = Outcome(account: link.account?.name ?? link.label)
        guard let account = link.account else { outcome.error = "Compte Mac Money supprimé."; return outcome }
        let first = link.lastSync == nil
        let from = Calendar.current.date(byAdding: .day, value: first ? -90 : -overlapDays, to: link.lastSync ?? today) ?? today
        do {
            let transactions = try await client.transactions(account: link.accountUID, from: from, longest: first)
            outcome.received = BankStatement.summary(transactions)
            if !isRunningTests {
                UserDefaults.standard.set(outcome.received + " — demandé depuis le " + Day.format(from),
                                          forKey: "bankSync.lastReceived." + link.accountUID)
            }
            let report = try ImportInbox.stage(BankStatement.lines(transactions), into: account, origin: .bank, context: context, now: today)
            outcome.added = report.added
            outcome.duplicates = report.duplicates
            outcome.recognized = report.recognized
            outcome.inProgress = report.inProgress
            if let balances = try? await client.balances(account: link.accountUID) {
                let ordered = BankStatement.ordered(balances)
                if let first = ordered.first {
                    link.bankBalanceCents = first.cents
                    link.bankBalanceDate = today
                    link.bankBalances = BankStatement.encode(ordered)
                }
            }
            link.lastSync = today
            link.lastError = ""
            link.needsReconnect = false
        } catch let e as EnableBankingClient.APIError {
            outcome.error = e.localizedDescription
            link.lastError = e.localizedDescription
            if e.isExpiredSession { link.needsReconnect = true }
        } catch {
            outcome.error = error.localizedDescription
            link.lastError = error.localizedDescription
        }
        try? context.save()
        return outcome
    }

    /// Toutes les liaisons valides ; une banque en erreur n'arrête pas les autres. Sauvegarde avant.
    static func syncAll(context: ModelContext, client: EnableBankingClient, today: Date = Date()) async -> [Outcome] {
        try? ImportInbox.backup(context: context, reason: "avant-synchronisation-bancaire")
        var out: [Outcome] = []
        for link in (try? context.fetch(FetchDescriptor<BankLink>())) ?? [] where consent(link, today: today) != .expired {
            out.append(await sync(link, client: client, context: context, today: today))
        }
        return out
    }

    static func message(_ outcomes: [Outcome]) -> String {
        guard !outcomes.isEmpty else { return "Aucun compte relié à synchroniser." }
        return outcomes.map { o in
            if let e = o.error { return "\(o.account) : \(e)" }
            var text = "\(o.account) : \(o.added) nouvelle(s) opération(s) dans « À valider »"
                + (o.duplicates > 0 ? " (\(o.duplicates) doublon(s) probable(s))" : "")
            if o.recognized > 0 { text += " ; \(o.recognized) déjà au registre, reliée(s) à la banque" }
            if o.inProgress > 0 { text += " ; dont \(o.inProgress) en cours (pas encore comptabilisée(s))" }
            if !o.received.isEmpty { text += "\n    (\(o.received))" }
            return text
        }.joined(separator: "\n")
    }

    /// Supprime la liaison (et la session côté Enable Banking si plus aucun compte ne l'utilise).
    static func unlink(_ link: BankLink, context: ModelContext, client: EnableBankingClient?) async {
        let session = link.sessionID
        context.delete(link)
        try? context.save()
        let others = ((try? context.fetch(FetchDescriptor<BankLink>())) ?? []).contains { $0.sessionID == session }
        if !others, let client { try? await client.deleteSession(session) }
    }
}
