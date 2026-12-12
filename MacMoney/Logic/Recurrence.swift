import Foundation

enum RecurrenceUnit: String, CaseIterable, Identifiable, Codable {
    case day, week, month, year
    var id: String { rawValue }

    var component: Calendar.Component {
        switch self {
        case .day: .day
        case .week: .weekOfYear
        case .month: .month
        case .year: .year
        }
    }

    /// « jour », « semaine »… ; au pluriel pour « tous les 3 … ».
    func noun(plural: Bool) -> String {
        switch self {
        case .day: plural ? "jours" : "jour"
        case .week: plural ? "semaines" : "semaine"
        case .month: "mois"
        case .year: plural ? "ans" : "an"
        }
    }

    /// Code iCompta (`frequencyUnit`).
    init?(iCompta code: Int) {
        switch code {
        case 0: self = .day
        case 1: self = .week
        case 2: self = .month
        case 3: self = .year
        default: return nil
        }
    }
}

/// Règle de récurrence d'une échéance (pure).
struct Recurrence: Equatable {
    var first: Date
    var unit: RecurrenceUnit
    /// Tous les `every` unités ; 0 = une seule fois.
    var every: Int
    /// Nombre total d'occurrences ; nil = sans fin.
    var count: Int?

    var isOnce: Bool { every <= 0 }
    /// Nombre total d'occurrences effectif (une seule fois = 1).
    var total: Int? { isOnce ? 1 : count }

    /// Date de l'occurrence de rang `index` (0 = première), calculée depuis la première date : un 31 reste
    /// en fin de mois (31 janv., 28 févr., 31 mars).
    func date(at index: Int) -> Date {
        guard index > 0, !isOnce else { return Day.normalize(first) }
        return Day.normalize(Day.calendar.date(byAdding: unit.component, value: index * every, to: first) ?? first)
    }

    func isFinished(next index: Int) -> Bool { total.map { index >= $0 } ?? false }

    /// Rangs à partir de `next` dont la date est au plus `limit`.
    func indices(from next: Int, through limit: Date, max: Int = 1_000) -> [Int] {
        var out: [Int] = []
        var i = next
        let end = Day.normalize(limit)
        while !isFinished(next: i), date(at: i) <= end, out.count < max { out.append(i); i += 1 }
        return out
    }

    /// Premier rang dont la date est au moins `day`.
    func firstIndex(onOrAfter day: Date) -> Int {
        let d = Day.normalize(day)
        if isOnce { return date(at: 0) >= d ? 0 : 1 }
        var lo = 0, hi = 1
        while date(at: hi) < d { lo = hi; hi *= 2; if hi > 100_000 { break } }
        while lo < hi { let mid = (lo + hi) / 2; if date(at: mid) < d { lo = mid + 1 } else { hi = mid } }
        return lo
    }

    /// « Une fois », « Tous les mois », « Toutes les 2 semaines », « Tous les 3 mois ».
    var label: String {
        if isOnce { return "Une fois" }
        let feminine = unit == .week
        if every == 1 { return (feminine ? "Toutes les " : "Tous les ") + unit.noun(plural: true) }
        return (feminine ? "Toutes les " : "Tous les ") + "\(every) " + unit.noun(plural: true)
    }

    /// « 12 restantes », « sans fin », « terminée ».
    func remainingLabel(next index: Int) -> String {
        guard let total else { return "sans fin" }
        let left = max(0, total - index)
        return left == 0 ? "terminée" : (left == 1 ? "1 restante" : "\(left) restantes")
    }
}
