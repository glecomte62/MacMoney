import Foundation
import SwiftData

/// Du modèle vers les rapports : ventilations hors virements et opérations prévues, soldes, patrimoine.
@MainActor
enum ReportSource {
    /// Comptes pris en compte : ceux inclus dans le total.
    static func accounts(_ all: [Account]) -> [Account] { all.filter(\.includedInTotal) }

    static func entries(accounts: [Account]) -> [ReportEntry] {
        var result: [ReportEntry] = []
        for account in accounts {
            for t in account.transactions where !t.isPlanned {
                for s in t.splits where s.transferAccount == nil {
                    // Virement non lié (sans compte en face) : opération d'un groupe de virement sans catégorie.
                    if t.transferGroupID != nil && s.category == nil { continue }
                    result.append(entry(s, t, account))
                }
            }
        }
        return result
    }

    static func entry(_ s: Split, _ t: Transaction, _ account: Account) -> ReportEntry {
        guard let c = s.category else {
            return ReportEntry(date: t.date, amountCents: s.amountCents, kind: s.amountCents >= 0 ? .income : .expense,
                               root: Reports.uncategorized, sub: nil, payee: t.payee, account: account.name)
        }
        var chain: [Category] = [c]
        var p = c.parent
        var guardCount = 0
        while let current = p, guardCount < 30 { chain.insert(current, at: 0); p = current.parent; guardCount += 1 }
        let root = chain[0]
        let sub = chain.count > 1 ? chain.dropFirst().map(\.name).joined(separator: " › ") : nil
        return ReportEntry(date: t.date, amountCents: s.amountCents, kind: root.kind, root: root.name, sub: sub,
                           payee: t.payee, account: account.name)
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
