import Foundation
import SwiftData

/// Créer, renommer, déplacer et supprimer des catégories. Chaque opération enregistre (ou annule tout).
@MainActor
enum CategoryStore {
    enum Failure: Error, Equatable, LocalizedError {
        case emptyName, duplicate(String), cycle, sameAsReplacement

        var errorDescription: String? {
            switch self {
            case .emptyName: "Le nom de la catégorie est vide."
            case .duplicate(let name): "Une catégorie « \(name) » existe déjà à cet endroit."
            case .cycle: "Une catégorie ne peut pas être rangée dans elle-même ni dans ses sous-catégories."
            case .sameAsReplacement: "La catégorie de remplacement doit être une autre catégorie."
            }
        }
    }

    static func children(of parent: Category?, context: ModelContext) throws -> [Category] {
        let id = parent?.persistentModelID
        return try context.fetch(FetchDescriptor<Category>()).filter { $0.parent?.persistentModelID == id }
    }

    private static func cleanName(_ name: String) throws -> String {
        let n = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !n.isEmpty else { throw Failure.emptyName }
        return n
    }

    private static func checkUnique(_ name: String, under parent: Category?, excluding: Category?, context: ModelContext) throws {
        let key = CategoryPath.key(name)
        let clash = try children(of: parent, context: context).contains {
            $0.persistentModelID != excluding?.persistentModelID && CategoryPath.key($0.name) == key
        }
        if clash { throw Failure.duplicate(name) }
    }

    private static func save(_ context: ModelContext) throws {
        do { try context.save() } catch { context.rollback(); throw error }
    }

    @discardableResult
    static func create(name: String, parent: Category?, context: ModelContext) throws -> Category {
        let n = try cleanName(name)
        try checkUnique(n, under: parent, excluding: nil, context: context)
        let c = Category(name: n, parent: parent, kind: parent?.kind ?? .expense)
        c.order = (try children(of: parent, context: context).map(\.order).max() ?? -1) + 1
        context.insert(c)
        try save(context)
        return c
    }

    static func rename(_ category: Category, to name: String, context: ModelContext) throws {
        let n = try cleanName(name)
        try checkUnique(n, under: category.parent, excluding: category, context: context)
        category.name = n
        try save(context)
    }

    /// Range `category` sous `newParent` (nil = premier niveau), en dernier.
    static func move(_ category: Category, to newParent: Category?, context: ModelContext) throws {
        var p = newParent
        var guardCount = 0
        while let current = p, guardCount < 50 {
            if current.persistentModelID == category.persistentModelID { throw Failure.cycle }
            p = current.parent
            guardCount += 1
        }
        guard category.parent?.persistentModelID != newParent?.persistentModelID else { return }
        try checkUnique(category.name, under: newParent, excluding: category, context: context)
        category.order = (try children(of: newParent, context: context).map(\.order).max() ?? -1) + 1
        category.parent = newParent
        try save(context)
    }

    /// Nombre d'opérations ayant au moins une ventilation dans chaque catégorie.
    static func usageCounts(context: ModelContext) -> [PersistentIdentifier: Int] {
        let splits = (try? context.fetch(FetchDescriptor<Split>())) ?? []
        var seen: [PersistentIdentifier: Set<PersistentIdentifier>] = [:]
        for s in splits {
            guard let c = s.category, let t = s.transaction else { continue }
            seen[c.persistentModelID, default: []].insert(t.persistentModelID)
        }
        return seen.mapValues(\.count)
    }

    static func usageCount(_ category: Category, context: ModelContext) -> Int {
        usageCounts(context: context)[category.persistentModelID] ?? 0
    }

    /// Ventilations et bénéficiaires passent à `replacement` (ou sans catégorie) ; les sous-catégories
    /// remontent d'un niveau ; puis la catégorie est supprimée.
    static func delete(_ category: Category, replacement: Category?, context: ModelContext) throws {
        let id = category.persistentModelID
        if replacement?.persistentModelID == id { throw Failure.sameAsReplacement }
        for s in try context.fetch(FetchDescriptor<Split>()) where s.category?.persistentModelID == id {
            s.category = replacement
        }
        for p in try context.fetch(FetchDescriptor<Payee>()) where p.lastCategory?.persistentModelID == id {
            p.lastCategory = replacement
        }
        for child in Array(category.children) { child.parent = category.parent }
        context.delete(category)
        try save(context)
    }

    // MARK: glisser-déposer

    /// Identifiant texte d'une catégorie enregistrée (pour le glisser-déposer).
    static func token(_ category: Category) -> String? {
        (try? JSONEncoder().encode(category.persistentModelID)).map { $0.base64EncodedString() }
    }

    static func category(token: String, context: ModelContext) -> Category? {
        guard let data = Data(base64Encoded: token),
              let id = try? JSONDecoder().decode(PersistentIdentifier.self, from: data) else { return nil }
        return context.model(for: id) as? Category
    }
}
