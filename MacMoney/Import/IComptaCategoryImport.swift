import Foundation
import SwiftData

/// Reprend seulement les catégories d'iCompta : ajoute celles qui manquent (même nom au même niveau = déjà
/// présente), avec leur hiérarchie, leur type et leur couleur. Ne touche ni aux comptes ni aux opérations.
@MainActor
enum IComptaCategoryImport {
    /// Emplacement habituel du fichier iCompta.
    nonisolated static var defaultSource: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Mobile Documents/com~apple~CloudDocs/Documents/COMPTES/2023.cdb")
    }

    /// Phrase de résultat pour l'interface.
    nonisolated static func message(_ r: Report) -> String {
        r.created == 0 ? "Toutes les catégories d'iCompta sont déjà là (\(r.alreadyPresent))."
                       : "\(r.created) catégorie(s) reprise(s) d'iCompta, \(r.alreadyPresent) déjà présente(s)."
    }

    struct Report: Equatable {
        var created = 0
        var alreadyPresent = 0
    }

    /// « r g b a » (0 à 1) → « RRGGBB » ; nil pour le noir (couleur par défaut d'iCompta) ou une valeur illisible.
    nonisolated static func hex(fromICompta text: String?) -> String? {
        guard let parts = text?.split(separator: " ").compactMap({ Double($0) }), parts.count >= 3,
              parts.prefix(3).allSatisfy({ (0...1).contains($0) }) else { return nil }
        let value = parts.prefix(3).reduce(UInt32(0)) { $0 << 8 | UInt32(($1 * 255).rounded()) }
        return value == 0 ? nil : Hex.format(value)
    }

    static func merge(source: URL, context: ModelContext) throws -> Report {
        let rows = try IComptaReader.read(source).categories
        let byID = Dictionary(rows.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        var all = try context.fetch(FetchDescriptor<Category>())
        var resolved: [String: Category] = [:]
        var report = Report()

        /// Catégorie Mac Money de la ligne iCompta, créée si besoin après son parent ; `depth` évite une boucle.
        func resolve(_ row: IComptaReader.CategoryRow, depth: Int) -> Category {
            if let done = resolved[row.id] { return done }
            let parentRow = depth < 30 ? byID[row.parentID] : nil
            let parent = parentRow.map { resolve($0, depth: depth + 1) }
            let key = CategoryPath.key(row.name)
            let existing = all.first { $0.sourceID == row.id }
                ?? all.first { CategoryPath.key($0.name) == key && $0.parent?.persistentModelID == parent?.persistentModelID }
            let category: Category
            if let existing {
                category = existing
                if category.sourceID == nil { category.sourceID = row.id }
                report.alreadyPresent += 1
            } else {
                category = Category(name: row.name, parent: parent, kind: (row.income && !row.expense) ? .income : .expense)
                category.order = row.index
                category.sourceID = row.id
                context.insert(category)
                all.append(category)
                report.created += 1
            }
            if category.colorHex == nil, let color = hex(fromICompta: row.color) { category.colorHex = color }
            resolved[row.id] = category
            return category
        }

        do {
            for row in rows { _ = resolve(row, depth: 0) }
            try context.save()
        } catch {
            context.rollback()
            throw error
        }
        return report
    }
}
