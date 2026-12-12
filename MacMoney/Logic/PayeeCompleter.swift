import Foundation

enum PayeeCompleter {
    /// Noms commençant par la saisie (les plus utilisés d'abord), puis ceux qui la contiennent.
    static func suggestions(_ input: String, in names: [(name: String, useCount: Int)], limit: Int = 8) -> [String] {
        let q = CategoryPath.key(input)
        guard !q.isEmpty else { return [] }
        let keyed = names.map { (name: $0.name, count: $0.useCount, key: CategoryPath.key($0.name)) }
        let prefix = keyed.filter { $0.key.hasPrefix(q) }.sorted { ($0.count, $1.name) > ($1.count, $0.name) }
        let contains = keyed.filter { !$0.key.hasPrefix(q) && $0.key.contains(q) }.sorted { ($0.count, $1.name) > ($1.count, $0.name) }
        return Array((prefix + contains).map(\.name).prefix(limit))
    }
}
