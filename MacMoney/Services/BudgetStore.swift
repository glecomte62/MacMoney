import Foundation
import SwiftData

/// Écritures du budget : enveloppes, réglages, mise de côté d'un mois terminé.
@MainActor
enum BudgetStore {
    enum StoreError: Error, Equatable, LocalizedError {
        case duplicateCategory, sameAccount, nothingToSave, invalidCap
        var errorDescription: String? {
            switch self {
            case .duplicateCategory: "Cette catégorie a déjà une enveloppe."
            case .sameAccount: "Choisissez deux comptes différents pour la mise de côté."
            case .nothingToSave: "Le montant à mettre de côté doit être positif."
            case .invalidCap: "Le plafond doit être supérieur à 0."
            }
        }
    }

    enum MonthStatus: Equatable {
        case open
        case saved(cents: Int, date: Date, uid: UUID)
        case skipped
    }

    static func envelopes(context: ModelContext) throws -> [BudgetEnvelope] {
        try context.fetch(FetchDescriptor<BudgetEnvelope>(sortBy: [SortDescriptor(\.order)]))
    }

    /// Ajoute une enveloppe ; crée les réglages au besoin (début du budget = mois de `today`).
    @discardableResult
    static func add(category: Category, capCents: Int, context: ModelContext, today: Date = Date()) throws -> BudgetEnvelope {
        guard capCents > 0 else { throw StoreError.invalidCap }
        let all = try envelopes(context: context)
        if all.contains(where: { $0.category?.persistentModelID == category.persistentModelID }) {
            throw StoreError.duplicateCategory
        }
        _ = try setup(context: context, today: today)
        let e = BudgetEnvelope(category: category, monthlyCents: capCents, order: (all.map(\.order).max() ?? -1) + 1)
        context.insert(e)
        try save(context)
        return e
    }

    static func remove(_ e: BudgetEnvelope, context: ModelContext) throws {
        context.delete(e)
        try save(context)
    }

    static func setCap(_ e: BudgetEnvelope, cents: Int, context: ModelContext) throws {
        guard cents > 0 else { throw StoreError.invalidCap }
        e.monthlyCents = cents
        try save(context)
    }

    static func move(from source: IndexSet, to destination: Int, context: ModelContext) throws {
        var list = try envelopes(context: context)
        list.move(fromOffsets: source, toOffset: destination)
        for (i, e) in list.enumerated() where e.order != i { e.order = i }
        try save(context)
    }

    /// Enveloppes dont la catégorie a été supprimée.
    static func purgeOrphans(context: ModelContext) throws {
        let orphans = try envelopes(context: context).filter { $0.category == nil }
        guard !orphans.isEmpty else { return }
        orphans.forEach(context.delete)
        try save(context)
    }

    /// Réglages (créés au premier appel : début = mois de `today`, compte de départ = premier compte courant inclus).
    static func setup(context: ModelContext, today: Date = Date()) throws -> BudgetSetup {
        if let s = try context.fetch(FetchDescriptor<BudgetSetup>()).first { return s }
        let m = ReportMonth(containing: today)
        let s = BudgetSetup(startYear: m.year, startMonth: m.month)
        let accounts = try context.fetch(FetchDescriptor<Account>(sortBy: [SortDescriptor(\.order), SortDescriptor(\.name)]))
        s.fromAccountKey = accounts.first { $0.kind == .checking && $0.includedInTotal && !$0.hidden }?.key
        context.insert(s)
        try save(context)
        return s
    }

    static func status(month: ReportMonth, context: ModelContext) throws -> MonthStatus {
        guard let m = try record(month, context: context) else { return .open }
        if m.skipped { return .skipped }
        guard let uid = m.transactionUID, let t = try TransactionStore.live(uid: uid, context: context) else { return .open }
        return .saved(cents: m.savedCents, date: t.date, uid: uid)
    }

    /// Crée le virement de mise de côté (non pointé) puis mémorise le mois ; tout ou rien.
    @discardableResult
    static func saveAside(month: ReportMonth, amountCents: Int, from: Account, to: Account, date: Date,
                          context: ModelContext) throws -> Transaction {
        guard amountCents > 0 else { throw StoreError.nothingToSave }
        guard from.persistentModelID != to.persistentModelID else { throw StoreError.sameAccount }
        let draft = TransactionDraft(date: Day.normalize(date), payee: "Épargne budget", number: "", method: "",
                                     memo: "Épargne budget \(month.label)", status: .none,
                                     splits: [.init(amountCents: -amountCents, category: nil, memo: "")],
                                     transferAccount: to)
        let t = try TransactionStore.create(draft, in: from, context: context)
        do {
            let m = try record(month, context: context) ?? {
                let n = BudgetMonth(year: month.year, month: month.month); context.insert(n); return n
            }()
            m.transactionUID = t.uid
            m.savedCents = amountCents
            m.skipped = false
            try context.save()
            return t
        } catch {
            context.rollback()
            try? TransactionStore.delete(t, context: context)
            throw error
        }
    }

    static func skip(month: ReportMonth, context: ModelContext) throws {
        let m = try record(month, context: context) ?? {
            let n = BudgetMonth(year: month.year, month: month.month); context.insert(n); return n
        }()
        m.skipped = true
        try save(context)
    }

    static func unskip(month: ReportMonth, context: ModelContext) throws {
        guard let m = try record(month, context: context) else { return }
        m.skipped = false
        try save(context)
    }

    private static func record(_ month: ReportMonth, context: ModelContext) throws -> BudgetMonth? {
        let y = month.year, mo = month.month
        return try context.fetch(FetchDescriptor<BudgetMonth>(predicate: #Predicate { $0.year == y && $0.month == mo })).first
    }

    private static func save(_ context: ModelContext) throws {
        do { try context.save() } catch { context.rollback(); throw error }
    }
}
