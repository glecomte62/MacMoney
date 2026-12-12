import Foundation
import SwiftData

/// Arbre des catégories aplati pour l'affichage : parcours en profondeur, frères triés par ordre puis nom.
enum CategoryTree {
    struct Row: Identifiable {
        var category: Category
        var depth: Int
        var hasChildren: Bool
        var id: PersistentIdentifier { category.persistentModelID }
    }

    static func rows(_ all: [Category], collapsed: Set<PersistentIdentifier>) -> [Row] {
        var byParent: [PersistentIdentifier?: [Category]] = [:]
        for c in all { byParent[c.parent?.persistentModelID, default: []].append(c) }
        for key in byParent.keys {
            byParent[key]?.sort { ($0.order, CategoryPath.key($0.name)) < ($1.order, CategoryPath.key($1.name)) }
        }
        var out: [Row] = []
        func walk(_ parent: PersistentIdentifier?, depth: Int) {
            guard depth < 20 else { return }
            for c in byParent[parent] ?? [] {
                let kids = byParent[c.persistentModelID] ?? []
                out.append(Row(category: c, depth: depth, hasChildren: !kids.isEmpty))
                if !collapsed.contains(c.persistentModelID) { walk(c.persistentModelID, depth: depth + 1) }
            }
        }
        walk(nil, depth: 0)
        return out
    }
}
