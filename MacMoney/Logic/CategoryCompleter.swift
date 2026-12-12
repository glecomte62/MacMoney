import Foundation

/// Suggestions du champ Catégorie pendant la frappe (sans casse ni accents, mots dans n'importe quel ordre).
enum CategoryCompleter {
    static func suggestions(_ input: String, paths: [String], limit: Int = 8) -> [String] {
        let words = ImportPipeline.normalize(input).split(separator: " ").map(String.init)
        guard let first = words.first else { return [] }
        let typed = CategoryPath.normalizedKey(input)
        let scored: [(score: Int, path: String)] = paths.compactMap { path in
            guard CategoryPath.normalizedKey(path) != typed else { return nil }
            let levels = CategoryPath.components(path).map(ImportPipeline.normalize)
            let full = levels.joined(separator: " ")
            guard words.allSatisfy({ full.contains($0) }) else { return nil }
            let lastWords = (levels.last ?? "").split(separator: " ")
            let allWords = full.split(separator: " ")
            let score = lastWords.contains { $0.hasPrefix(first) } ? 0 : allWords.contains { $0.hasPrefix(first) } ? 1 : 2
            return (score, path)
        }
        return scored
            .sorted { $0.score != $1.score ? $0.score < $1.score : $0.path.localizedStandardCompare($1.path) == .orderedAscending }
            .prefix(limit).map(\.path)
    }

    /// « [Ép » → « [Épargne fictive] » : comptes pour un virement.
    static func transferSuggestions(_ input: String, accounts: [String], limit: Int = 8) -> [String] {
        let t = input.trimmingCharacters(in: .whitespaces)
        guard t.hasPrefix("["), !t.hasSuffix("]") else { return [] }
        let query = ImportPipeline.normalize(String(t.dropFirst()))
        return accounts
            .filter { query.isEmpty || ImportPipeline.normalize($0).contains(query) }
            .sorted { $0.localizedStandardCompare($1) == .orderedAscending }
            .prefix(limit).map { "[\($0)]" }
    }
}
