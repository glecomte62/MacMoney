import Foundation
import SwiftData

/// Boîte « À valider » : met les lignes importées en attente, puis les valide, les rapproche ou les ignore.
@MainActor
enum ImportInbox {
    struct StageReport: Equatable {
        var added = 0
        var alreadyKnown = 0
        var duplicates = 0
        var matches = 0
        /// Lignes reconnues dans le registre (déjà saisies) et reliées à la banque.
        var recognized = 0
        /// Lignes ajoutées encore « en cours » à la banque.
        var inProgress = 0
    }

    enum InboxError: Error, LocalizedError {
        case noAccount, matchGone
        var errorDescription: String? {
            switch self {
            case .noAccount: "Cette ligne n'est plus rattachée à un compte."
            case .matchGone: "L'opération proposée pour le rapprochement n'existe plus."
            }
        }
    }

    /// Sauvegarde de la base avant un import (sans effet pour une base en mémoire).
    static func backup(context: ModelContext, reason: String) throws {
        guard let store = context.container.configurations.first?.url, store.path != "/dev/null",
              FileManager.default.fileExists(atPath: store.path) else { return }
        _ = try Backup.run(storeURL: store, reason: reason)
    }

    static func stage(_ lines: [ImportLine], into account: Account, origin: PendingOrigin, context: ModelContext,
                      now: Date = Date()) throws -> StageReport {
        var report = StageReport()
        // Lignes « en cours » encore à valider : remplacées par l'état que la banque donne maintenant (annulées,
        // comptabilisées ou toujours en cours) ; bénéficiaire et catégorie retouchés sont conservés.
        var edits: [String: (payee: String, category: String)] = [:]
        if origin == .bank {
            for p in account.pendingTransactions where p.state == .pending && ImportPipeline.isInProgressFingerprint(p.fingerprint) {
                edits[p.fingerprint] = (p.payee, p.categoryText)
                context.delete(p)
            }
            if !edits.isEmpty { try context.save() }
        }
        report.recognized = try relinkPending(account, context: context)
        let existing = existingEntries(account)
        let known = Set(account.pendingTransactions.map(\.fingerprint))
        let rules = try context.fetch(FetchDescriptor<ImportRule>(sortBy: [SortDescriptor(\.order)])).filter(\.enabled).map(\.data)
        var lastByKey: [String: String] = [:]
        for p in try context.fetch(FetchDescriptor<Payee>()) {
            if let c = p.lastCategory { lastByKey[CategoryPath.key(p.name)] = c.path }
        }
        let result = ImportPipeline.run(lines, existing: existing, knownFingerprints: known, rules: rules,
                                        lastCategory: { lastByKey[CategoryPath.key($0)] })
        report.alreadyKnown = result.alreadyKnown
        let byUID = Dictionary(account.transactions.map { ($0.uid, $0) }, uniquingKeysWith: { a, _ in a })
        do {
            for link in result.links {
                byUID[link.uid]?.sourceID = link.fingerprint
                report.recognized += 1
            }
            for proposal in result.proposals {
                let p = PendingTransaction(account: account, proposal: proposal, origin: origin, importedAt: now)
                if let e = edits[proposal.fingerprint] { p.payee = e.payee; p.categoryText = e.category }
                context.insert(p)
                report.added += 1
                if proposal.duplicateUID != nil { report.duplicates += 1 }
                if proposal.matchUID != nil { report.matches += 1 }
                if proposal.line.isPending { report.inProgress += 1 }
            }
            try context.save()
        } catch {
            context.rollback()
            throw error
        }
        return report
    }

    static func existingEntries(_ account: Account) -> [ImportPipeline.Existing] {
        account.transactions.map {
            ImportPipeline.Existing(uid: $0.uid, date: $0.date, amountCents: $0.amountCents, payee: $0.payee,
                                    sourceID: $0.sourceID, isUncleared: $0.status == .none, isPlanned: $0.isPlanned)
        }
    }

    /// Lignes « À valider » qui correspondent en fait à une opération déjà au registre : l'opération est reliée
    /// (elle reçoit l'empreinte) et la ligne disparaît. Renvoie leur nombre.
    @discardableResult
    static func relinkPending(_ account: Account, context: ModelContext) throws -> Int {
        let existing = existingEntries(account)
        let byUID = Dictionary(account.transactions.map { ($0.uid, $0) }, uniquingKeysWith: { a, _ in a })
        var used = Set<UUID>()
        var n = 0
        for p in account.pendingTransactions.filter({ $0.state == .pending }).sorted(by: { $0.date < $1.date }) {
            guard let twin = ImportPipeline.recognized(date: p.date, amountCents: p.amountCents, payees: [p.rawPayee, p.payee],
                                                       existing: existing, used: used),
                  let t = byUID[twin.uid] else { continue }
            used.insert(twin.uid)
            t.sourceID = p.fingerprint
            context.delete(p)
            n += 1
        }
        guard n > 0 else { return 0 }
        do { try context.save() } catch { context.rollback(); throw error }
        return n
    }

    /// Entre au registre, pointée, avec l'empreinte comme identifiant d'origine.
    @discardableResult
    static func validate(_ p: PendingTransaction, context: ModelContext) throws -> Transaction {
        guard let account = p.account else { throw InboxError.noAccount }
        let amount = p.amountCents
        let entry = RegisterEntry(date: p.date, number: "", payee: p.payee.isEmpty ? p.rawPayee : p.payee,
                                  category: p.categoryText, memo: p.memo,
                                  debit: amount < 0 ? Money.format(-amount) : "", credit: amount > 0 ? Money.format(amount) : "",
                                  status: .cleared)
        let draft = try entry.draft(account: account, context: context)
        let t = try TransactionStore.create(draft, in: account, sourceID: p.fingerprint, context: context)
        context.delete(p)
        do { try context.save() } catch { context.rollback(); throw error }
        return t
    }

    /// Fusion avec l'opération saisie à la main ou prévue (échéance, plan de paiement) : elle reçoit l'empreinte et
    /// passe pointée ; une opération prévue est validée à la date réelle du débit.
    static func reconcile(_ p: PendingTransaction, context: ModelContext) throws {
        guard let uid = p.matchUID, let t = try TransactionStore.live(uid: uid, context: context) else { throw InboxError.matchGone }
        if t.isPlanned {
            t.date = Day.normalize(p.date)
            try ScheduleEngine.validate(t, context: context)
        }
        t.sourceID = p.fingerprint
        if t.status == .none { t.status = .cleared }
        context.delete(p)
        do { try context.save() } catch { context.rollback(); throw error }
    }

    static func ignore(_ p: PendingTransaction, context: ModelContext) throws {
        p.state = .ignored
        do { try context.save() } catch { context.rollback(); throw error }
    }

    /// Valide les lignes sans doublon probable ni rapprochement proposé ; renvoie leur nombre.
    @discardableResult
    static func validateAll(_ account: Account, context: ModelContext) throws -> Int {
        let ready = account.pendingTransactions
            .filter { $0.state == .pending && $0.duplicateUID == nil && $0.matchUID == nil }
            .sorted { $0.date < $1.date }
        for p in ready { try validate(p, context: context) }
        return ready.count
    }

    /// Applique une règle aux lignes en attente qui lui correspondent ; renvoie leur nombre.
    @discardableResult
    static func apply(_ rule: ImportRule, context: ModelContext) throws -> Int {
        guard rule.enabled else { return 0 }
        var count = 0
        let all = try context.fetch(FetchDescriptor<PendingTransaction>()).filter { $0.state == .pending }
        for p in all {
            let line = ImportLine(date: p.date, amountCents: p.amountCents, payee: p.rawPayee, memo: p.memo)
            let pattern = ImportPipeline.normalize(rule.pattern)
            guard !pattern.isEmpty, ImportPipeline.normalize(line.payee + " " + line.memo).contains(pattern) else { continue }
            let r = ImportPipeline.applyRules(line, rules: [rule.data], lastCategory: { _ in nil })
            p.payee = r.payee
            if !r.categoryText.isEmpty { p.categoryText = r.categoryText }
            count += 1
        }
        do { try context.save() } catch { context.rollback(); throw error }
        return count
    }
}
