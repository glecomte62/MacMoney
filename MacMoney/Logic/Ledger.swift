import Foundation

/// Calcul des soldes d'un compte sur des instantanés (sans SwiftData).
enum Ledger {
    struct Entry: Equatable {
        var id: UUID
        var date: Date
        var sortIndex: Int
        var amountCents: Int
        var status: TransactionStatus
        /// Opération prévue non validée : hors du solde « Aujourd'hui » (mais dans le solde final projeté).
        var isPlanned = false
    }

    struct Summary: Equatable {
        var final: Int
        var today: Int
        var cleared: Int
        var unclearedCount: Int
    }

    static func sorted(_ entries: [Entry]) -> [Entry] {
        entries.sorted { ($0.date, $0.sortIndex, $0.id.uuidString) < ($1.date, $1.sortIndex, $1.id.uuidString) }
    }

    /// Solde après chaque ligne. Sans `includePlanned`, les opérations prévues ne s'ajoutent pas au cumul (leur
    /// ligne montre le solde réel à cette date) : c'est le solde affiché quand les échéances sont masquées.
    static func runningBalances(opening: Int, entries: [Entry], includePlanned: Bool = true) -> [UUID: Int] {
        var balance = opening
        var result: [UUID: Int] = [:]
        for e in sorted(entries) {
            if includePlanned || !e.isPlanned { balance += e.amountCents }
            result[e.id] = balance
        }
        return result
    }

    static func summary(opening: Int, entries: [Entry], today: Date) -> Summary {
        let limit = Day.normalize(today)
        var s = Summary(final: opening, today: opening, cleared: opening, unclearedCount: 0)
        for e in entries {
            s.final += e.amountCents
            if e.date <= limit && !e.isPlanned { s.today += e.amountCents }
            if e.isPlanned { continue }  // une échéance non validée ne se pointe pas
            if e.status == .none { s.unclearedCount += 1 } else { s.cleared += e.amountCents }
        }
        return s
    }
}

extension Transaction {
    var ledgerEntry: Ledger.Entry {
        Ledger.Entry(id: uid, date: date, sortIndex: sortIndex, amountCents: amountCents, status: status, isPlanned: isPlanned)
    }
}
