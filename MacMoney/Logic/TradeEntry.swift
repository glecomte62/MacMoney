import Foundation

/// Saisie titre de la fiche (achat, vente, dividende), en texte comme le reste de la fiche.
/// Achat / vente : `price` = prix unitaire, `fees` = frais. Dividende : `price` = montant brut, `fees` = retenue.
/// `rate` : 1 € = x devise (ignoré pour un titre en euros).
struct TradeEntry: Equatable {
    var kind: SecurityTradeKind
    var securityUID: UUID? = nil
    var quantity = ""
    var price = ""
    var fees = ""
    var rate = ""

    enum EntryError: Error, LocalizedError, Equatable {
        case missingSecurity, quantity, price, fees, rate
        var errorDescription: String? {
            switch self {
            case .missingSecurity: "Choisissez le titre."
            case .quantity: "Quantité illisible ou nulle."
            case .price: "Prix illisible ou nul."
            case .fees: "Frais illisibles."
            case .rate: "Taux de change illisible ou nul (1 € = … $)."
            }
        }
    }

    struct Values: Equatable { var quantityE8: Int; var unitPriceMicros: Int; var feesMicros: Int; var fxRateMicros: Int }

    /// Saisie équivalente aux valeurs enregistrées.
    init(kind: SecurityTradeKind, securityUID: UUID?, quantityE8: Int, unitPriceMicros: Int, feesMicros: Int,
         fxRateMicros: Int, currency: String) {
        self.kind = kind
        self.securityUID = securityUID
        quantity = kind == .dividend ? "" : PortfolioMath.format(quantityE8, scale: 8, maxFraction: 8)
        price = PortfolioMath.format(unitPriceMicros, scale: 6, maxFraction: 6)
        fees = feesMicros == 0 ? "" : PortfolioMath.format(feesMicros, scale: 6, maxFraction: 6)
        rate = currency == "EUR" ? "" : PortfolioMath.format(fxRateMicros, scale: 6, maxFraction: 6)
    }

    init(kind: SecurityTradeKind, securityUID: UUID? = nil, quantity: String = "", price: String = "", fees: String = "",
         rate: String = "") {
        self.kind = kind
        self.securityUID = securityUID
        self.quantity = quantity
        self.price = price
        self.fees = fees
        self.rate = rate
    }

    func values(currency: String) throws -> Values {
        guard securityUID != nil else { throw EntryError.missingSecurity }
        var q = 0
        if kind != .dividend {
            guard let v = PortfolioMath.parse(quantity, scale: 8), v > 0 else { throw EntryError.quantity }
            q = v
        }
        guard let p = PortfolioMath.parse(price, scale: 6), p > 0 else { throw EntryError.price }
        var f = 0
        if !fees.trimmingCharacters(in: .whitespaces).isEmpty {
            guard let v = PortfolioMath.parse(fees, scale: 6) else { throw EntryError.fees }
            f = v
        }
        var r = 1_000_000
        if currency != "EUR" {
            guard let v = PortfolioMath.parse(rate, scale: 6), v > 0 else { throw EntryError.rate }
            r = v
        }
        return Values(quantityE8: q, unitPriceMicros: p, feesMicros: f, fxRateMicros: r)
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
