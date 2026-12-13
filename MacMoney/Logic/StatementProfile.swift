import Foundation

/// Ligne de relevé lue, avant toute comparaison avec le registre.
struct ImportLine: Equatable {
    var date: Date
    var amountCents: Int
    var payee: String
    var memo: String = ""
    /// Identifiant fourni par la banque (référence, n° de séquence), s'il existe.
    var reference: String? = nil
    /// Opération encore « en cours » à la banque (pas encore comptabilisée).
    var isPending = false
}

/// Correspondance des colonnes d'un relevé CSV ; devinée, modifiable, mémorisée par compte.
struct StatementProfile: Codable, Equatable {
    enum DateOrder: String, Codable, CaseIterable, Identifiable {
        case dayMonthYear, yearMonthDay, monthDayYear
        var id: String { rawValue }
        var label: String {
            switch self {
            case .dayMonthYear: "jour/mois/année"
            case .yearMonthDay: "année-mois-jour"
            case .monthDayYear: "mois/jour/année"
            }
        }
    }

    var separator: String = ";"
    var hasHeader: Bool = true
    var dateColumn: Int = 0
    var dateOrder: DateOrder = .dayMonthYear
    /// Montant signé ; nil → colonnes débit / crédit.
    var amountColumn: Int? = 1
    var debitColumn: Int? = nil
    var creditColumn: Int? = nil
    var payeeColumns: [Int] = [2]
    var memoColumns: [Int] = []
    var referenceColumn: Int? = nil

    var separatorCharacter: Character { separator.first ?? ";" }

    // MARK: - Devinette

    private static let dateKeys = ["date comptable", "date d'execution", "date de l'operation", "date operation", "date",
                                   "boekingsdatum", "uitvoeringsdatum", "datum", "booking date"]
    private static let amountKeys = ["montant", "bedrag", "amount"]
    private static let debitKeys = ["debit", "uitgaven", "af"]
    private static let creditKeys = ["credit", "inkomsten", "bij"]
    private static let payeeKeys = ["nom de la contrepartie", "naam tegenpartij", "naam van de tegenpartij", "beneficiaire",
                                    "tegenpartij", "contrepartie", "payee", "libelle", "omschrijving", "description"]
    private static let memoKeys = ["communication", "mededeling", "details", "message", "remarque"]
    private static let referenceKeys = ["numero de sequence", "n° de sequence", "volgnummer", "reference", "referentie",
                                        "transaction id", "id"]

    static func normalize(_ s: String) -> String {
        s.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "fr_FR"))
            .replacingOccurrences(of: "’", with: "'")
            .trimmingCharacters(in: .whitespaces)
    }

    static func guess(_ rows: [[String]], separator: Character) -> StatementProfile {
        var p = StatementProfile()
        p.separator = String(separator)
        guard let first = rows.first else { return p }
        let headers = first.map(normalize)
        var used = Set<Int>()
        /// Pour chaque clé dans l'ordre : titre identique, sinon titre qui la contient.
        func find(_ keys: [String]) -> Int? {
            for k in keys {
                if let i = headers.indices.first(where: { !used.contains($0) && headers[$0] == k }) { used.insert(i); return i }
                if k.count > 3, let i = headers.indices.first(where: { !used.contains($0) && headers[$0].contains(k) }) {
                    used.insert(i); return i
                }
            }
            return nil
        }
        let date = find(dateKeys)
        let amount = find(amountKeys)
        let debit = amount == nil ? find(debitKeys) : nil
        let credit = amount == nil ? find(creditKeys) : nil
        guard date != nil, amount != nil || debit != nil || credit != nil else { return guessFromValues(rows, profile: p) }
        p.hasHeader = true
        p.dateColumn = date!
        p.amountColumn = amount
        p.debitColumn = debit
        p.creditColumn = credit
        p.referenceColumn = find(referenceKeys)
        p.payeeColumns = find(payeeKeys).map { [$0] } ?? []
        p.memoColumns = find(memoKeys).map { [$0] } ?? []
        return p
    }

    /// Sans titres : colonne de dates, colonne de montants, puis la colonne de texte la plus longue.
    private static func guessFromValues(_ rows: [[String]], profile: StatementProfile) -> StatementProfile {
        var p = profile
        p.hasHeader = false
        let sample = Array(rows.prefix(30))
        let width = sample.map(\.count).max() ?? 0
        func share(_ col: Int, _ test: (String) -> Bool) -> Double {
            let values = sample.compactMap { col < $0.count ? $0[col] : nil }.filter { !$0.isEmpty }
            return values.isEmpty ? 0 : Double(values.filter(test).count) / Double(values.count)
        }
        let date = (0..<width).first { share($0) { parseDate($0, order: .dayMonthYear) != nil } > 0.8 } ?? 0
        let amount = (0..<width).first { $0 != date && share($0) { parseAmount($0) != nil } > 0.8 } ?? min(1, max(0, width - 1))
        let texts = (0..<width).filter { $0 != date && $0 != amount }
        func averageLength(_ col: Int) -> Int {
            sample.reduce(0) { $0 + (col < $1.count ? $1[col].count : 0) } / max(1, sample.count)
        }
        p.dateColumn = date
        p.amountColumn = amount
        p.debitColumn = nil
        p.creditColumn = nil
        p.payeeColumns = texts.max { averageLength($0) < averageLength($1) }.map { [$0] } ?? []
        p.memoColumns = []
        p.referenceColumn = nil
        return p
    }

    // MARK: - Lecture

    static func parseDate(_ text: String, order: DateOrder) -> Date? {
        let token = text.trimmingCharacters(in: .whitespaces).split(whereSeparator: { $0 == " " || $0 == "T" }).first.map(String.init) ?? ""
        let parts = token.split(whereSeparator: { "/-.".contains($0) }).map(String.init)
        guard parts.count == 3, parts.allSatisfy({ !$0.isEmpty && $0.allSatisfy(\.isNumber) }) else { return nil }
        let n = parts.compactMap { Int($0) }
        guard n.count == 3 else { return nil }
        func year(_ y: Int) -> Int { y < 100 ? 2000 + y : y }
        if parts[0].count == 4 { return Day.makeChecked(n[0], n[1], n[2]) }
        switch order {
        case .dayMonthYear, .yearMonthDay: return Day.makeChecked(year(n[2]), n[1], n[0])
        case .monthDayYear: return Day.makeChecked(year(n[2]), n[0], n[1])
        }
    }

    static func parseAmount(_ text: String) -> Int? {
        var s = text.replacingOccurrences(of: "EUR", with: "", options: .caseInsensitive)
        s = s.replacingOccurrences(of: "€", with: "")
        return Money.parse(s)
    }

    private static func squeeze(_ s: String) -> String {
        s.split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }

    /// Lignes lisibles et nombre de lignes écartées (date ou montant illisible, montant nul).
    static func lines(_ rows: [[String]], profile: StatementProfile) -> (lines: [ImportLine], skipped: Int) {
        var out: [ImportLine] = []
        var skipped = 0
        for r in profile.hasHeader ? Array(rows.dropFirst()) : rows {
            func col(_ i: Int?) -> String { guard let i, i >= 0, i < r.count else { return "" }; return r[i] }
            guard let date = parseDate(col(profile.dateColumn), order: profile.dateOrder) else { skipped += 1; continue }
            var amount: Int?
            if let a = profile.amountColumn {
                amount = parseAmount(col(a))
            } else {
                let d = parseAmount(col(profile.debitColumn)), c = parseAmount(col(profile.creditColumn))
                if d != nil || c != nil { amount = abs(c ?? 0) - abs(d ?? 0) }
            }
            guard let amount, amount != 0 else { skipped += 1; continue }
            let payee = squeeze(profile.payeeColumns.map(col).filter { !$0.isEmpty }.joined(separator: " "))
            let memo = squeeze(profile.memoColumns.map(col).filter { !$0.isEmpty }.joined(separator: " "))
            let ref = col(profile.referenceColumn)
            out.append(ImportLine(date: date, amountCents: amount, payee: payee, memo: memo, reference: ref.isEmpty ? nil : ref))
        }
        return (out, skipped)
    }

    // MARK: - Mémorisation

    private static func key(_ account: String) -> String { "statementProfile.\(account)" }

    static func load(forAccount account: String, defaults: UserDefaults = .standard) -> StatementProfile? {
        defaults.data(forKey: key(account)).flatMap { try? JSONDecoder().decode(StatementProfile.self, from: $0) }
    }

    func save(forAccount account: String, defaults: UserDefaults = .standard) {
        if let data = try? JSONEncoder().encode(self) { defaults.set(data, forKey: Self.key(account)) }
    }
}
