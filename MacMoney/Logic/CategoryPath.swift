import Foundation
import SwiftData

enum CategoryPath {
    static func key(_ s: String) -> String {
        s.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "fr_FR"))
            .trimmingCharacters(in: .whitespaces)
    }

    static func components(_ path: String) -> [String] {
        path.replacingOccurrences(of: "›", with: ":")
            .split(separator: ":")
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
    }

    /// Clé de comparaison d'un chemin, quelle que soit la façon de l'écrire (« › » ou « : », casse, accents).
    static func normalizedKey(_ path: String) -> String {
        components(path).map(key).joined(separator: "›")
    }

    /// Trouve la catégorie du chemin (insensible à la casse et aux accents) ; la crée si demandé.
    @MainActor
    static func resolve(_ path: String, in context: ModelContext, create: Bool) throws -> Category? {
        let parts = components(path)
        guard !parts.isEmpty else { return nil }
        var all = try context.fetch(FetchDescriptor<Category>())
        var parent: Category?
        for part in parts {
            let k = key(part)
            if let found = all.first(where: { key($0.name) == k && $0.parent?.persistentModelID == parent?.persistentModelID }) {
                parent = found
            } else {
                guard create else { return nil }
                let c = Category(name: part, parent: parent, kind: parent?.kind ?? .expense)
                context.insert(c)
                all.append(c)
                parent = c
            }
        }
        return parent
    }
}
