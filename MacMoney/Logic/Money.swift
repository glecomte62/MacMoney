import Foundation

/// Montants en centimes entiers. Affichage belge/français : « 1 234,56 » (espace insécable).
enum Money {
    static let nbsp = "\u{00A0}"

    static func format(_ cents: Int, currency: Bool = false) -> String {
        let negative = cents < 0
        let absolute = cents.magnitude
        let units = String(absolute / 100)
        let decimals = String(format: "%02d", Int(absolute % 100))
        var grouped = ""
        for (i, ch) in units.reversed().enumerated() {
            if i > 0, i % 3 == 0 { grouped.append(contentsOf: nbsp) }
            grouped.append(ch)
        }
        let text = (negative ? "-" : "") + String(grouped.reversed()) + "," + decimals
        return currency ? text + nbsp + "€" : text
    }

    /// Graduation d'axe en euros : « 850 € », « 1,2 k€ », « 15 k€ », « −3 k€ ».
    static func compact(_ euros: Double) -> String {
        let sign = euros < 0 ? "−" : ""
        let v = abs(euros)
        if v < 1_000 { return sign + String(Int(v.rounded())) + nbsp + "€" }
        let k = v / 1_000
        let text = k < 10 && k != k.rounded() ? String(format: "%.1f", k).replacingOccurrences(of: ".", with: ",") : String(Int(k.rounded()))
        return sign + text + nbsp + "k€"
    }

    /// Saisie utilisateur : virgule ou point décimal, séparateurs de milliers espace / point / virgule.
    static func parse(_ input: String) -> Int? {
        var s = input.replacingOccurrences(of: "€", with: "")
        s = s.filter { !$0.isWhitespace }
        guard !s.isEmpty else { return nil }
        var negative = false
        if s.hasPrefix("-") { negative = true; s.removeFirst() } else if s.hasPrefix("+") { s.removeFirst() }
        guard !s.isEmpty, s.allSatisfy({ $0.isASCII && ($0.isNumber || $0 == "," || $0 == ".") }) else { return nil }
        // Le dernier séparateur suivi de 1 ou 2 chiffres est le séparateur décimal.
        var integerPart = s
        var fraction = ""
        if let idx = s.lastIndex(where: { $0 == "," || $0 == "." }) {
            let after = s[s.index(after: idx)...]
            if (1...2).contains(after.count) {
                integerPart = String(s[..<idx])
                fraction = String(after)
            }
        }
        // Le reste ne doit contenir que des séparateurs de milliers par groupes de 3.
        let groups = integerPart.split(omittingEmptySubsequences: false, whereSeparator: { $0 == "," || $0 == "." })
        if groups.count > 1 {
            guard let first = groups.first, (1...3).contains(first.count), !first.hasPrefix("0"),
                  groups.dropFirst().allSatisfy({ $0.count == 3 }) else { return nil }
        }
        let digits = groups.joined()
        guard !digits.isEmpty || !fraction.isEmpty, let units = Int(digits.isEmpty ? "0" : digits) else { return nil }
        let frac = fraction.count == 1 ? Int(fraction)! * 10 : (Int(fraction) ?? 0)
        let (scaled, o1) = units.multipliedReportingOverflow(by: 100)
        let (value, o2) = scaled.addingReportingOverflow(frac)
        guard !o1, !o2 else { return nil }
        return negative ? -value : value
    }

    /// Chaîne décimale stockée (point décimal), arrondie au centime le plus proche (0,5 → loin de zéro).
    static func cents(decimalString: String?) -> Int? {
        guard let raw = decimalString?.trimmingCharacters(in: .whitespacesAndNewlines),
              raw.range(of: #"^[+-]?\d+(\.\d+)?\z"#, options: .regularExpression) != nil,
              let value = Decimal(string: raw, locale: Locale(identifier: "en_US_POSIX")) else { return nil }
        let limit = Decimal(Int.max / 100)
        guard value <= limit, value >= -limit else { return nil }
        var scaled = value * 100
        var rounded = Decimal()
        NSDecimalRound(&rounded, &scaled, 0, .plain)
        return NSDecimalNumber(decimal: rounded).intValue
    }
}
