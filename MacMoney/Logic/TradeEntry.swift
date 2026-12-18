import Foundation

/// Saisie titre de la fiche, comme l'écran du courtier (Revolut) : quantité, prix et **montant total** frais compris,
/// dans la devise du titre ; les frais en sont déduits. Dividende : `total` = montant reçu.
/// `rate` : 1 € = x devise (ignoré pour un titre en euros).
struct TradeEntry: Equatable {
    var kind: SecurityTradeKind
    var securityUID: UUID? = nil
    var quantity = ""
    var price = ""
    var total = ""
    var rate = ""

    enum EntryError: Error, LocalizedError, Equatable {
        case missingSecurity, quantity, price, total, rate
        var errorDescription: String? {
            switch self {
            case .missingSecurity: "Choisissez le titre (ou créez-le avec « + »)."
            case .quantity: "Quantité illisible ou nulle (ex. 0,26404864)."
            case .price: "Prix illisible ou nul (ex. 147,32)."
            case .total: "Montant illisible (ex. 39,99)."
            case .rate: "Il manque le taux de change : cliquez sur « € → $ » à côté du taux et recopiez un change EUR → USD de Revolut (ex. 37,14 € → 39,93 $)."
            }
        }
    }

    struct Values: Equatable { var quantityE8: Int; var unitPriceMicros: Int; var feesMicros: Int; var fxRateMicros: Int }

    /// Saisie équivalente aux valeurs enregistrées.
    init(kind: SecurityTradeKind, securityUID: UUID?, quantityE8: Int, unitPriceMicros: Int, feesMicros: Int,
         fxRateMicros: Int, currency: String) {
        self.kind = kind
        self.securityUID = securityUID
        rate = currency == "EUR" ? "" : PortfolioMath.format(fxRateMicros, scale: 6, maxFraction: 6)
        if kind == .dividend {
            total = PortfolioMath.format(unitPriceMicros - feesMicros, scale: 6, maxFraction: 4)
            return
        }
        quantity = PortfolioMath.format(quantityE8, scale: 8, maxFraction: 8)
        price = PortfolioMath.format(unitPriceMicros, scale: 6, maxFraction: 6)
        let gross = Self.grossMicros(quantityE8: quantityE8, unitPriceMicros: unitPriceMicros)
        total = PortfolioMath.format(kind == .buy ? gross + feesMicros : gross - feesMicros, scale: 6, maxFraction: 4)
    }

    init(kind: SecurityTradeKind, securityUID: UUID? = nil, quantity: String = "", price: String = "", total: String = "",
         rate: String = "") {
        self.kind = kind
        self.securityUID = securityUID
        self.quantity = quantity
        self.price = price
        self.total = total
        self.rate = rate
    }

    /// Quantité × prix, × 10⁶.
    static func grossMicros(quantityE8: Int, unitPriceMicros: Int) -> Int {
        Int((Double(quantityE8) / 1e8 * Double(unitPriceMicros)).rounded())
    }

    /// Taux 1 € = x devise d'après un change (ex. 37,14 € → 39,93 $), × 10⁶ ; nil si illisible.
    static func rateMicros(euros: String, foreign: String) -> Int? {
        guard let e = PortfolioMath.parse(euros, scale: 6), e > 0, let f = PortfolioMath.parse(foreign, scale: 6), f > 0 else { return nil }
        return Int((Double(f) / Double(e) * 1e6).rounded())
    }

    func values(currency: String) throws -> Values {
        guard securityUID != nil else { throw EntryError.missingSecurity }
        var r = 1_000_000
        if currency != "EUR" {
            guard let v = PortfolioMath.parse(rate, scale: 6), v > 0 else { throw EntryError.rate }
            r = v
        }
        if kind == .dividend {
            guard let t = PortfolioMath.parse(total, scale: 6), t > 0 else { throw EntryError.total }
            return Values(quantityE8: 0, unitPriceMicros: t, feesMicros: 0, fxRateMicros: r)
        }
        guard let q = PortfolioMath.parse(quantity, scale: 8), q > 0 else { throw EntryError.quantity }
        guard let p = PortfolioMath.parse(price, scale: 6), p > 0 else { throw EntryError.price }
        var fees = 0
        if !total.trimmingCharacters(in: .whitespaces).isEmpty {
            guard let t = PortfolioMath.parse(total, scale: 6), t > 0 else { throw EntryError.total }
            let gross = Self.grossMicros(quantityE8: q, unitPriceMicros: p)
            // Prix affiché arrondi : les « frais » peuvent être légèrement négatifs ; le total saisi fait foi.
            fees = kind == .buy ? t - gross : gross - t
        }
        return Values(quantityE8: q, unitPriceMicros: p, feesMicros: fees, fxRateMicros: r)
    }

    /// Montant en euros de l'opération ; nil tant que la saisie est incomplète.
    func proposedAmountCents(currency: String) -> Int? {
        guard let v = try? values(currency: currency) else { return nil }
        return PortfolioMath.proposedAmountCents(kind: kind, quantityE8: v.quantityE8, unitPriceMicros: v.unitPriceMicros,
                                                 feesMicros: v.feesMicros, fxRateMicros: v.fxRateMicros)
    }

    /// Libellé proposé : « Achat 3 AAPL », « Vente 1,5 AAPL », « Dividende AAPL ».
    func autoPayee(symbol: String) -> String {
        switch kind {
        case .dividend: return "Dividende \(symbol)"
        case .buy, .sell:
            let verb = kind == .buy ? "Achat" : "Vente"
            guard let q = PortfolioMath.parse(quantity, scale: 8), q > 0 else { return "\(verb) \(symbol)" }
            return "\(verb) \(PortfolioMath.format(q, scale: 8, maxFraction: 8)) \(symbol)"
        }
    }
}
