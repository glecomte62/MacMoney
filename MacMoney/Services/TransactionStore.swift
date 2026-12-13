import Foundation
import SwiftData

struct TransactionDraft {
    struct Part: Equatable, Identifiable {
        /// Identité pour l'édition (ignorée par `==`).
        var id: UUID = UUID()
        var amountCents: Int
        var category: Category?
        var memo: String
        /// Autre côté mémorisé sur la ventilation (opération importée, virement non lié). Conservé tant que
        /// la catégorie reste vide ; l'éditeur l'efface quand une catégorie est choisie.
        var transferAccount: Account? = nil
        static func == (l: Part, r: Part) -> Bool {
            l.amountCents == r.amountCents && l.memo == r.memo
                && l.transferAccount?.persistentModelID == r.transferAccount?.persistentModelID
                && l.category?.persistentModelID == r.category?.persistentModelID
        }
    }

    var date: Date
    var payee: String
    var number: String
    var method: String
    var memo: String
    var status: TransactionStatus
    var splits: [Part]
    /// Virement : compte de l'autre côté (une seule ventilation, sans catégorie).
    var transferAccount: Account?
    /// Catégorie saisie mais pas encore créée ; résolue (et créée) par `TransactionStore` à l'enregistrement.
    var pendingCategoryPath: String?
    /// Compter dans les rapports (voir `Transaction.countsInReports`) ; nil = règle automatique.
    var countsInReports: Bool? = nil

    var amountCents: Int { splits.reduce(0) { $0 + $1.amountCents } }
}

@MainActor
enum TransactionStore {
    enum StoreError: Error, Equatable, LocalizedError {
        case transferToSelf, transferNeedsSingleSplit, peerReconciled
        var errorDescription: String? {
            switch self {
            case .transferToSelf: "Un virement doit aller vers un autre compte."
            case .transferNeedsSingleSplit: "Un virement ne peut pas être ventilé."
            case .peerReconciled: "L'autre côté de ce virement est rapproché ; modifiez-le d'abord depuis son compte."
            }
        }
    }

    private static func validate(_ draft: TransactionDraft, account: Account) throws {
        guard let other = draft.transferAccount else { return }
        if other.persistentModelID == account.persistentModelID { throw StoreError.transferToSelf }
        if draft.splits.count != 1 { throw StoreError.transferNeedsSingleSplit }
    }

    /// Crée la catégorie en attente (dans la transaction protégée par le rollback de l'appelant).
    private static func resolvingPending(_ draft: TransactionDraft, context: ModelContext) throws -> TransactionDraft {
        guard let path = draft.pendingCategoryPath, draft.splits.count == 1, draft.transferAccount == nil else { return draft }
        var d = draft
        d.splits[0].category = try CategoryPath.resolve(path, in: context, create: true)
        d.pendingCategoryPath = nil
        return d
    }

    static func create(_ original: TransactionDraft, in account: Account, sourceID: String? = nil, context: ModelContext) throws -> Transaction {
        try validate(original, account: account)
        do {
            let draft = try resolvingPending(original, context: context)
            let index = try nextSortIndex(account: account, date: draft.date, excluding: nil, context: context)
            let t = Transaction(account: account, date: draft.date, payee: draft.payee)
            context.insert(t)
            t.sortIndex = index
            t.sourceID = sourceID
            apply(draft, to: t)
            if let other = draft.transferAccount {
                let group = UUID()
                t.transferGroupID = group
                try makePeer(of: t, in: other, group: group, draft: draft, context: context)
            }
            try notePayee(draft.payee, category: draft.splits.count == 1 ? draft.splits[0].category : nil, context: context)
            try context.save()
            return t
        } catch {
            context.rollback()
            throw error
        }
    }

typealias GeneratedPart = (amountCents: Int, category: Category?, transfer: Account?, memo: String)

    /// Opération créée par une échéance (prévue ou réelle), éventuellement ventilée ; la première ventilation vers
    /// un autre compte crée l'opération en face (même état prévu).
    static func createGenerated(date: Date, payee: String, memo: String, number: String, method: String,
                                parts: [GeneratedPart], in account: Account, planned: Bool, sourceID: String?,
                                context: ModelContext) throws -> Transaction {
        do {
            let day = Day.normalize(date)
            let t = Transaction(account: account, date: day, payee: payee)
            context.insert(t)
            t.sortIndex = try nextSortIndex(account: account, date: day, excluding: t.uid, context: context)
            t.memo = memo; t.number = number; t.method = method
            t.isPlanned = planned
            t.sourceID = sourceID
            t.setSplits(parts.map { ($0.amountCents, $0.transfer == nil ? $0.category : nil, $0.memo) })
            for (split, part) in zip(t.orderedSplits, parts) { split.transferAccount = part.transfer }
            if let other = parts.lazy.compactMap(\.transfer).first, other.persistentModelID != account.persistentModelID {
                let amount = parts.filter { $0.transfer?.persistentModelID == other.persistentModelID }.reduce(0) { $0 + $1.amountCents }
                let group = UUID()
                t.transferGroupID = group
                let peer = Transaction(account: other, date: day, payee: payee)
                context.insert(peer)
                peer.sortIndex = try nextSortIndex(account: other, date: day, excluding: peer.uid, context: context)
                peer.transferGroupID = group
                peer.memo = memo; peer.method = method
                peer.isPlanned = planned
                peer.setSplits([(-amount, nil, "")])
            }
            try context.save()
            return t
        } catch {
            context.rollback()
            throw error
        }
    }

    static func update(_ t: Transaction, with original: TransactionDraft, context: ModelContext,
                       allowReconciledPeer: Bool = false) throws {
        if let account = t.account { try validate(original, account: account) }
        do {
            let draft = try resolvingPending(original, context: context)
            if !allowReconciledPeer, let peer = try peer(of: t, context: context), peer.status == .reconciled {
                let target = draft.transferAccount
                let altered = target == nil
                    || target?.persistentModelID != peer.account?.persistentModelID
                    || -draft.amountCents != peer.amountCents
                    || Day.normalize(draft.date) != peer.date
                if altered { throw StoreError.peerReconciled }
            }
            let dateChanged = Day.normalize(draft.date) != t.date
            let payeeChanged = CategoryPath.key(draft.payee) != CategoryPath.key(t.payee)
            apply(draft, to: t)
            if dateChanged, let account = t.account {
                t.sortIndex = try nextSortIndex(account: account, date: t.date, excluding: t.uid, context: context)
            }
            let existing = try peer(of: t, context: context)
            if let target = draft.transferAccount {
                if let peer = existing {
                    let moved = peer.account?.persistentModelID != target.persistentModelID
                    peer.account = target
                    syncPeer(peer, from: t, draft: draft)
                    if moved || dateChanged {
                        peer.sortIndex = try nextSortIndex(account: target, date: peer.date, excluding: peer.uid, context: context)
                    }
                } else {
                    let group = UUID()
                    t.transferGroupID = group
                    try makePeer(of: t, in: target, group: group, draft: draft, context: context)
                }
            } else if let peer = existing {
                context.delete(peer)
                t.transferGroupID = nil
            }
            if payeeChanged {
                try notePayee(draft.payee, category: draft.splits.count == 1 ? draft.splits[0].category : nil, context: context)
            }
            try context.save()
        } catch {
            context.rollback()
            throw error
        }
    }

    static func delete(_ t: Transaction, context: ModelContext, allowReconciledPeer: Bool = false) throws {
        do {
            if let peer = try peer(of: t, context: context) {
                if peer.status == .reconciled && !allowReconciledPeer { throw StoreError.peerReconciled }
                context.delete(peer)
            }
            context.delete(t)
            try context.save()
        } catch {
            context.rollback()
            throw error
        }
    }

    static func toggleCleared(_ t: Transaction) {
        switch t.status {
        case .none: t.status = .cleared
        case .cleared: t.status = .none
        case .reconciled: break
        }
    }

    /// L'opération telle qu'elle existe maintenant dans `context`, relue par son identifiant ; nil si elle a été
    /// supprimée (même sans enregistrement). Ne dépend pas de l'état d'un objet déjà en main.
    static func live(uid: UUID, context: ModelContext) throws -> Transaction? {
        var d = FetchDescriptor<Transaction>(predicate: #Predicate { $0.uid == uid })
        d.fetchLimit = 1
        return try context.fetch(d).first
    }

    static func peer(of t: Transaction, context: ModelContext) throws -> Transaction? {
        guard let group = t.transferGroupID else { return nil }
        let uid = t.uid
        let d = FetchDescriptor<Transaction>(predicate: #Predicate { $0.transferGroupID == group && $0.uid != uid })
        return try context.fetch(d).first
    }

    static func draft(from t: Transaction, context: ModelContext) -> TransactionDraft {
        let peerAccount = (try? peer(of: t, context: context))?.account
        let linked = peerAccount != nil
        return TransactionDraft(date: t.date, payee: t.payee, number: t.number, method: t.method, memo: t.memo,
                         status: t.status,
                         splits: t.orderedSplits.map {
                             .init(amountCents: $0.amountCents, category: $0.category, memo: $0.memo,
                                   transferAccount: linked ? nil : $0.transferAccount)
                         },
                         transferAccount: peerAccount, countsInReports: t.countsInReports)
    }

    // MARK: - Interne

    private static func apply(_ d: TransactionDraft, to t: Transaction) {
        t.date = Day.normalize(d.date)
        t.payee = d.payee
        t.number = d.number
        t.method = d.method
        t.memo = d.memo
        t.status = d.status
        t.countsInReports = d.countsInReports
        t.setSplits(d.splits.map { ($0.amountCents, d.transferAccount == nil ? $0.category : nil, $0.memo) })
        // Le compte de l'autre côté suit le virement lié ; sinon il n'est gardé que si la catégorie reste vide.
        for (split, part) in zip(t.orderedSplits, d.splits) {
            split.transferAccount = d.transferAccount ?? (part.category == nil ? part.transferAccount : nil)
        }
    }

    private static func syncPeer(_ peer: Transaction, from t: Transaction, draft: TransactionDraft) {
        peer.date = t.date
        peer.payee = draft.payee
        peer.number = draft.number
        peer.method = draft.method
        peer.memo = draft.memo
        peer.countsInReports = draft.countsInReports
        peer.setSplits([(-draft.amountCents, nil, "")])
    }

    private static func makePeer(of t: Transaction, in other: Account, group: UUID, draft: TransactionDraft,
                                 context: ModelContext) throws {
        let index = try nextSortIndex(account: other, date: t.date, excluding: nil, context: context)
        let peer = Transaction(account: other, date: t.date, payee: draft.payee)
        context.insert(peer)
        peer.sortIndex = index
        peer.transferGroupID = group
        syncPeer(peer, from: t, draft: draft)
    }

    private static func nextSortIndex(account: Account, date: Date, excluding uid: UUID?, context: ModelContext) throws -> Int {
        let id = account.persistentModelID
        let day = Day.normalize(date)
        let skip = uid ?? UUID()
        var d = FetchDescriptor<Transaction>(
            predicate: #Predicate { $0.account?.persistentModelID == id && $0.date == day && $0.uid != skip },
            sortBy: [SortDescriptor(\.sortIndex, order: .reverse)])
        d.fetchLimit = 1
        return ((try context.fetch(d).first?.sortIndex) ?? -1) + 1
    }

    private static func notePayee(_ name: String, category: Category?, context: ModelContext) throws {
        let trimmed = name.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return }
        let key = CategoryPath.key(trimmed)
        let existing = try context.fetch(FetchDescriptor<Payee>()).first { CategoryPath.key($0.name) == key }
        let payee = existing ?? { let p = Payee(name: trimmed); context.insert(p); return p }()
        payee.useCount += 1
        if let category { payee.lastCategory = category }
    }
}
