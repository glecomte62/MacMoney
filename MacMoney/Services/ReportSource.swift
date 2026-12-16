import Foundation
import SwiftData

/// Du modèle vers les rapports : ventilations hors virements (sauf remboursements de prêts) et opérations prévues,
/// soldes, patrimoine.
@MainActor
enum ReportSource {
    /// Comptes pris en compte : ceux inclus dans le total.
    static func accounts(_ all: [Account]) -> [Account] { all.filter(\.includedInTotal) }

    /// `loaded` : opérations déjà chargées par `realTransactions` (rapport complet), sinon chargées ici.
    static func entries(accounts: [Account], grouping: ReportGrouping = .main,
                        loaded: [PersistentIdentifier: [Transaction]]? = nil) -> [ReportEntry] {
        var result: [ReportEntry] = []
        // Comptes de prêt ignorés (capital emprunté à l'ouverture, contreparties) : les remboursements sont
        // comptés du côté du compte qui paie.
        let byAccount = loaded ?? realTransactions(of: accounts.filter { $0.kind != .loan })
        for account in accounts where account.kind != .loan {
            for t in byAccount[account.persistentModelID] ?? [] where t.countsInReports != false {
                for s in t.splits {
                    if let other = s.transferAccount {
                        // Compté (choix de la fiche ou règle) : seulement du côté qui paie, jamais deux fois.
                        guard s.amountCents < 0, t.countsInReports ?? countsByDefault(s, account: account) else { continue }
                        let fallback = other.kind == .loan && s.amountCents < 0 ? Reports.loanRepayment : Reports.transfers
                        result.append(entry(s, t, account, grouping: grouping, fallback: fallback))
                        continue
                    }
                    // Virement non lié (sans compte en face) : opération d'un groupe de virement sans catégorie.
                    if t.transferGroupID != nil && s.category == nil {
                        if t.countsInReports == true, s.amountCents < 0 { result.append(entry(s, t, account, grouping: grouping, fallback: Reports.transfers)) }
                        continue
                    }
                    result.append(entry(s, t, account, grouping: grouping))
                }
            }
        }
        return result
    }

    /// Opérations réelles (non prévues) des comptes, ventilations comprises, chargées en une seule requête :
    /// lire `account.transactions` puis `t.splits` faisait une lecture de la base par opération.
    static func realTransactions(of accounts: [Account]) -> [PersistentIdentifier: [Transaction]] {
        let ids = Set(accounts.map(\.persistentModelID))
        var result: [PersistentIdentifier: [Transaction]] = [:]
        guard !ids.isEmpty else { return result }
        var d = FetchDescriptor<Transaction>(predicate: #Predicate { !$0.isPlanned })
        d.relationshipKeyPathsForPrefetching = [\.splits]
        if let context = accounts.first?.modelContext, let all = try? context.fetch(d) {
            for t in all {
                guard let id = t.account?.persistentModelID, ids.contains(id) else { continue }
                result[id, default: []].append(t)
            }
            return result
        }
        for a in accounts { result[a.persistentModelID] = a.transactions.filter { !$0.isPlanned } }
        return result
    }

    /// Règle automatique pour une ventilation de virement : seul le remboursement d'un prêt (capital versé au compte
    /// de prêt) compte, comme une dépense du compte qui paie ; déblocage d'un prêt et virements entre comptes exclus.
    static func countsByDefault(_ s: Split, account: Account) -> Bool {
        guard let other = s.transferAccount else { return true }
        return other.kind == .loan && account.kind != .loan && s.amountCents < 0
    }

    /// Même règle, pour la fiche de saisie (virement pas encore enregistré).
    static func transferCountsByDefault(from account: Account, to other: Account?, amountCents: Int) -> Bool {
        guard let other else { return false }
        return other.kind == .loan && account.kind != .loan && amountCents < 0
    }

    static func entry(_ s: Split, _ t: Transaction, _ account: Account, grouping: ReportGrouping = .main,
                      fallback: String? = nil) -> ReportEntry {
        var e = baseEntry(s, t, account, grouping: grouping, fallback: fallback)
        e.isRefund = t.isRefund
        e.transactionUID = t.uid
        return e
    }

    private static func baseEntry(_ s: Split, _ t: Transaction, _ account: Account, grouping: ReportGrouping,
                                  fallback: String?) -> ReportEntry {
        guard let c = s.category else {
            let name = fallback ?? Reports.uncategorized
            return ReportEntry(date: t.date, amountCents: s.amountCents, kind: s.amountCents >= 0 ? .income : .expense,
                               root: name, sub: nil, payee: t.payee, account: account.name, path: [name])
        }
        var chain: [Category] = [c]
        var p = c.parent
        var guardCount = 0
        while let current = p, guardCount < 30 { chain.insert(current, at: 0); p = current.parent; guardCount += 1 }
        let root = chain[0]
        // Par sous-catégorie : la ligne est la sous-catégorie de premier niveau (ou la principale employée seule).
        let level = grouping == .sub && chain.count > 1 ? 1 : 0
        let line = chain[level]
        let sub = chain.count > level + 1 ? chain.dropFirst(level + 1).map(\.name).joined(separator: " › ") : nil
        let kind: CategoryKind = chain.contains { $0.kind == .income } ? .income : .expense
        return ReportEntry(date: t.date, amountCents: s.amountCents, kind: kind, root: line.name, sub: sub,
                           payee: t.payee, account: account.name, parent: level == 1 ? root.name : nil,
                           path: chain.map(\.name))
    }

    /// Ordre d'affichage de l'arbre : parcours des catégories (ordre, nom), clé = chemin « A › B ».
    static func treeOrder(_ all: [Category]) -> [String: Int] {
        var result: [String: Int] = [:]
        func visit(_ cats: [Category], _ prefix: [String]) {
            for c in cats.sorted(by: { ($0.order, $0.name) < ($1.order, $1.name) }) {
                let path = prefix + [c.name]
                let key = path.joined(separator: " › ")
                if result[key] == nil { result[key] = result.count }
                if path.count < 30 { visit(c.children, path) }
            }
        }
        visit(all.filter { $0.parent == nil }, [])
        return result
    }

    /// Couleur et symbole de chaque catégorie par chemin « A › B ».
    static func treeStyle(_ all: [Category]) -> (colors: [String: UInt32], symbols: [String: String]) {
        var colors: [String: UInt32] = [:], symbols: [String: String] = [:]
        for c in all {
            let key = c.path
            if let hex = c.displayColorHex { colors[key] = hex }
            symbols[key] = c.displaySymbol
        }
        return (colors, symbols)
    }

    /// Catégories qui forment les lignes du rapport selon le regroupement (couleurs et icônes).
    static func lineCategories(_ all: [Category], grouping: ReportGrouping) -> [Category] {
        let roots = all.filter { $0.parent == nil }
        guard grouping == .sub else { return roots }
        return roots.sorted { ($0.order, $0.name) < ($1.order, $1.name) }.flatMap { r in
            r.children.isEmpty ? [r] : r.children.sorted { ($0.order, $0.name) < ($1.order, $1.name) }
        }
    }

    /// Solde du compte au début du jour `date` (opérations antérieures, prévues exclues) ; prêt avec tableau :
    /// − capital restant dû à cette date.
    static func balance(_ account: Account, before date: Date) -> Int {
        balances(account, before: [date])[0]
    }

    /// Soldes du compte au début de chacun des jours `dates`, en un seul passage sur ses opérations
    /// (le patrimoine sur 12 mois relisait toutes les opérations de chaque compte douze fois).
    /// `real` : opérations non prévues du compte déjà chargées (sinon `account.transactions`).
    static func balances(_ account: Account, before dates: [Date], real: [Transaction]? = nil) -> [Int] {
        if account.hasLoanSchedule, let p = account.loanTerms?.parameters {
            let r = Amortization.schedule(p)
            if r.isUsable {
                return dates.map { date in
                    let day = Day.calendar.date(byAdding: .day, value: -1, to: date) ?? date
                    return -Amortization.remaining(r.installments, principalCents: p.principalCents, at: day)
                }
            }
        }
        var result = Array(repeating: account.openingBalanceCents, count: dates.count)
        for t in real ?? account.transactions where !t.isPlanned {
            let date = t.date, amount = t.amountCents
            for i in dates.indices where date < dates[i] { result[i] += amount }
        }
        return result
    }

    struct AccountLine: Identifiable {
        var name: String
        var key: String
        var start: Int
        var end: Int
        var id: String { key }
    }

    /// `archived` : groupes d'archives (masqués de l'Accueil), dont les comptes ne sont pas listés.
    static func accountLines(_ accounts: [Account], month: ReportMonth, archived: (String) -> Bool = { _ in false },
                             loaded: [PersistentIdentifier: [Transaction]]? = nil) -> [AccountLine] {
        accounts.filter { a in !a.hidden && !(a.group.map { archived($0.name) } ?? false) }
            .sorted { ($0.order, $0.name) < ($1.order, $1.name) }
            .map { a in
                let b = balances(a, before: [month.start, month.end], real: loaded.map { $0[a.persistentModelID] ?? [] })
                return AccountLine(name: a.name, key: a.key, start: b[0], end: b[1])
            }
            // Comptes vides au début comme à la fin (anciens comptes) : sans intérêt dans le rapport.
            .filter { $0.start != 0 || $0.end != 0 }
    }

    struct WealthPoint: Identifiable {
        var month: ReportMonth
        var cents: Int
        var id: Int { month.id }
    }

    /// Patrimoine (comptes inclus dans le total) en fin de chaque mois ; le mois en cours s'arrête à aujourd'hui.
    static func wealth(_ accounts: [Account], months: [ReportMonth], today: Date = Date(),
                       loaded: [PersistentIdentifier: [Transaction]]? = nil) -> [WealthPoint] {
        let limit = Day.calendar.date(byAdding: .day, value: 1, to: Day.normalize(today)) ?? today
        let ends = months.map { min($0.end, limit) }
        var totals = Array(repeating: 0, count: months.count)
        for a in accounts {
            for (i, b) in balances(a, before: ends, real: loaded.map { $0[a.persistentModelID] ?? [] }).enumerated() { totals[i] += b }
        }
        return months.indices.map { WealthPoint(month: months[$0], cents: totals[$0]) }
    }
}
