import Foundation

/// Calculs d'un compte titres, sans SwiftData : position d'un titre (quantité, coût, prix de revient moyen pondéré
/// frais compris, plus-value réalisée, dividendes), valeur au cours, montant en euros proposé pour une opération.
/// Quantités × 10⁸, prix et taux × 10⁶, montants en centimes d'euro.
enum PortfolioMath {
    struct Trade {
        var kind: SecurityTradeKind
        var date: Date
        /// Ordre dans la journée (`Transaction.sortIndex`).
        var order: Int
        var quantityE8: Int
        /// Montant en euros de l'opération du registre (achat négatif, vente et dividende positifs).
        var amountCents: Int
        /// Même montant dans la devise du titre, × 10⁶ (frais compris ; achat négatif).
        var currencyMicros: Int = 0
    }

    struct Position: Equatable {
        var quantityE8 = 0
        /// Coût des titres détenus (achats, frais compris, moins le coût des titres vendus).
        var costCents = 0
        var realizedCents = 0
        var dividendsCents = 0
        /// Mêmes grandeurs dans la devise du titre, × 10⁶ (gain ou perte « comme le courtier »).
        var costMicros = 0
        var realizedMicros = 0
        var dividendsMicros = 0

        /// Prix de revient moyen d'un titre, en centimes ; nil sans titre détenu.
        var averageCostCents: Int? {
            quantityE8 > 0 ? Int((Double(costCents) * 1e8 / Double(quantityE8)).rounded()) : nil
        }
    }

    static func sorted(_ trades: [Trade]) -> [Trade] {
        trades.sorted { ($0.date, $0.order) < ($1.date, $1.order) }
    }

    static func position(_ trades: [Trade]) -> Position {
        var p = Position()
        for t in sorted(trades) { apply(t, to: &p) }
        return p
    }

    private static func apply(_ t: Trade, to p: inout Position) {
        switch t.kind {
        case .buy:
            p.quantityE8 += t.quantityE8
            p.costCents += abs(t.amountCents)
            p.costMicros += abs(t.currencyMicros)
        case .sell:
            let before = p.quantityE8
            func share(_ cost: Int) -> Int {
                if before <= 0 { return 0 }
                if t.quantityE8 >= before { return cost }
                return Int((Double(cost) * Double(t.quantityE8) / Double(before)).rounded())
            }
            let soldCost = share(p.costCents)
            let soldCostMicros = share(p.costMicros)
            p.realizedCents += t.amountCents - soldCost
            p.realizedMicros += t.currencyMicros - soldCostMicros
            p.costCents -= soldCost
            p.costMicros -= soldCostMicros
            p.quantityE8 = max(0, before - t.quantityE8)
        case .dividend:
            p.dividendsCents += t.amountCents
            p.dividendsMicros += t.currencyMicros
        }
    }

    /// Quantité détenue juste avant le moment (date, ordre) : contrôle d'une vente.
    static func quantity(_ trades: [Trade], before date: Date, order: Int) -> Int {
        position(trades.filter { ($0.date, $0.order) < (date, order) }).quantityE8
    }

    /// Valeur dans la devise du titre, × 10⁶ : quantité × cours.
    static func valueMicros(quantityE8: Int, priceMicros: Int) -> Int {
        Int((Double(quantityE8) / 1e8 * Double(priceMicros)).rounded())
    }

    /// Montant de l'opération dans la devise du titre, × 10⁶ : achat −(brut + frais), vente brut − frais,
    /// dividende brut − retenue.
    static func currencyMicros(kind: SecurityTradeKind, quantityE8: Int, unitPriceMicros: Int, feesMicros: Int) -> Int {
        switch kind {
        case .buy: -(valueMicros(quantityE8: quantityE8, priceMicros: unitPriceMicros) + feesMicros)
        case .sell: valueMicros(quantityE8: quantityE8, priceMicros: unitPriceMicros) - feesMicros
        case .dividend: unitPriceMicros - feesMicros
        }
    }

    /// Valeur en centimes d'euro : quantité × cours ÷ taux (1 € = taux devise).
    static func valueCents(quantityE8: Int, priceMicros: Int, ratePerEurMicros: Int) -> Int {
        guard ratePerEurMicros > 0 else { return 0 }
        let euros = Double(quantityE8) / 1e8 * Double(priceMicros) / Double(ratePerEurMicros)
        return Int((euros * 100).rounded())
    }

    /// Montant en euros proposé pour l'opération du registre : achat −(q × prix + frais) ÷ taux ;
    /// vente +(q × prix − frais) ÷ taux ; dividende +(brut − retenue) ÷ taux.
    static func proposedAmountCents(kind: SecurityTradeKind, quantityE8: Int, unitPriceMicros: Int, feesMicros: Int,
                                    fxRateMicros: Int) -> Int {
        guard fxRateMicros > 0 else { return 0 }
        let gross = kind == .dividend ? Double(unitPriceMicros) / 1e6 : Double(quantityE8) / 1e8 * Double(unitPriceMicros) / 1e6
        let fees = Double(feesMicros) / 1e6
        let rate = Double(fxRateMicros) / 1e6
        let euros: Double
        switch kind {
        case .buy: euros = -(gross + fees) / rate
        case .sell, .dividend: euros = (gross - fees) / rate
        }
        return Int((euros * 100).rounded())
    }

    /// Nombre décimal positif (virgule ou point, espaces ignorés) × 10^scale ; nil si illisible, négatif ou trop précis.
    static func parse(_ text: String, scale: Int) -> Int? {
        let s = text.filter { !$0.isWhitespace && $0 != "\u{202F}" && $0 != "\u{00A0}" }.replacingOccurrences(of: ",", with: ".")
        guard !s.isEmpty else { return nil }
        let parts = s.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count <= 2 else { return nil }
        let whole = parts[0].isEmpty ? "0" : String(parts[0])
        let fraction = parts.count == 2 ? String(parts[1]) : ""
        guard whole.allSatisfy(\.isASCII), whole.allSatisfy(\.isNumber),
              fraction.allSatisfy(\.isASCII), fraction.allSatisfy(\.isNumber),
              fraction.count <= scale, whole.count <= 12, let w = Int(whole) else { return nil }
        var multiplier = 1
        for _ in 0..<scale { multiplier *= 10 }
        let f = fraction.isEmpty ? 0 : Int(fraction.padding(toLength: scale, withPad: "0", startingAt: 0)) ?? 0
        return w * multiplier + f
    }

    /// Affiche une valeur × 10^scale avec au plus `maxFraction` décimales (arrondi), virgule française, zéros inutiles retirés.
    static func format(_ value: Int, scale: Int, maxFraction: Int) -> String {
        var multiplier = 1
        for _ in 0..<scale { multiplier *= 10 }
        let negative = value < 0
        var drop = 1
        for _ in 0..<max(0, scale - maxFraction) { drop *= 10 }
        let magnitude = abs(value)
        let rounded = (magnitude + drop / 2) / drop * drop
        let whole = rounded / multiplier
        var fraction = String(rounded % multiplier)
        fraction = String(repeating: "0", count: scale - fraction.count) + fraction
        fraction = String(fraction.prefix(min(scale, maxFraction)))
        while fraction.hasSuffix("0") { fraction.removeLast() }
        let w = whole.formatted(.number.grouping(.automatic).locale(Locale(identifier: "fr_FR")))
        return (negative ? "−" : "") + (fraction.isEmpty ? w : "\(w),\(fraction)")
    }
}
