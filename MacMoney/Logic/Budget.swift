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

    /// Ratio donné à une ligne sans plafond mais avec des dépenses : barre pleine, en dépassement.
    static let fullBarRatio = 2.0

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
        var ratio: Double { capCents > 0 ? Double(spentCents) / Double(capCents) : (spentCents > 0 ? Budget.fullBarRatio : 0) }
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
                        .filter { e in !e.path.isEmpty }   // un chemin vide ne rattache rien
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

    /// Enveloppe proposée : ligne « par sous-catégorie » des rapports, plafond = moyenne des 6 derniers mois complets
    /// arrondie à la dizaine d'euros supérieure.
    struct Suggestion: Equatable, Identifiable {
        var path: [String]
        var capCents: Int
        var averageCents: Int
        /// Nombre de mois (sur 6) avec des dépenses.
        var months: Int
        var id: String { path.joined(separator: " › ") }
    }

    /// Mots (sans casse ni accents) qui écartent une catégorie des propositions : charges fixes et revenus.
    /// « fixe » : enveloppes « Frais fixes … » d'iCompta (charges fixes pas toujours reliées à une catégorie).
    static let excludedWords = ["credit", "emprunt", "pret", "assurance", "epargne", "impot", "salaire", "pension", "fixe"]

    /// `excluded` : chemins des catégories reliées à une charge fixe et des enveloppes existantes ; une ligne est
    /// écartée si son chemin commence l'un d'eux ou commence par l'un d'eux.
    static func suggestions(entries: [ReportEntry], current: ReportMonth, excluded: [[String]]) -> [Suggestion] {
        let months = current.lastMonths(7).dropLast()   // les 6 mois complets avant le mois en cours
        guard let first = months.first, let last = months.last else { return [] }
        let skipRoots = Set([Reports.uncategorized, Reports.transfers, Reports.loanRepayment].map(CategoryPath.key))
        let excludedKeys = excluded.filter { !$0.isEmpty }.map(key)   // un chemin vide n'écarte rien
        var net: [String: [Int: Int]] = [:]     // ligne → mois → montant signé
        var paths: [String: [String]] = [:]
        for e in entries where e.date >= first.start && e.date < last.end && e.kind != .income {
            let full = e.fullPath
            guard let root = full.first, !skipRoots.contains(CategoryPath.key(root)) else { continue }
            let line = Array(full.prefix(2))
            let id = key(line).joined(separator: "›")
            net[id, default: [:]][ReportMonth(containing: e.date).id, default: 0] += e.amountCents
            paths[id] = paths[id] ?? line
        }
        // Racines qui ont aussi des lignes à deux niveaux : leur ligne « racine seule » est écartée.
        let rootsWithSubLines = Set(paths.values.filter { $0.count >= 2 }.map { CategoryPath.key($0[0]) })
        return net.compactMap { id, byMonth -> Suggestion? in
            guard let path = paths[id] else { return nil }
            let k = key(path)
            if path.count == 1, rootsWithSubLines.contains(k[0]) { return nil }
            // Mots entiers uniquement (pluriel simple accepté) : « suspension » ne contient pas « pension ».
            let tokens = k.joined(separator: " ").split { !$0.isLetter }.map(String.init)
            if excludedWords.contains(where: { w in tokens.contains { $0 == w || $0 == w + "s" } }) { return nil }
            if excludedKeys.contains(where: { x in
                Array(x.prefix(k.count)) == k || Array(k.prefix(x.count)) == x
            }) { return nil }
            let spent = months.map { max(0, -(byMonth[$0.id] ?? 0)) }
            let active = spent.filter { $0 > 0 }.count
            guard active >= 3 else { return nil }
            let total = spent.reduce(0, +)
            let average = total / months.count
            // Plafond = total/6 arrondi au 1 000 centimes supérieur, sans tronquer la moyenne avant.
            let cap = (total + 6_000 - 1) / 6_000 * 1_000
            return Suggestion(path: path, capCents: cap, averageCents: average, months: active)
        }
        .sorted { $0.averageCents != $1.averageCents ? $0.averageCents > $1.averageCents : $0.id < $1.id }
    }

    /// (jour du mois, nombre de jours) si `today` est dans le mois.
    private static func position(_ month: ReportMonth, _ today: Date) -> (Int, Int)? {
        let d = Day.normalize(today)
        guard d >= month.start, d < month.end else { return nil }
        let days = Day.calendar.range(of: .day, in: .month, for: month.start)?.count ?? 30
        let day = Day.calendar.component(.day, from: d)
        return (day, days)
    }
}
