import Foundation

/// Opérations Enable Banking → lignes d'import (même chaîne que les relevés en fichier).
enum BankStatement {
    /// Opérations comptabilisées et « en cours » (PDNG) ; celles-ci n'ont pas de référence stable : elles sont
    /// reconnues par date, montant et libellé, et remplacées quand la banque les comptabilise.
    static func lines(_ transactions: [EnableBankingClient.Transaction]) -> [ImportLine] {
        transactions.compactMap { t in
            let pending = t.status == "PDNG"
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
