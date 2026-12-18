import Foundation
import SwiftData

/// Détail titre à enregistrer sur une opération du registre (voir `SecurityTrade`).
struct TradeDraft: Equatable {
    var kind: SecurityTradeKind
    var security: Security
    var quantityE8: Int
    var unitPriceMicros: Int
    var feesMicros: Int
    var fxRateMicros: Int

    static func == (l: TradeDraft, r: TradeDraft) -> Bool {
        l.kind == r.kind && l.security.persistentModelID == r.security.persistentModelID && l.quantityE8 == r.quantityE8
            && l.unitPriceMicros == r.unitPriceMicros && l.feesMicros == r.feesMicros && l.fxRateMicros == r.fxRateMicros
    }
}

/// Compte titres en base : titres, détails des opérations, taux de change, synthèse du portefeuille.
@MainActor
enum PortfolioStore {
    static let currencies = ["EUR", "USD"]
    static let dividendPath = ["Placements", "Dividendes"]
    /// Un cours ou un taux plus vieux que ce nombre de jours est signalé « à mettre à jour ».
    static let staleDays = 7

    enum StoreError: Error, LocalizedError, Equatable {
        case oversold(available: String, laterBuy: Date? = nil)
        case invalid(String)
        case securityInUse

        var errorDescription: String? {
            switch self {
            case .oversold(let available, let later?):
                "Vente impossible : seulement \(available) titre(s) détenu(s) à cette date. Un achat de ce titre est enregistré le \(Day.format(later)), après cette vente : vérifiez la date de l'achat (sélectionnez-le dans le registre et corrigez sa date)."
            case .oversold(let available, nil): "Vente impossible : seulement \(available) titre(s) détenu(s) à cette date."
            case .invalid(let message): message
            case .securityInUse: "Ce titre a des opérations : supprimez-les d'abord."
            }
        }
    }

    struct Line: Identifiable {
        var security: Security
        var position: PortfolioMath.Position
        /// Valeur au dernier cours ; nil si cours ou taux manquant.
        var valueCents: Int?
        var id: PersistentIdentifier { security.persistentModelID }
        var unrealizedCents: Int? { valueCents.map { $0 - position.costCents } }
        var unrealizedPercent: Double? {
            guard let u = unrealizedCents, position.costCents > 0 else { return nil }
            return Double(u) / Double(position.costCents) * 100
        }
        var priceStale: Bool
        /// Valeur au dernier cours dans la devise du titre, × 10⁶ ; nil sans cours.
        var valueMicros: Int? {
            security.priceMicros.map { PortfolioMath.valueMicros(quantityE8: position.quantityE8, priceMicros: $0) }
        }
        var unrealizedMicros: Int? { valueMicros.map { $0 - position.costMicros } }
    }

    struct Summary {
        /// Titres détenus (quantité > 0), puis titres soldés.
        var open: [Line] = []
        var closed: [Line] = []
        /// Titres créés mais sans aucune opération.
        var unused: [Security] = []
        /// Valeur des titres détenus (au coût pour un titre sans cours).
        var securitiesCents = 0
        /// Plus-value latente des titres qui ont un cours.
        var unrealizedCents = 0
        var costCents = 0
        var dividendsCents = 0
        var realizedCents = 0
        /// Un titre détenu n'a pas de cours (ou le taux de sa devise manque).
        var missingPrice = false
        /// Un cours ou le taux d'une devise utilisée a plus de `staleDays` jours.
        var stale = false
    }

    // MARK: - Lecture

    /// Détails des opérations réelles du titre (les opérations prévues ne comptent pas, comme pour les soldes).
    static func trades(of security: Security) -> [PortfolioMath.Trade] {
        mathTrades(security.trades)
    }

    private static func mathTrades(_ list: [SecurityTrade]) -> [PortfolioMath.Trade] {
        list.compactMap { trade in
            guard let t = trade.transaction, !t.isPlanned else { return nil }
            return PortfolioMath.Trade(kind: trade.kind, date: t.date, order: t.sortIndex, quantityE8: trade.quantityE8,
                                       amountCents: t.amountCents,
                                       currencyMicros: PortfolioMath.currencyMicros(kind: trade.kind, quantityE8: trade.quantityE8,
                                                                                    unitPriceMicros: trade.unitPriceMicros,
                                                                                    feesMicros: trade.feesMicros))
        }
    }

    static func rate(_ currency: String, context: ModelContext?) -> CurrencyRate? {
        guard currency != "EUR", let context else { return nil }
        return try? context.fetch(FetchDescriptor<CurrencyRate>(predicate: #Predicate { $0.currency == currency })).first
    }

    /// 1 € = x devise, × 10⁶ ; l'euro vaut 1 ; nil si le taux de la devise n'est pas saisi.
    static func rateMicros(_ currency: String, context: ModelContext?) -> Int? {
        currency == "EUR" ? 1_000_000 : rate(currency, context: context)?.ratePerEurMicros
    }

    static func isStale(_ date: Date?, today: Date) -> Bool {
        guard let date else { return true }
        let days = Day.calendar.dateComponents([.day], from: Day.normalize(date), to: Day.normalize(today)).day ?? 0
        return days > staleDays
    }

    static func summary(_ account: Account, today: Date = Date()) -> Summary {
        var s = Summary()
        let context = account.modelContext
        var rates: [String: CurrencyRate?] = [:]
        for security in account.securities.sorted(by: { $0.label.localizedStandardCompare($1.label) == .orderedAscending }) {
            let position = PortfolioMath.position(trades(of: security))
            if rates[security.currency] == nil { rates[security.currency] = rate(security.currency, context: context) }
            let rate = security.currency == "EUR" ? 1_000_000 : rates[security.currency]??.ratePerEurMicros
            let value: Int? = if let price = security.priceMicros, let rate {
                PortfolioMath.valueCents(quantityE8: position.quantityE8, priceMicros: price, ratePerEurMicros: rate)
            } else { nil }
            let rateStale = security.currency != "EUR" && isStale(rates[security.currency]??.date, today: today)
            let line = Line(security: security, position: position, valueCents: value,
                            priceStale: isStale(security.priceDate, today: today) || rateStale)
            if security.trades.isEmpty { s.unused.append(security); continue }
            s.dividendsCents += position.dividendsCents
            s.realizedCents += position.realizedCents
            if position.quantityE8 > 0 {
                s.open.append(line)
                s.costCents += position.costCents
                s.securitiesCents += value ?? position.costCents
                if let u = line.unrealizedCents { s.unrealizedCents += u }
                if value == nil { s.missingPrice = true }
                if line.priceStale { s.stale = true }
            } else {
                s.closed.append(line)
            }
        }
        return s
    }

    // MARK: - Titres, cours, taux

    static func createSecurity(in account: Account, name: String, symbol: String, isin: String, currency: String,
                               context: ModelContext) throws -> Security {
        let n = name.trimmingCharacters(in: .whitespaces)
        let sym = symbol.trimmingCharacters(in: .whitespaces).uppercased()
        guard !n.isEmpty || !sym.isEmpty else { throw StoreError.invalid("Indiquez le nom ou le symbole du titre.") }
        guard currencies.contains(currency) else { throw StoreError.invalid("Devise non prise en charge.") }
        // Même symbole et même devise dans le compte : on reprend le titre existant au lieu d'en créer un double.
        if !sym.isEmpty, let existing = account.securities.first(where: { $0.symbol.uppercased() == sym && $0.currency == currency }) {
            return existing
        }
        let s = Security(name: n.isEmpty ? sym : n, symbol: sym, currency: currency)
        s.isin = isin.trimmingCharacters(in: .whitespaces).uppercased()
        context.insert(s)
        s.account = account
        try save(context)
        return s
    }

    static func update(_ s: Security, name: String, symbol: String, isin: String, currency: String, context: ModelContext) throws {
        let n = name.trimmingCharacters(in: .whitespaces)
        let sym = symbol.trimmingCharacters(in: .whitespaces).uppercased()
        guard !n.isEmpty || !sym.isEmpty else { throw StoreError.invalid("Indiquez le nom ou le symbole du titre.") }
        guard currencies.contains(currency) else { throw StoreError.invalid("Devise non prise en charge.") }
        if currency != s.currency, !s.trades.isEmpty {
            throw StoreError.invalid("La devise d'un titre qui a des opérations ne peut pas changer.")
        }
        s.name = n.isEmpty ? sym : n
        s.symbol = sym
        s.isin = isin.trimmingCharacters(in: .whitespaces).uppercased()
        s.currency = currency
        try save(context)
    }

    static func setPrice(_ s: Security, micros: Int, date: Date, context: ModelContext) throws {
        guard micros > 0 else { throw StoreError.invalid("Le cours doit être positif.") }
        s.priceMicros = micros
        s.priceDate = Day.normalize(date)
        try save(context)
    }

    static func setRate(_ currency: String, micros: Int, date: Date, context: ModelContext) throws {
        guard micros > 0 else { throw StoreError.invalid("Le taux doit être positif.") }
        guard currency != "EUR" else { return }
        if let r = rate(currency, context: context) {
            r.ratePerEurMicros = micros
            r.date = Day.normalize(date)
        } else {
            context.insert(CurrencyRate(currency: currency, ratePerEurMicros: micros, date: Day.normalize(date)))
        }
        try save(context)
    }

    /// Supprime les doublons sans opération (même symbole, même devise) d'un compte ; renvoie le nombre supprimé.
    @discardableResult
    static func removeUnusedDuplicates(in account: Account, context: ModelContext) throws -> Int {
        let groups = Dictionary(grouping: account.securities.filter { !$0.symbol.isEmpty }) { "\($0.symbol.uppercased())|\($0.currency)" }
        var removed = 0
        for (_, list) in groups where list.count > 1 {
            let keep = list.max { ($0.trades.count, $0.priceMicros == nil ? 0 : 1) < ($1.trades.count, $1.priceMicros == nil ? 0 : 1) }
            for s in list where s.persistentModelID != keep?.persistentModelID && s.trades.isEmpty {
                context.delete(s)
                removed += 1
            }
        }
        if removed > 0 { try save(context) }
        return removed
    }

    static func deleteSecurity(_ s: Security, context: ModelContext) throws {
        guard s.trades.isEmpty else { throw StoreError.securityInUse }
        context.delete(s)
        try save(context)
    }

    // MARK: - Détail des opérations

    /// Contrôle avant enregistrement : valeurs positives ; une vente ne dépasse pas la quantité détenue à sa date
    /// (l'opération `excluding`, celle qu'on modifie, est retirée du calcul).
    static func validate(_ draft: TradeDraft, date: Date, excluding uid: UUID?) throws {
        if draft.kind != .dividend, draft.quantityE8 <= 0 { throw StoreError.invalid("Indiquez une quantité.") }
        if draft.unitPriceMicros <= 0 { throw StoreError.invalid(draft.kind == .dividend ? "Indiquez le montant brut." : "Indiquez le prix unitaire.") }
        if draft.fxRateMicros <= 0 { throw StoreError.invalid("Indiquez le taux de change.") }
        guard draft.kind == .sell else { return }
        let list = mathTrades(draft.security.trades.filter { $0.transaction?.uid != uid })
        // Une vente du jour passe après les opérations du même jour.
        let held = PortfolioMath.quantity(list, before: Day.normalize(date), order: .max)
        if draft.quantityE8 > held {
            let later = list.filter { $0.kind == .buy && $0.date > Day.normalize(date) }.map(\.date).min()
            throw StoreError.oversold(available: PortfolioMath.format(held, scale: 8, maxFraction: 8), laterBuy: later)
        }
    }

    /// Attache (ou remplace) le détail titre de l'opération ; nil le retire. Enregistre la base.
    static func apply(_ draft: TradeDraft?, to t: Transaction, context: ModelContext) throws {
        if let draft {
            let trade = t.securityTrade ?? {
                let n = SecurityTrade(kind: draft.kind)
                context.insert(n)
                n.transaction = t
                return n
            }()
            trade.kind = draft.kind
            trade.security = draft.security
            trade.quantityE8 = draft.kind == .dividend ? 0 : draft.quantityE8
            trade.unitPriceMicros = draft.unitPriceMicros
            trade.feesMicros = draft.feesMicros
            trade.fxRateMicros = draft.fxRateMicros
        } else if let trade = t.securityTrade {
            t.securityTrade = nil
            context.delete(trade)
        }
        try save(context)
    }

    /// Catégorie des dividendes (« Placements › Dividendes », revenu), créée si besoin.
    static func dividendCategory(context: ModelContext) throws -> Category {
        let all = try context.fetch(FetchDescriptor<Category>())
        func find(_ name: String, under parent: Category?) -> Category? {
            all.first { CategoryPath.key($0.name) == CategoryPath.key(name) && $0.parent?.persistentModelID == parent?.persistentModelID }
        }
        let top = find(dividendPath[0], under: nil) ?? {
            let c = Category(name: dividendPath[0], kind: .income)
            context.insert(c)
            return c
        }()
        if let child = find(dividendPath[1], under: top) { return child }
        let child = Category(name: dividendPath[1], parent: top, kind: .income)
        context.insert(child)
        try save(context)
        return child
    }

    private static func save(_ context: ModelContext) throws {
        do { try context.save() } catch { context.rollback(); throw error }
    }
}
