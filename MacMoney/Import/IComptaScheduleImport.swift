import Foundation
import SwiftData

/// Échéances d'iCompta : deux échéances dont les ventilations sont liées forment un virement, gardé comme une
/// seule échéance (ventilation vers l'autre compte) ; l'opération en face est créée à chaque occurrence.
@MainActor
enum IComptaScheduleImport {
    struct Part: Equatable { var amountCents: Int; var categoryID: String?; var transferAccountID: String?; var memo: String }
    struct Spec: Equatable {
        var sourceID: String; var accountID: String; var payee: String; var memo: String; var number: String; var method: String
        var first: Date; var unit: RecurrenceUnit; var every: Int; var count: Int?; var nextIndex: Int; var parts: [Part]
    }

    struct Report: Equatable {
        var created = 0
        var alreadyPresent = 0
        /// Échéances dont le compte n'existe pas dans Mac Money.
        var missingAccount = 0
        /// Échéances illisibles (date, unité) ou vides.
        var unreadable = 0
    }

    nonisolated static func message(_ r: Report) -> String {
        var parts: [String] = []
        parts.append(r.created == 0 ? "Aucune nouvelle échéance" : "\(r.created) échéance(s) reprise(s) d'iCompta")
        if r.alreadyPresent > 0 { parts.append("\(r.alreadyPresent) déjà présente(s)") }
        if r.missingAccount > 0 { parts.append("\(r.missingAccount) ignorée(s) : compte absent de Mac Money") }
        if r.unreadable > 0 { parts.append("\(r.unreadable) illisible(s)") }
        return parts.joined(separator: ", ") + "."
    }

    /// Échéances à créer (pur) ; `unreadable` compte les lignes écartées.
    nonisolated static func specs(_ data: IComptaReader.Snapshot) -> (specs: [Spec], unreadable: Int) {
        let scheduleByID = Dictionary(data.schedules.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        let splitsBySchedule = Dictionary(grouping: data.scheduleSplits, by: \.transactionID)
        let splitByID = Dictionary(data.scheduleSplits.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        func cents(_ s: IComptaReader.SplitRow) -> Int { Money.cents(decimalString: s.amount) ?? 0 }

        // Côté gardé de chaque paire : le plus de ventilations, sinon celui qui débite, sinon le plus petit identifiant.
        func keeps(_ a: String, over b: String, linkedA: IComptaReader.SplitRow) -> Bool {
            let na = splitsBySchedule[a]?.count ?? 0, nb = splitsBySchedule[b]?.count ?? 0
            if na != nb { return na > nb }
            let ca = cents(linkedA)
            if ca != 0 { return ca < 0 }
            return a < b
        }

        var dropped = Set<String>()          // ventilations portées par l'autre côté
        var transferTarget: [String: String] = [:]   // ventilation gardée → compte en face
        for s in data.scheduleSplits {
            guard let linkedID = s.linkedSplitID, let other = splitByID[linkedID],
                  let mine = scheduleByID[s.transactionID], let theirs = scheduleByID[other.transactionID],
                  mine.id != theirs.id, mine.accountID != theirs.accountID else { continue }
            if keeps(mine.id, over: theirs.id, linkedA: s) {
                transferTarget[s.id] = theirs.accountID
                dropped.insert(other.id)
            }
        }

        var out: [Spec] = []
        var unreadable = 0
        for row in data.schedules {
            let rows = (splitsBySchedule[row.id] ?? []).filter { !dropped.contains($0.id) }.sorted { $0.index < $1.index }
            let hadSplits = !(splitsBySchedule[row.id] ?? []).isEmpty
            if rows.isEmpty { if !hadSplits { unreadable += 1 }; continue }   // côté porté par l'autre échéance : normal
            guard let first = Day.parseISO(row.date), let unit = RecurrenceUnit(iCompta: row.frequencyUnit) else { unreadable += 1; continue }
            let parts = rows.map { Part(amountCents: cents($0), categoryID: transferTarget[$0.id] == nil ? $0.categoryID : nil,
                                        transferAccountID: transferTarget[$0.id], memo: $0.comment ?? "") }
            out.append(Spec(sourceID: row.id, accountID: row.accountID, payee: row.name, memo: row.comment ?? "",
                            number: row.number ?? "", method: row.type ?? "", first: first, unit: unit,
                            every: max(0, row.frequency), count: row.frequency <= 0 ? nil : row.numberOfOccurrences,
                            nextIndex: max(0, row.nextOccurrence), parts: parts))
        }
        return (out, unreadable)
    }

    /// Crée les échéances ; `nextIndex` choisit le rang de départ. Renvoie le rapport (sans enregistrer).
    static func insert(_ specs: [Spec], accounts: [String: Account], categories: [String: Category],
                       context: ModelContext, nextIndex: (Spec, Recurrence) -> Int) throws -> Report {
        var report = Report()
        let existing = Set(try context.fetch(FetchDescriptor<ScheduledTransaction>()).compactMap(\.sourceID))
        for spec in specs {
            if existing.contains(spec.sourceID) { report.alreadyPresent += 1; continue }
            guard let account = accounts[spec.accountID] else { report.missingAccount += 1; continue }
            let s = ScheduledTransaction(account: account, payee: spec.payee, firstDate: spec.first)
            context.insert(s)
            s.memo = spec.memo; s.number = spec.number; s.method = spec.method
            s.unit = spec.unit; s.every = spec.every; s.count = spec.count
            s.sourceID = spec.sourceID
            s.setSplits(spec.parts.map { p in
                let transfer = p.transferAccountID.flatMap { accounts[$0] }
                return (p.amountCents, p.categoryID.flatMap { categories[$0] }, transfer, p.memo)
            })
            s.nextIndex = nextIndex(spec, s.recurrence)
            report.created += 1
        }
        return report
    }

    /// Base déjà en service : comptes retrouvés par identifiant iCompta puis par nom, catégories par identifiant
    /// puis par chemin ; prochaine occurrence = la première à partir d'aujourd'hui (les passées sont déjà
    /// dans les comptes). Puis les opérations prévues sont créées.
    static func merge(source: URL, context: ModelContext, today: Date = Date()) throws -> Report {
        let data = try IComptaReader.read(source)
        let (specs, unreadable) = specs(data)
        let localAccounts = try context.fetch(FetchDescriptor<Account>())
        var accounts: [String: Account] = [:]
        for row in data.accounts {
            if let a = localAccounts.first(where: { $0.sourceID == row.id })
                ?? localAccounts.first(where: { CategoryPath.key($0.name) == CategoryPath.key(row.name) }) {
                accounts[row.id] = a
            }
        }
        let localCategories = try context.fetch(FetchDescriptor<Category>())
        let rowsByID = Dictionary(data.categories.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        func path(_ id: String) -> String {
            var names: [String] = []
            var current = rowsByID[id]
            var guardCount = 0
            while let c = current, guardCount < 30 { names.insert(c.name, at: 0); current = rowsByID[c.parentID]; guardCount += 1 }
            return names.joined(separator: " › ")
        }
        var categories: [String: Category] = [:]
        for row in data.categories {
            let key = CategoryPath.normalizedKey(path(row.id))
            if let c = localCategories.first(where: { $0.sourceID == row.id })
                ?? localCategories.first(where: { CategoryPath.normalizedKey($0.path) == key }) {
                categories[row.id] = c
            }
        }
        do {
            var report = try insert(specs, accounts: accounts, categories: categories, context: context) { _, r in
                r.firstIndex(onOrAfter: today)
            }
            report.unreadable = unreadable
            try context.save()
            try ScheduleEngine.generateAll(context: context, today: today)
            return report
        } catch {
            context.rollback()
            throw error
        }
    }
}
