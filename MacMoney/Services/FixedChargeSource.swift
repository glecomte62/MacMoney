import Foundation
import SwiftData

/// Charges fixes : du modèle vers le calcul, et enregistrement des saisies.
@MainActor
enum FixedChargeSource {
    struct Result {
        var year: Int
        var charges: [FixedCharge]
        var grid: [FixedCharges.Key: FixedCharges.Cell]
        var summaries: [FixedCharges.MonthSummary]
        var account: Account?
        var monthlyDeposit: Int
        var movements: [String: Transaction]
    }

    static func charges(_ context: ModelContext) throws -> [FixedCharge] {
        try context.fetch(FetchDescriptor<FixedCharge>()).sorted { ($0.kind == .monthly ? 0 : 1, $0.order, $0.name) < ($1.kind == .monthly ? 0 : 1, $1.order, $1.name) }
    }

    static func setup(year: Int, context: ModelContext, create: Bool = false) throws -> FixedChargeYear? {
        if let y = try context.fetch(FetchDescriptor<FixedChargeYear>(predicate: #Predicate { $0.year == year })).first {
            if y.accountKey.isEmpty, let key = try defaultAccountKey(year: year, context: context) { y.accountKey = key }
            return y
        }
        guard create else { return nil }
        let y = FixedChargeYear(year: year)
        y.accountKey = try defaultAccountKey(year: year, context: context) ?? ""
        context.insert(y)
        return y
    }

    /// Compte des frais fixes proposé : celui de l'année précédente, sinon un compte courant dont le nom contient
    /// « factures », sinon « frais fixes » (un livret « frais fixes annuels » ne passe qu'en dernier).
    static func defaultAccountKey(year: Int, context: ModelContext) throws -> String? {
        let previous = year - 1
        if let p = try context.fetch(FetchDescriptor<FixedChargeYear>(predicate: #Predicate { $0.year == previous })).first,
           !p.accountKey.isEmpty {
            return p.accountKey
        }
        let accounts = try context.fetch(FetchDescriptor<Account>()).sorted { ($0.order, $0.name) < ($1.order, $1.name) }
        let byKind = accounts.sorted { ($0.kind == .checking ? 0 : 1) < ($1.kind == .checking ? 0 : 1) }
        for word in ["factures", "frais fixes"] {
            if let a = byKind.first(where: { CategoryPath.key($0.name).contains(word) }) { return a.key }
        }
        return nil
    }

    static func movements(_ account: Account, year: Int) -> [FixedCharges.Movement] {
        let start = Day.make(year, 1, 1), end = Day.make(year + 1, 1, 1)
        return account.transactions.filter { !$0.isPlanned && $0.date >= start && $0.date < end }.map { t in
            let cat = t.splits.count == 1 ? t.splits.first?.category.map { CategoryPath.normalizedKey($0.path) } : nil
            return FixedCharges.Movement(id: t.uid.uuidString, date: t.date, amountCents: t.amountCents, payee: t.payee,
                                         memo: t.memo, categoryKey: cat)
        }
    }

    static func movement(_ t: Transaction) -> FixedCharges.Movement {
        let cat = t.splits.count == 1 ? t.splits.first?.category.map { CategoryPath.normalizedKey($0.path) } : nil
        return FixedCharges.Movement(id: t.uid.uuidString, date: t.date, amountCents: t.amountCents, payee: t.payee,
                                     memo: t.memo, categoryKey: cat, account: t.account?.name ?? "")
    }

    /// Débits de tous les comptes autour du mois, classés pour relier `c` à la main (voir `FixedCharges.candidates`).
    static func candidates(_ c: FixedCharge, year: Int, month: Int, context: ModelContext, margin: Int = 10) throws -> [FixedCharges.Movement] {
        let cal = Day.calendar
        let start = cal.date(byAdding: .day, value: -margin, to: Day.make(year, month, 1))!
        let end = cal.date(byAdding: .day, value: margin, to: ReportMonth(year: year, month: month).end)!
        let all = try context.fetch(FetchDescriptor<Transaction>(predicate: #Predicate {
            !$0.isPlanned && $0.amountCents < 0 && $0.date >= start && $0.date < end }))
        return FixedCharges.candidates(c.data, movements: all.map(movement), year: year, month: month, margin: margin)
    }

    /// Relie la charge du mois à une opération (nil : retour au rapprochement automatique).
    static func setLink(_ c: FixedCharge, year: Int, month: Int, transactionUID: UUID?, context: ModelContext) throws {
        let existing = c.months.first { $0.year == year && $0.month == month }
        if let uid = transactionUID {
            let m = existing ?? {
                let n = FixedChargeMonth(charge: c, year: year, month: month)
                context.insert(n)
                return n
            }()
            m.transactionUID = uid
            m.actualCents = nil
            m.notDue = false
        } else if let existing {
            context.delete(existing)
        }
        try context.save()
    }

    static func compute(year: Int, context: ModelContext, today: Date = Date()) throws -> Result {
        let charges = try charges(context)
        let setup = try setup(year: year, context: context)
        let account = setup.flatMap { s in s.accountKey.isEmpty ? nil : try? context.fetch(FetchDescriptor<Account>()).first { $0.key == s.accountKey } }
        var overrides: [FixedCharges.Key: FixedCharges.Override] = [:]
        var linkedByID: [String: Transaction] = [:]
        for c in charges {
            for m in c.months where m.year == year {
                var o = FixedCharges.Override(actualCents: m.actualCents, notDue: m.notDue)
                if let uid = m.transactionUID, let t = try TransactionStore.live(uid: uid, context: context) {
                    o.linked = movement(t)
                    o.linkedElsewhere = t.account?.persistentModelID != account?.persistentModelID
                    linkedByID[t.uid.uuidString] = t
                }
                overrides[.init(charge: c.uid.uuidString, month: m.month)] = o
            }
        }
        let data = charges.map(\.data)
        let moves = account.map { movements($0, year: year) } ?? []
        let grid = FixedCharges.grid(data, movements: moves, overrides: overrides, year: year, today: today)
        var starts: [Int: Int] = [:]
        var ends: [Int: Int] = [:]
        if let account {
            let now = ReportMonth(containing: today)
            // Tous les soldes de l'année en un seul passage sur les opérations du compte.
            let months = (1...12).map { ReportMonth(year: year, month: $0) }
            let b = ReportSource.balances(account, before: months.map(\.start) + months.map(\.end))
            for (i, m) in months.enumerated() {
                if m <= now { starts[i + 1] = b[i] }
                if m < now { ends[i + 1] = b[12 + i] }
            }
        }
        let summaries = FixedCharges.summaries(data, grid: grid, year: year, opening: setup?.openingCents ?? 0,
                                               deposits: setup?.deposits ?? [:], startBalances: starts,
                                               endBalances: ends, today: today)
        let byID = Dictionary((account?.transactions ?? []).map { ($0.uid.uuidString, $0) }, uniquingKeysWith: { a, _ in a })
            .merging(linkedByID, uniquingKeysWith: { a, _ in a })
        return Result(year: year, charges: charges, grid: grid, summaries: summaries, account: account,
                      monthlyDeposit: FixedCharges.monthlyDeposit(data), movements: byID)
    }

    /// Montant saisi (nil = retour au rapprochement automatique) ou « non due ».
    static func setOverride(_ c: FixedCharge, year: Int, month: Int, actualCents: Int?, notDue: Bool, context: ModelContext) throws {
        let existing = c.months.first { $0.year == year && $0.month == month }
        if actualCents == nil && !notDue {
            if let existing { context.delete(existing) }
        } else {
            let m = existing ?? {
                let n = FixedChargeMonth(charge: c, year: year, month: month)
                context.insert(n)
                return n
            }()
            m.actualCents = notDue ? nil : actualCents
            m.notDue = notDue
            m.transactionUID = nil
        }
        try context.save()
    }
}
