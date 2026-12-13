import Foundation
import SwiftData

/// Du modèle vers les rapports : ventilations hors virements (sauf remboursements de prêts) et opérations prévues,
/// soldes, patrimoine.
@MainActor
enum ReportSource {
    /// Comptes pris en compte : ceux inclus dans le total.
    static func accounts(_ all: [Account]) -> [Account] { all.filter(\.includedInTotal) }

    static func entries(accounts: [Account], grouping: ReportGrouping = .main) -> [ReportEntry] {
        var result: [ReportEntry] = []
        for account in accounts {
            for t in account.transactions where !t.isPlanned {
                for s in t.splits {
                    if let other = s.transferAccount {
                        // Remboursement d'un prêt (capital versé au compte de prêt) : une vraie dépense, comptée
                        // du côté du compte qui paie ; déblocage d'un prêt et virements entre autres comptes exclus.
                        guard other.kind == .loan, account.kind != .loan, s.amountCents < 0 else { continue }
                        result.append(entry(s, t, account, grouping: grouping, fallback: Reports.loanRepayment))
                        continue
                    }
                    // Virement non lié (sans compte en face) : opération d'un groupe de virement sans catégorie.
                    if t.transferGroupID != nil && s.category == nil { continue }
                    result.append(entry(s, t, account, grouping: grouping))
                }
            }
        }
        return result
    }

    static func entry(_ s: Split, _ t: Transaction, _ account: Account, grouping: ReportGrouping = .main,
                      fallback: String? = nil) -> ReportEntry {
        guard let c = s.category else {
            if let fallback {
                return ReportEntry(date: t.date, amountCents: s.amountCents, kind: .expense, root: fallback, sub: nil,
                                   payee: t.payee, account: account.name)
            }
            let income = s.amountCents >= 0
            return ReportEntry(date: t.date, amountCents: s.amountCents, kind: income ? .income : .expense,
                               root: income ? Reports.uncategorizedIncome : Reports.uncategorized, sub: nil,
                               payee: t.payee, account: account.name)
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
                           payee: t.payee, account: account.name, parent: level == 1 ? root.name : nil)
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
        if account.hasLoanSchedule, let p = account.loanTerms?.parameters {
            let r = Amortization.schedule(p)
            if r.isUsable {
                let day = Day.calendar.date(byAdding: .day, value: -1, to: date) ?? date
                return -Amortization.remaining(r.installments, principalCents: p.principalCents, at: day)
            }
        }
        return account.openingBalanceCents + account.transactions.reduce(0) { !$1.isPlanned && $1.date < date ? $0 + $1.amountCents : $0 }
    }

    struct AccountLine: Identifiable {
        var name: String
        var key: String
        var start: Int
        var end: Int
        var id: String { key }
    }

    static func accountLines(_ accounts: [Account], month: ReportMonth) -> [AccountLine] {
        accounts.filter { !$0.hidden }
            .sorted { ($0.order, $0.name) < ($1.order, $1.name) }
            .map { AccountLine(name: $0.name, key: $0.key, start: balance($0, before: month.start), end: balance($0, before: month.end)) }
    }

    struct WealthPoint: Identifiable {
        var month: ReportMonth
        var cents: Int
        var id: Int { month.id }
    }

    /// Patrimoine (comptes inclus dans le total) en fin de chaque mois ; le mois en cours s'arrête à aujourd'hui.
    static func wealth(_ accounts: [Account], months: [ReportMonth], today: Date = Date()) -> [WealthPoint] {
        let limit = Day.calendar.date(byAdding: .day, value: 1, to: Day.normalize(today)) ?? today
        return months.map { m in
            let end = min(m.end, limit)
            return WealthPoint(month: m, cents: accounts.reduce(0) { $0 + balance($1, before: end) })
        }
    }
}
