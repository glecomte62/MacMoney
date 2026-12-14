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
        ordered(balances).first?.cents
    }

    /// Un solde reçu : type ISO 20022 (CLBD, ITAV…) et montant.
    struct BankBalance: Equatable {
        var type: String
        var cents: Int
    }

    static let preferredTypes = ["CLBD", "ITBD", "CLAV", "ITAV", "XPCD"]

    /// Soldes reçus, le préféré d'abord (comptable avant disponible), sans doublon de type.
    static func ordered(_ balances: [EnableBankingClient.Balance]) -> [BankBalance] {
        var seen = Set<String>()
        let all = balances.compactMap { b -> BankBalance? in
            guard let c = Money.cents(decimalString: b.balance_amount.amount) else { return nil }
            return BankBalance(type: (b.balance_type ?? "").uppercased(), cents: c)
        }
        .filter { seen.insert($0.type).inserted }
        func rank(_ t: String) -> Int { preferredTypes.firstIndex(of: t) ?? preferredTypes.count }
        return all.enumerated().sorted { (rank($0.element.type), $0.offset) < (rank($1.element.type), $1.offset) }.map(\.element)
    }

    static func encode(_ balances: [BankBalance]) -> String {
        balances.map { "\($0.type)=\($0.cents)" }.joined(separator: ";")
    }

    static func decode(_ text: String) -> [BankBalance] {
        text.split(separator: ";").compactMap { part in
            let kv = part.split(separator: "=", maxSplits: 1).map(String.init)
            guard kv.count == 2, let c = Int(kv[1]) else { return nil }
            return BankBalance(type: kv[0], cents: c)
        }
    }

    /// Nom en clair d'un type de solde.
    static func label(_ type: String) -> String {
        switch type {
        case "CLBD": "comptable"
        case "ITBD": "comptable du jour"
        case "OPBD": "d'ouverture"
        case "PRCD": "de la veille"
        case "CLAV": "disponible"
        case "ITAV": "disponible du jour"
        case "FWAV": "disponible à terme"
        case "XPCD": "prévu, réservations comprises"
        case "INFO": "indicatif"
        case "": "sans type"
        default: type.lowercased()
        }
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
