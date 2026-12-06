import Foundation
import SwiftData

@MainActor
enum IComptaImporter {
    struct Line: Identifiable, Equatable {
        var id: String { sourceAccountID }
        var sourceAccountID: String
        var accountName: String
        var sourceCount: Int
        var importedCount: Int
        var sourceSumCents: Int
        var importedSumCents: Int
        var balanceTodayCents: Int
        var isConsistent: Bool { sourceCount == importedCount && sourceSumCents == importedSumCents }
    }

    struct Report: Equatable {
        var lines: [Line]
        var skippedCanceled: Int
        var categories: Int
        var payees: Int
        var isConsistent: Bool { lines.allSatisfy(\.isConsistent) }
    }

    enum ImportError: Error, Equatable, LocalizedError {
        case notEmpty
        case inconsistent(Report)
        var errorDescription: String? {
            switch self {
            case .notEmpty: "La base contient déjà des comptes. Choisissez « Tout remplacer » pour réimporter."
            case .inconsistent: "Le contrôle a trouvé des écarts : rien n'a été importé."
            }
        }
    }

    /// Tests uniquement : fausse le premier montant pour vérifier l'annulation.
    static var testHookCorruptFirstAmount = false

    /// Importe dans un contexte dédié (sans enregistrement automatique), enregistré seulement si le
    /// contrôle passe. Le contexte de l'appelant n'est jamais modifié avant la réussite.
    static func run(source: URL, context: ModelContext, replaceExisting: Bool, today: Date = Date()) throws -> Report {
        let data = try IComptaReader.read(source)
        let hasAccounts = try context.fetchCount(FetchDescriptor<Account>()) > 0
        if hasAccounts && !replaceExisting { throw ImportError.notEmpty }

        let work = ModelContext(context.container)
        work.autosaveEnabled = false
        let report: Report
        do {
            if replaceExisting { try deleteAll(work) }
            report = try insert(data, into: work, today: today)
            guard report.isConsistent else { throw ImportError.inconsistent(report) }
            try work.save()
        } catch {
            work.rollback()
            throw error
        }
        context.processPendingChanges()
        return report
    }

    // MARK: - Conversion

    static func kind(_ type: String?) -> AccountKind {
        switch type {
        case "ICAccountType.CheckingAccount": .checking
        case "ICAccountType.SavingsAccount": .savings
        case "ICAccountType.CreditCardAccount": .creditCard
        case "ICAccountType.LoanAccount": .loan
        case "ICAccountType.InvestmentAccount": .investment
        default: .other
        }
    }

    /// nil = opération annulée (non importée).
    static func status(_ raw: String) -> (TransactionStatus, planned: Bool)? {
        switch raw {
        case "ICTransactionStatus.ClearedStatus": (.cleared, false)
        case "ICTransactionStatus.LockedStatus": (.reconciled, false)
        case "ICTransactionStatus.PlannedStatus": (.none, true)
        case "ICTransactionStatus.CanceledStatus": nil
        default: (.none, false)
        }
    }

    /// Suppression dans le contexte dédié (enregistrée avec l'import, ou annulée avec lui).
    /// Les suppressions en cascade emportent opérations, ventilations et sous-catégories.
    private static func deleteAll(_ work: ModelContext) throws {
        for a in try work.fetch(FetchDescriptor<Account>()) { work.delete(a) }
        for g in try work.fetch(FetchDescriptor<AccountGroup>()) { work.delete(g) }
        for c in try work.fetch(FetchDescriptor<Category>()) where c.parent == nil { work.delete(c) }
        for p in try work.fetch(FetchDescriptor<Payee>()) { work.delete(p) }
    }

    private struct Imported {
        var transaction: Transaction
        var date: Date
        var sortIndex: Int
        var singleCategory: Category?
        var isSingleSplit: Bool
    }

    private static func insert(_ data: IComptaReader.Data, into work: ModelContext, today: Date) throws -> Report {
        // Groupes et comptes
        var groups: [String: AccountGroup] = [:]
        for g in data.groups {
            let group = AccountGroup(name: g.name, order: g.index)
            group.sourceID = g.id
            work.insert(group)
            groups[g.id] = group
        }
        var accounts: [String: Account] = [:]
        for (i, a) in data.accounts.enumerated() {
            let account = Account(name: a.name, kind: kind(a.type), group: groups[a.parentID], order: i)
            account.hidden = a.hidden
            account.includedInTotal = a.includedInTotal
            account.comment = a.comment ?? ""
            account.number = a.number ?? ""
            if let w = Money.cents(decimalString: a.warningBalance), w != 0 { account.warningBalanceCents = w }
            account.sourceID = a.id
            work.insert(account)
            accounts[a.id] = account
        }

        // Catégories (deux passes : création puis parents)
        var categories: [String: Category] = [:]
        for c in data.categories {
            let cat = Category(name: c.name, kind: (c.income && !c.expense) ? .income : .expense)
            cat.order = c.index
            cat.sourceID = c.id
            work.insert(cat)
            categories[c.id] = cat
        }
        for c in data.categories { categories[c.id]?.parent = categories[c.parentID] }

        // Opérations et ventilations
        let splitsByTx = Dictionary(grouping: data.splits, by: \.transactionID)
        var txBySplitID: [String: Transaction] = [:]
        var imported: [Imported] = []
        imported.reserveCapacity(data.transactions.count)
        var skipped = 0
        var sourceStats: [String: (count: Int, sum: Int)] = [:]
        var corruptNext = testHookCorruptFirstAmount
        for row in data.transactions {
            guard let account = accounts[row.accountID], let date = Day.parseISO(row.date) else { continue }
            guard let (st, planned) = status(row.status) else { skipped += 1; continue }
            let t = Transaction(account: account, date: date, payee: row.name)
            work.insert(t)
            t.valueDate = row.valueDate.flatMap(Day.parseISO)
            t.memo = row.comment ?? ""
            t.number = row.number ?? ""
            t.method = row.type ?? ""
            t.sortIndex = row.index
            t.status = st
            t.isPlanned = planned
            t.sourceID = row.id
            let rows = (splitsByTx[row.id] ?? []).sorted { $0.index < $1.index }
            var parts: [(Int, Category?, String)] = rows.map {
                (Money.cents(decimalString: $0.amount) ?? 0, $0.categoryID.flatMap { categories[$0] }, $0.comment ?? "")
            }
            if parts.isEmpty { parts = [(Money.cents(decimalString: row.amount) ?? 0, nil, "")] }
            let sourceSum = parts.reduce(0) { $0 + $1.0 }
            if corruptNext { parts[0].0 += 1; corruptNext = false }
            t.setSplits(parts)
            for s in rows { txBySplitID[s.id] = t }
            sourceStats[row.accountID, default: (0, 0)].count += 1
            sourceStats[row.accountID, default: (0, 0)].sum += sourceSum
            imported.append(Imported(transaction: t, date: t.date, sortIndex: row.index,
                                     singleCategory: parts.count == 1 ? parts[0].1 : nil, isSingleSplit: parts.count == 1))
        }

        // Virements
        for s in data.splits {
            guard let linked = s.linkedSplitID, let a = txBySplitID[s.id], let b = txBySplitID[linked],
                  a !== b else { continue }
            let group = a.transferGroupID ?? b.transferGroupID ?? UUID()
            a.transferGroupID = group
            b.transferGroupID = group
        }

        // Bénéficiaires : un par nom distinct, catégorie de la dernière opération à ventilation unique catégorisée.
        imported.sort { ($0.date, $0.sortIndex) < ($1.date, $1.sortIndex) }
        var payees: [String: Payee] = [:]
        for item in imported where !item.transaction.payee.isEmpty {
            let name = item.transaction.payee
            let key = CategoryPath.key(name)
            let p: Payee
            if let existing = payees[key] { p = existing } else {
                p = Payee(name: name)
                work.insert(p)
                payees[key] = p
            }
            p.useCount += 1
            if item.isSingleSplit, let c = item.singleCategory { p.lastCategory = c }
        }

        // Contrôle : relecture depuis le contexte, regroupée par compte source.
        var count: [String: Int] = [:], sum: [String: Int] = [:], balance: [String: Int] = [:]
        let limit = Day.normalize(today)
        for t in try work.fetch(FetchDescriptor<Transaction>()) {
            guard let key = t.account?.sourceID else { continue }
            let amount = t.splits.reduce(0) { $0 + $1.amountCents }
            count[key, default: 0] += 1
            sum[key, default: 0] += amount
            if t.date <= limit { balance[key, default: 0] += amount }
        }
        let lines: [Line] = data.accounts.compactMap { a in
            guard let account = accounts[a.id] else { return nil }
            let src = sourceStats[a.id] ?? (0, 0)
            return Line(sourceAccountID: a.id, accountName: a.name, sourceCount: src.count,
                        importedCount: count[a.id] ?? 0, sourceSumCents: src.sum, importedSumCents: sum[a.id] ?? 0,
                        balanceTodayCents: account.openingBalanceCents + (balance[a.id] ?? 0))
        }
        return Report(lines: lines, skippedCanceled: skipped, categories: categories.count, payees: payees.count)
    }
}
