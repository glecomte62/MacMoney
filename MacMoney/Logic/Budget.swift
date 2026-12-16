import Foundation

/// Calculs du budget à enveloppes, sans SwiftData : rattachement des opérations aux enveloppes, dépensé, reste,
/// rythme du mois et propositions (voir la spec du plan 10).
enum Budget {
    /// Enveloppe vue par les calculs : chemin de sa catégorie (principale d'abord) et plafond mensuel.
    struct Envelope: Equatable {
        var id: String
        var path: [String]
        var capCents: Int
    }

    enum Level: Equatable { case ok, warning, over }

    struct Line: Equatable, Identifiable {
        var id: String
        var path: [String]
        var capCents: Int
        /// Sorties − entrées d'argent du mois, borné à 0.
        var spentCents: Int
        var remainingCents: Int { capCents - spentCents }
        var level: Level { Budget.level(spentCents: spentCents, capCents: capCents) }
        /// Part du plafond dépensée (peut dépasser 1).
        var ratio: Double { capCents > 0 ? Double(spentCents) / Double(capCents) : (spentCents > 0 ? 2 : 0) }
    }

    struct Month: Equatable {
        var month: ReportMonth
        var lines: [Line]
        var capCents: Int { lines.reduce(0) { $0 + $1.capCents } }
        var spentCents: Int { lines.reduce(0) { $0 + $1.spentCents } }
        /// Net : les dépassements mangent les restes.
        var remainingCents: Int { capCents - spentCents }
    }

    /// Chemin comparé sans casse ni accents.
    static func key(_ path: [String]) -> [String] { path.map(CategoryPath.key) }

    /// Enveloppe la plus précise dont le chemin commence le chemin donné ; nil si aucune.
    static func envelope(for path: [String], among envelopes: [Envelope]) -> Envelope? {
        let k = key(path)
        return envelopes
            .filter { e in let ek = key(e.path); return ek.count <= k.count && Array(k.prefix(ek.count)) == ek }
            .max { $0.path.count < $1.path.count }
    }

    /// Lignes du mois dans l'ordre des enveloppes.
    static func month(_ envelopes: [Envelope], entries: [ReportEntry], month: ReportMonth) -> Month {
        var net: [String: Int] = [:]
        for e in entries where e.date >= month.start && e.date < month.end {
            guard let env = envelope(for: e.fullPath, among: envelopes) else { continue }
            net[env.id, default: 0] += e.amountCents
        }
        let lines = envelopes.map { env in
            Line(id: env.id, path: env.path, capCents: env.capCents, spentCents: max(0, -(net[env.id] ?? 0)))
        }
        return Month(month: month, lines: lines)
    }

    /// Vert sous 80 %, orange jusqu'à 100 % compris, rouge au-delà.
    static func level(spentCents: Int, capCents: Int) -> Level {
        guard capCents > 0 else { return spentCents > 0 ? .over : .ok }
        if spentCents > capCents { return .over }
        return spentCents * 10 >= capCents * 8 ? .warning : .ok
    }

    /// Montant « normal » dépensé à ce jour (plafond au prorata des jours écoulés) ; nil hors du mois.
    static func paceCents(capCents: Int, month: ReportMonth, today: Date) -> Int? {
        guard let (day, days) = position(month, today) else { return nil }
        return capCents * day / days
    }

    /// Reste à dépenser par jour jusqu'à la fin du mois (aujourd'hui compris) ; nil hors du mois ou sans reste.
    static func perDayCents(remainingCents: Int, month: ReportMonth, today: Date) -> Int? {
        guard remainingCents > 0, let (day, days) = position(month, today) else { return nil }
        return remainingCents / (days - day + 1)
    }

    /// Montant à mettre de côté pour un mois terminé : le reste net s'il est positif.
    static func toSave(_ m: Month) -> Int { max(0, m.remainingCents) }

    /// (jour du mois, nombre de jours) si `today` est dans le mois.
    private static func position(_ month: ReportMonth, _ today: Date) -> (Int, Int)? {
        let d = Day.normalize(today)
        guard d >= month.start, d < month.end else { return nil }
        let days = Day.calendar.range(of: .day, in: .month, for: month.start)?.count ?? 30
        let day = Day.calendar.component(.day, from: d)
        return (day, days)
    }
}
