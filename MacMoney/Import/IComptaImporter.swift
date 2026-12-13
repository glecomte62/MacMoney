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
        /// Lignes source non importées (compte inconnu ou date illisible) : bloquant.
        var droppedRows = 0
        /// Montants source illisibles : bloquant.
        var unparseableAmounts = 0
        /// Ventilations dont la catégorie n'existe pas dans le fichier : avertissement.
        var unknownCategoryRefs = 0
        /// Virements pointant vers une ventilation absente ou annulée : avertissement.
        var unlinkedTransfers = 0
        /// Virements depuis/vers une opération ventilée, ou en chaîne : non liés, avertissement.
        var splitTransfers = 0
        /// Opérations (useSumOfSplits = 0) dont les ventilations ont été ramenées au montant de l'opération : avertissement.
        var adjustedSplits = 0
        /// Virements dont les deux côtés sont dans le même compte : non liés (opérations simples), avertissement.
        var sameAccountTransfers = 0
        var sourceSplitCount = 0
        var importedSplitCount = 0
        /// Échéances reprises.
        var schedules = 0
        var isConsistent: Bool { lines.allSatisfy(\.isConsistent) && droppedRows == 0 && unparseableAmounts == 0 }
        var hasWarnings: Bool { unknownCategoryRefs > 0 || unlinkedTransfers > 0 || splitTransfers > 0 || adjustedSplits > 0 || sameAccountTransfers > 0 }
    }

    enum ImportError: Error, Equatable, LocalizedError {
        case notEmpty
        case inconsistent(Report)
        var errorDescription: String? {
            switch self {
            case .notEmpty: "La base contient déjà des données. Choisissez « Tout remplacer » pour réimporter."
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
        let hasData = try context.fetchCount(FetchDescriptor<Account>()) > 0
            || context.fetchCount(FetchDescriptor<Category>()) > 0
            || context.fetchCount(FetchDescriptor<Payee>()) > 0
        if hasData && !replaceExisting { throw ImportError.notEmpty }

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
        for t in try work.fetch(FetchDescriptor<Transaction>()) { work.delete(t) }
        for s in try work.fetch(FetchDescriptor<Split>()) { work.delete(s) }
        for a in try work.fetch(FetchDescriptor<Account>()) { work.delete(a) }
        for g in try work.fetch(FetchDescriptor<AccountGroup>()) { work.delete(g) }
        for c in try work.fetch(FetchDescriptor<Category>()) where c.parent == nil { work.delete(c) }
        for p in try work.fetch(FetchDescriptor<Payee>()) { work.delete(p) }
    }

    /// Lecture stricte et indépendante d'un montant source (« -84.2 ») en centimes ; nil si illisible.
    nonisolated static func sourceCents(_ raw: String?) -> Int? {
        guard let text = raw?.trimmingCharacters(in: .whitespacesAndNewlines),
              text.range(of: #"^[+-]?[0-9]+(\.[0-9]+)?$"#, options: .regularExpression) != nil,
              let value = Decimal(string: text, locale: Locale(identifier: "en_US_POSIX")) else { return nil }
        var scaled = value * 100
        var rounded = Decimal()
        NSDecimalRound(&rounded, &scaled, 0, .plain)
        guard rounded.magnitude < Decimal(Int.max / 2) else { return nil }
        return NSDecimalNumber(decimal: rounded).intValue
    }

    /// Côté source du contrôle, calculé à partir des lignes brutes seulement (aucune dépendance au code d'insertion).
    private struct SourceControl {
        var stats: [String: (count: Int, sum: Int)] = [:]
        var dropped = 0
        var unparseable = 0
        var unknownCategoryRefs = 0
        var splitCount = 0
    }

    private static func sourceControl(_ data: IComptaReader.Snapshot) -> SourceControl {
        var c = SourceControl()
        let accountIDs = Set(data.accounts.map(\.id))
        let categoryIDs = Set(data.categories.map(\.id))
        let splitsByTx = Dictionary(grouping: data.splits, by: \.transactionID)
        for row in data.transactions where status(row.status) != nil {
            guard accountIDs.contains(row.accountID) else { c.dropped += 1; continue }
            if Day.parseISO(row.date) == nil { c.dropped += 1 }
            let splits = splitsByTx[row.id] ?? []
            var amount = 0
            if row.useSumOfSplits && !splits.isEmpty {
                for s in splits {
                    if let v = sourceCents(s.amount) { amount += v } else { c.unparseable += 1 }
                    if let cat = s.categoryID, !categoryIDs.contains(cat) { c.unknownCategoryRefs += 1 }
                }
            } else {
                if let v = sourceCents(row.amount) { amount = v } else { c.unparseable += 1 }
                for s in splits {
                    if let cat = s.categoryID, !categoryIDs.contains(cat) { c.unknownCategoryRefs += 1 }
                }
            }
            // useSumOfSplits = 0, plusieurs ventilations toutes chiffrées mais d'une autre somme : une ventilation d'écart est ajoutée.
            let gapSplit = !row.useSumOfSplits && splits.count > 1 && splits.allSatisfy { $0.amount != nil }
                && sourceCents(row.amount).map { v in v != splits.reduce(0) { $0 + (sourceCents($1.amount) ?? 0) } } == true
            c.splitCount += max(splits.count, 1) + (gapSplit ? 1 : 0)
            c.stats[row.accountID, default: (0, 0)].count += 1
            c.stats[row.accountID, default: (0, 0)].sum += amount
        }
        return c
    }

    /// useSumOfSplits = 0 : iCompta affiche le montant de l'opération. Les ventilations sont ramenées à ce total :
    /// la première sans montant reçoit le reste, sinon une ventilation unique prend le total, sinon une
    /// ventilation d'écart (sans catégorie) est ajoutée.
    static func balanced(_ parts: [(Int, Category?, String)], nullAmount: [Bool], total: Int) -> [(Int, Category?, String)] {
        let gap = total - parts.reduce(0) { $0 + $1.0 }
        guard gap != 0 else { return parts }
        var out = parts
        if let i = nullAmount.firstIndex(of: true) {
            out[i].0 += gap
        } else if out.count == 1 {
            out[0].0 = total
        } else {
            out.append((gap, nil, "Écart avec le montant iCompta"))
        }
        return out
    }

    private struct Imported {
        var transaction: Transaction
        var date: Date
        var sortIndex: Int
        var singleCategory: Category?
        var isSingleSplit: Bool
    }

    private static func insert(_ data: IComptaReader.Snapshot, into work: ModelContext, today: Date) throws -> Report {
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
            let account = Account(name: a.name, kind: a.isPerson ? .other : kind(a.type),
                                  group: a.isPerson ? nil : groups[a.parentID], order: i)
            account.hidden = a.isPerson ? false : a.hidden
            // Titulaire : iCompta ne compte jamais ses opérations dans « Tous les comptes ».
            account.includedInTotal = a.isPerson ? false : a.includedInTotal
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
            cat.colorHex = IComptaCategoryImport.hex(fromICompta: c.color)
            work.insert(cat)
            categories[c.id] = cat
        }
        for c in data.categories { categories[c.id]?.parent = categories[c.parentID] }

        // Opérations et ventilations
        let splitsByTx = Dictionary(grouping: data.splits, by: \.transactionID)
        var txBySplitID: [String: Transaction] = [:]
        var splitModelByID: [String: Split] = [:]
        var imported: [Imported] = []
        imported.reserveCapacity(data.transactions.count)
        var skipped = 0
        let source = sourceControl(data)
        var corruptNext = testHookCorruptFirstAmount
        var adjusted = 0
        for row in data.transactions {
            guard let (st, planned) = status(row.status) else { skipped += 1; continue }
            guard let account = accounts[row.accountID], let date = Day.parseISO(row.date) else { continue }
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
            if parts.isEmpty {
                parts = [(Money.cents(decimalString: row.amount) ?? 0, nil, "")]
            } else if !row.useSumOfSplits {
                let total = Money.cents(decimalString: row.amount) ?? 0
                if parts.reduce(0, { $0 + $1.0 }) != total { adjusted += 1 }
                parts = balanced(parts, nullAmount: rows.map { $0.amount == nil }, total: total)
            }
            if corruptNext { parts[0].0 += 1; corruptNext = false }
            t.setSplits(parts)
            let models = t.orderedSplits
            for (i, s) in rows.enumerated() {
                txBySplitID[s.id] = t
                splitModelByID[s.id] = models[i]
            }
            imported.append(Imported(transaction: t, date: t.date, sortIndex: row.index,
                                     singleCategory: parts.count == 1 ? parts[0].1 : nil, isSingleSplit: parts.count == 1))
        }

        // Virements : seulement entre deux opérations à ventilation unique, sans chaîne.
        let splitByID = Dictionary(data.splits.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        var unlinked = 0, splitTransfers = 0, sameAccount = 0
        var sameAccountPairs = Set<String>()
        for s in data.splits {
            guard let linked = s.linkedSplitID, let a = txBySplitID[s.id] else { continue }
            guard let b = txBySplitID[linked], a !== b else { unlinked += 1; continue }
            if b.account !== a.account { splitModelByID[s.id]?.transferAccount = b.account }
            let target = splitByID[linked]
            let chained = target?.linkedSplitID != nil && target?.linkedSplitID != s.id
            if a.splits.count != 1 || b.splits.count != 1 || chained { splitTransfers += 1; continue }
            if b.account === a.account {
                if sameAccountPairs.insert([s.id, linked].sorted().joined(separator: "|")).inserted { sameAccount += 1 }
                continue
            }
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
            if item.transaction.isPlanned { continue }
            p.useCount += 1
            if item.isSingleSplit, let c = item.singleCategory { p.lastCategory = c }
        }

        // Contrôle : relecture depuis le contexte, regroupée par compte source.
        var count: [String: Int] = [:], sum: [String: Int] = [:], balance: [String: Int] = [:]
        var importedSplits = 0
        let limit = Day.normalize(today)
        for t in try work.fetch(FetchDescriptor<Transaction>()) {
            guard let key = t.account?.sourceID else { continue }
            let amount = t.splits.reduce(0) { $0 + $1.amountCents }
            count[key, default: 0] += 1
            importedSplits += t.splits.count
            sum[key, default: 0] += amount
            if t.date <= limit { balance[key, default: 0] += amount }
        }
        // Échéances : rang suivant d'iCompta (ses opérations prévues font partie de l'historique repris).
        let scheduleReport = try IComptaScheduleImport.insert(IComptaScheduleImport.specs(data).specs, accounts: accounts,
                                                              categories: categories, context: work) { spec, _ in spec.nextIndex }
        let lines: [Line] = data.accounts.compactMap { a in
            guard let account = accounts[a.id] else { return nil }
            let src = source.stats[a.id] ?? (0, 0)
            return Line(sourceAccountID: a.id, accountName: a.name, sourceCount: src.count,
                        importedCount: count[a.id] ?? 0, sourceSumCents: src.sum, importedSumCents: sum[a.id] ?? 0,
                        balanceTodayCents: account.openingBalanceCents + (balance[a.id] ?? 0))
        }
        return Report(lines: lines, skippedCanceled: skipped, categories: categories.count, payees: payees.count,
                      droppedRows: source.dropped, unparseableAmounts: source.unparseable,
                      unknownCategoryRefs: source.unknownCategoryRefs, unlinkedTransfers: unlinked,
                      splitTransfers: splitTransfers, adjustedSplits: adjusted, sameAccountTransfers: sameAccount, sourceSplitCount: source.splitCount,
                      importedSplitCount: importedSplits, schedules: scheduleReport.created)
    }
}
