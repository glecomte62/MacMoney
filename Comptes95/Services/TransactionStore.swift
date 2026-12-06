import Foundation
import SwiftData

struct TransactionDraft {
    struct Part: Equatable {
        var amountCents: Int
        var category: Category?
        var memo: String
        static func == (l: Part, r: Part) -> Bool {
            l.amountCents == r.amountCents && l.memo == r.memo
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

    var amountCents: Int { splits.reduce(0) { $0 + $1.amountCents } }
}

@MainActor
enum TransactionStore {
    static func create(_ draft: TransactionDraft, in account: Account, context: ModelContext) throws -> Transaction {
        let t = Transaction(account: account, date: draft.date, payee: draft.payee)
        context.insert(t)
        t.sortIndex = try nextSortIndex(account: account, date: t.date, context: context)
        apply(draft, to: t)
        if let other = draft.transferAccount {
            let group = UUID()
            t.transferGroupID = group
            let peer = Transaction(account: other, date: draft.date, payee: draft.payee)
            context.insert(peer)
            peer.sortIndex = try nextSortIndex(account: other, date: peer.date, context: context)
            peer.transferGroupID = group
            peer.memo = draft.memo
            peer.setSplits([(-draft.amountCents, nil, "")])
        }
        try notePayee(draft.payee, category: draft.splits.count == 1 ? draft.splits[0].category : nil, context: context)
        try context.save()
        return t
    }

    static func update(_ t: Transaction, with draft: TransactionDraft, context: ModelContext) throws {
        apply(draft, to: t)
        if let peer = try peer(of: t, context: context) {
            peer.date = Day.normalize(draft.date)
            peer.payee = draft.payee
            peer.setSplits([(-draft.amountCents, nil, "")])
        }
        try context.save()
    }

    static func delete(_ t: Transaction, context: ModelContext) throws {
        if let peer = try peer(of: t, context: context) { context.delete(peer) }
        context.delete(t)
        try context.save()
    }

    static func toggleCleared(_ t: Transaction) {
        switch t.status {
        case .none: t.status = .cleared
        case .cleared: t.status = .none
        case .reconciled: break
        }
    }

    static func peer(of t: Transaction, context: ModelContext) throws -> Transaction? {
        guard let group = t.transferGroupID else { return nil }
        let uid = t.uid
        let d = FetchDescriptor<Transaction>(predicate: #Predicate { $0.transferGroupID == group && $0.uid != uid })
        return try context.fetch(d).first
    }

    static func draft(from t: Transaction, context: ModelContext) -> TransactionDraft {
        TransactionDraft(date: t.date, payee: t.payee, number: t.number, method: t.method, memo: t.memo,
                         status: t.status,
                         splits: t.orderedSplits.map { .init(amountCents: $0.amountCents, category: $0.category, memo: $0.memo) },
                         transferAccount: (try? peer(of: t, context: context))?.account)
    }

    // MARK: - Interne

    private static func apply(_ d: TransactionDraft, to t: Transaction) {
        t.date = Day.normalize(d.date)
        t.payee = d.payee
        t.number = d.number
        t.method = d.method
        t.memo = d.memo
        t.status = d.status
        t.setSplits(d.splits.map { ($0.amountCents, d.transferAccount == nil ? $0.category : nil, $0.memo) })
    }

    private static func nextSortIndex(account: Account, date: Date, context: ModelContext) throws -> Int {
        let id = account.persistentModelID
        let day = Day.normalize(date)
        var d = FetchDescriptor<Transaction>(predicate: #Predicate { $0.account?.persistentModelID == id && $0.date == day },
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
