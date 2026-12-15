import Foundation

enum FixedChargeKind: String, CaseIterable, Identifiable, Codable {
    case monthly, annual
    var id: String { rawValue }
    var label: String { self == .monthly ? "Mensuelle" : "Annuelle" }
}

enum FixedChargeState: String, Equatable {
    case paid, mismatch, missing, expected, notDue
    var label: String {
        switch self {
        case .paid: "Payée"
        case .mismatch: "Écart"
        case .missing: "Non passée"
        case .expected: "Attendue"
        case .notDue: "Non due"
        }
    }
}

/// Calculs des charges fixes (purs) : montants prévus, rapprochement des opérations, états, soldes du mois.
enum FixedCharges {
    struct Charge: Equatable, Identifiable {
        var id: String
        var name: String
        var kind: FixedChargeKind
        /// Mensuelle : montant prévu chaque mois (positif).
        var amountCents: Int = 0
        /// Annuelle : montant par mois de paiement (1…12).
        var monthAmounts: [Int: Int] = [:]
        /// Texte cherché dans bénéficiaire + mémo (vide : pas de rapprochement par le texte).
        var matchText: String = ""
        /// Clé de chemin de la catégorie (`CategoryPath.normalizedKey`) ; nil : pas de rapprochement par catégorie.
        var categoryKey: String?
        /// Jour habituel de paiement ; nil : fin du mois.
        var dueDay: Int?
        var active: Bool = true

        func planned(month: Int) -> Int? {
            guard active else { return nil }
            switch kind {
            case .monthly: return amountCents
            case .annual: return monthAmounts[month]
            }
        }

        var yearlyTotal: Int { kind == .monthly ? amountCents * 12 : monthAmounts.values.reduce(0, +) }
    }

    /// Opération du compte des frais fixes.
    struct Movement: Equatable, Identifiable {
        var id: String
        var date: Date
        /// Montant signé (négatif = débit).
        var amountCents: Int
        var payee: String
        var memo: String = ""
        var categoryKey: String?
        /// Nom du compte (opérations reliées à la main, qui peuvent venir d'un autre compte).
        var account: String = ""
    }

    /// Saisie à la main (ou import FFMO) pour une charge et un mois.
    struct Override: Equatable {
        var actualCents: Int?
        var notDue: Bool = false
        /// Opération reliée à la main ; `linkedElsewhere` : elle n'est pas dans le compte des frais fixes.
        var linked: Movement? = nil
        var linkedElsewhere = false
    }

    struct Cell: Equatable {
        var planned: Int?
        var actual: Int?
        var state: FixedChargeState
        var movementID: String?
        var manual: Bool
        /// Payée par une opération reliée à la main.
        var linked = false
        /// … d'un autre compte : ni à payer ni payée par le compte des frais fixes (ses soldes l'ignorent).
        var elsewhere = false
    }

    struct Key: Hashable { var charge: String; var month: Int }

    struct MonthSummary: Equatable, Identifiable {
        var month: Int
        var start: Int
        var deposit: Int
        var toPay: Int
        var paid: Int
        var plannedEnd: Int
        /// nil pour un mois à venir.
        var realEnd: Int?
        var id: Int { month }
    }

    /// Montant à verser chaque mois : Σ mensuelles actives + Σ annuelles / 12 (arrondi au centime).
    static func monthlyDeposit(_ charges: [Charge]) -> Int {
        let monthly = charges.filter { $0.active && $0.kind == .monthly }.reduce(0) { $0 + $1.amountCents }
        let annual = charges.filter { $0.active && $0.kind == .annual }.reduce(0) { $0 + $1.yearlyTotal }
        return monthly + Int((Double(annual) / 12).rounded())
    }

    static func isMatch(_ c: Charge, _ m: Movement) -> Bool {
        let needle = ImportPipeline.normalize(c.matchText)
        if !needle.isEmpty, ImportPipeline.normalize(m.payee + " " + m.memo).contains(needle) { return true }
        if let key = c.categoryKey, !key.isEmpty, m.categoryKey == key { return true }
        return false
    }

    /// Opération retenue pour chaque charge due ce mois-là (sans montant saisi) : débit du mois qui répond au
    /// critère, la plus proche du montant prévu ; une opération ne sert qu'une fois.
    static func match(_ charges: [Charge], movements: [Movement], year: Int, month: Int,
                      overrides: [Key: Override]) -> [String: Movement] {
        let start = Day.make(year, month, 1), end = ReportMonth(year: year, month: month).end
        // Une opération reliée à la main (quel que soit son mois) ne sert plus au rapprochement automatique.
        let taken = Set(overrides.values.compactMap { $0.linked?.id })
        var pool = movements.filter { $0.amountCents < 0 && $0.date >= start && $0.date < end && !taken.contains($0.id) }
        var out: [String: Movement] = [:]
        for c in charges {
            guard let planned = c.planned(month: month) else { continue }
            let o = overrides[Key(charge: c.id, month: month)]
            if o?.actualCents != nil || o?.notDue == true || o?.linked != nil { continue }
            let candidates = pool.enumerated().filter { isMatch(c, $0.element) }
            guard let best = candidates.min(by: { a, b in
                let da = abs(-a.element.amountCents - planned), db = abs(-b.element.amountCents - planned)
                return da != db ? da < db : a.element.date < b.element.date
            }) else { continue }
            out[c.id] = best.element
            pool.remove(at: best.offset)
        }
        return out
    }

    static func cell(_ c: Charge, month: Int, year: Int, override: Override?, matched: Movement?, today: Date) -> Cell {
        let planned = c.planned(month: month)
        if planned == nil || override?.notDue == true {
            return Cell(planned: planned, actual: override?.actualCents, state: .notDue, movementID: nil, manual: override?.notDue == true)
        }
        if let linked = override?.linked {
            let actual = -linked.amountCents
            return Cell(planned: planned, actual: actual, state: actual == planned ? .paid : .mismatch, movementID: linked.id,
                        manual: false, linked: true, elsewhere: override?.linkedElsewhere ?? false)
        }
        let actual = override?.actualCents ?? matched.map { -$0.amountCents }
        let manual = override?.actualCents != nil
        if let actual, let planned {
            return Cell(planned: planned, actual: actual, state: actual == planned ? .paid : .mismatch,
                        movementID: manual ? nil : matched?.id, manual: manual)
        }
        let now = Day.calendar.dateComponents([.year, .month, .day], from: today)
        let current = (now.year ?? year) * 12 + (now.month ?? month)
        let this = year * 12 + month
        var state = FixedChargeState.expected
        if this < current { state = .missing }
        else if this == current, let due = c.dueDay, (now.day ?? 1) > due + 5 { state = .missing }
        return Cell(planned: planned, actual: nil, state: state, movementID: nil, manual: false)
    }

    static func grid(_ charges: [Charge], movements: [Movement], overrides: [Key: Override], year: Int,
                     today: Date) -> [Key: Cell] {
        var out: [Key: Cell] = [:]
        for month in 1...12 {
            let matched = match(charges, movements: movements, year: year, month: month, overrides: overrides)
            for c in charges {
                out[Key(charge: c.id, month: month)] = cell(c, month: month, year: year, override: overrides[Key(charge: c.id, month: month)],
                                                            matched: matched[c.id], today: today)
            }
        }
        return out
    }

    /// Opérations proposées pour relier une charge à la main : débits de tous les comptes du mois (± `margin`
    /// jours), d'abord celles qui répondent au critère de la charge, puis par écart au montant prévu.
    static func candidates(_ c: Charge, movements: [Movement], year: Int, month: Int, margin: Int = 10) -> [Movement] {
        let cal = Day.calendar
        let start = cal.date(byAdding: .day, value: -margin, to: Day.make(year, month, 1))!
        let end = cal.date(byAdding: .day, value: margin, to: ReportMonth(year: year, month: month).end)!
        let planned = c.planned(month: month) ?? c.amountCents
        return movements.filter { $0.amountCents < 0 && $0.date >= start && $0.date < end }
            .sorted { a, b in
                let ma = isMatch(c, a), mb = isMatch(c, b)
                if ma != mb { return ma }
                let da = abs(-a.amountCents - planned), db = abs(-b.amountCents - planned)
                return da != db ? da < db : a.date < b.date
            }
    }

    /// Soldes du compte mois par mois. `startBalances` : solde réel au 1er du mois (mois déjà commencés) ;
    /// sinon fin réelle du mois précédent (fin prévue pour un mois à venir) ; janvier : `opening`.
    /// `endBalances` : solde réel en fin de mois (mois terminés), prioritaire sur le calcul.
    static func summaries(_ charges: [Charge], grid: [Key: Cell], year: Int, opening: Int, deposits: [Int: Int],
                          startBalances: [Int: Int], endBalances: [Int: Int] = [:], today: Date) -> [MonthSummary] {
        let now = Day.calendar.dateComponents([.year, .month], from: today)
        let current = (now.year ?? year) * 12 + (now.month ?? 1)
        let standard = monthlyDeposit(charges)
        var out: [MonthSummary] = []
        var previousEnd: Int?
        for month in 1...12 {
            // Charges payées depuis un autre compte : hors des soldes du compte des frais fixes.
            let cells = charges.compactMap { grid[Key(charge: $0.id, month: month)] }.filter { $0.state != .notDue && !$0.elsewhere }
            let toPay = cells.reduce(0) { $0 + ($1.planned ?? 0) }
            let paid = cells.reduce(0) { $0 + ($1.actual ?? 0) }
            let start = startBalances[month] ?? previousEnd ?? opening
            let deposit = deposits[month] ?? standard
            let plannedEnd = start + deposit - toPay
            let started = year * 12 + month <= current
            let realEnd: Int? = endBalances[month] ?? (started ? start + deposit - paid : nil)
            out.append(MonthSummary(month: month, start: start, deposit: deposit, toPay: toPay, paid: paid,
                                    plannedEnd: plannedEnd, realEnd: realEnd))
            previousEnd = realEnd ?? plannedEnd
        }
        return out
    }
}
