import Foundation

/// Opérations Enable Banking → lignes d'import (même chaîne que les relevés en fichier).
enum BankStatement {
    /// Opérations comptabilisées et « en cours » (PDNG) ; celles-ci n'ont pas de référence stable : elles sont
    /// reconnues par date, montant et libellé, et remplacées quand la banque les comptabilise.
    /// Statuts « pas encore comptabilisée » : en attente, montant réservé (autorisation de carte), autre.
    static let inProgressStatuses: Set<String> = ["PDNG", "HOLD", "OTHR"]

    static func lines(_ transactions: [EnableBankingClient.Transaction]) -> [ImportLine] {
        transactions.compactMap { t in
            let pending = t.status.map(inProgressStatuses.contains) ?? false
            if let s = t.status, s != "BOOK", !pending { return nil }
            guard let date = (t.booking_date ?? t.value_date ?? t.transaction_date).flatMap(Day.parseISO),
                  let raw = Money.cents(decimalString: t.transaction_amount.amount.trimmingCharacters(in: .whitespaces)) else { return nil }
            let debit = t.credit_debit_indicator == "DBIT" || (t.credit_debit_indicator == nil && raw < 0)
            let amount = debit ? -abs(raw) : abs(raw)
            let remittance = (t.remittance_information ?? []).map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
            let party = (debit ? t.creditor?.name : t.debtor?.name)?.trimmingCharacters(in: .whitespaces)
            let payee: String
            var memo: [String]
            if let party, !party.isEmpty { payee = party; memo = remittance } else { payee = remittance.first ?? ""; memo = Array(remittance.dropFirst()) }
            if let note = t.note, !note.isEmpty { memo.append(note) }
            return ImportLine(date: date, amountCents: amount, payee: payee, memo: memo.joined(separator: " "),
                              reference: pending ? nil : t.entry_reference.flatMap { $0.isEmpty ? nil : "eb:" + $0 },
                              isPending: pending)
        }
    }

    /// Ce que la banque a envoyé, sans montant : nombre par statut et date la plus récente.
    static func summary(_ transactions: [EnableBankingClient.Transaction]) -> String {
        guard !transactions.isEmpty else { return "la banque n'a envoyé aucune opération" }
        var byStatus: [String: Int] = [:]
        for t in transactions { byStatus[t.status ?? "sans statut", default: 0] += 1 }
        let statuses = byStatus.sorted { $0.key < $1.key }.map { "\($0.key) \($0.value)" }.joined(separator: ", ")
        let latest = transactions.compactMap { ($0.booking_date ?? $0.value_date ?? $0.transaction_date).flatMap(Day.parseISO) }.max()
        return "reçu \(transactions.count) (\(statuses))" + (latest.map { ", la plus récente du \(Day.format($0))" } ?? "")
    }

    /// Solde affiché par la banque : comptable de clôture, sinon disponible, sinon le premier.
    static func balance(_ balances: [EnableBankingClient.Balance]) -> Int? {
        let preferred = ["CLBD", "ITBD", "CLAV", "ITAV", "XPCD"]
        let b = preferred.lazy.compactMap { type in balances.first { $0.balance_type == type } }.first ?? balances.first
        return b.flatMap { Money.cents(decimalString: $0.balance_amount.amount) }
    }

    static func date(_ text: String?) -> Date? {
        guard let text else { return nil }
        let f = ISO8601DateFormatter()
        for options: ISO8601DateFormatter.Options in [[.withInternetDateTime, .withFractionalSeconds], [.withInternetDateTime]] {
            f.formatOptions = options
            if let d = f.date(from: text) { return d }
        }
        return Day.parseISO(text)
    }
}
