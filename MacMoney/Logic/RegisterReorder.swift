import Foundation

/// Glisser-déposer dans le registre : nouvelle place d'une opération dans le livre (date, ordre du jour).
enum RegisterReorder {
    struct Item: Equatable {
        var id: UUID
        var date: Date
        var sortIndex: Int
    }

    struct Result: Equatable {
        /// Nouvelle date (celle de l'opération si elle ne change pas).
        var date: Date
        /// Ordre du jour des opérations de cette date, déplacée comprise.
        var sortIndexes: [UUID: Int]
    }

    /// `book` : toutes les opérations du compte ; `shown` : identifiants dans l'ordre affiché ; `offset` : place du
    /// dépôt dans `shown` (avant la ligne `offset`) ; `descending` : les plus récentes en haut.
    /// L'opération garde sa date si elle vaut celle d'une des lignes voisines, sinon prend celle de la ligne du
    /// dessous (du dessus tout en bas). nil si rien ne change.
    static func move(_ id: UUID, book: [Item], shown: [UUID], offset: Int, descending: Bool) -> Result? {
        guard let moved = book.first(where: { $0.id == id }) else { return nil }
        let display = shown.filter { $0 != id }
        let removedBefore = shown.prefix(max(0, min(offset, shown.count))).contains(id) ? 1 : 0
        let k = max(0, min(offset - removedBefore, display.count))
        let byID = Dictionary(book.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        let above = k > 0 ? byID[display[k - 1]] : nil
        let below = k < display.count ? byID[display[k]] : nil
        let date: Date
        if above?.date == moved.date || below?.date == moved.date { date = moved.date }
        else if let d = (below ?? above)?.date { date = d }
        else { return nil }

        // Ordre du livre (ancien → récent) sans l'opération, puis insertion entre ses voisins du livre.
        var ordered = book.filter { $0.id != id }.sorted { ($0.date, $0.sortIndex, $0.id.uuidString) < ($1.date, $1.sortIndex, $1.id.uuidString) }
        let older = descending ? below : above, newer = descending ? above : below
        var at: Int
        if let o = older, o.date == date, let i = ordered.firstIndex(where: { $0.id == o.id }) { at = i + 1 }
        else if let n = newer, n.date == date, let i = ordered.firstIndex(where: { $0.id == n.id }) { at = i }
        else if older == nil || older!.date < date { at = ordered.firstIndex { $0.date >= date } ?? ordered.count }
        else { at = ordered.lastIndex { $0.date <= date }.map { $0 + 1 } ?? 0 }
        var placed = moved
        placed.date = date
        ordered.insert(placed, at: at)
        let day = ordered.filter { $0.date == date }
        if date == moved.date {
            let before = book.filter { $0.date == date }.sorted { ($0.sortIndex, $0.id.uuidString) < ($1.sortIndex, $1.id.uuidString) }
            if before.map(\.id) == day.map(\.id) { return nil }
        }
        return Result(date: date, sortIndexes: Dictionary(uniqueKeysWithValues: day.enumerated().map { ($0.element.id, $0.offset) }))
    }
}
