import Foundation

/// Choix du logo d'un bénéficiaire, sans base de données : réglage manuel (mot repère le plus long) d'abord, puis
/// enseigne de l'annuaire (logo déjà trouvé, ou recherche à lancer, au plus une fois par 30 jours après un échec).
enum PayeeLogoMatch {
    struct Entry: Equatable {
        var id: String
        /// Mot repère normalisé.
        var pattern: String
        var domain: String
        var hasImage: Bool
        var symbolName: String?
        var isManual: Bool
        var isDisabled: Bool
        var lastAttempt: Date?
    }

    enum Decision: Equatable {
        case show(String)
        case none
        case fetch(MerchantDirectory.Merchant)
    }

    static let retryDays = 30

    /// `pattern` en mots entiers dans `payee` (tous deux normalisés).
    static func contains(_ payee: String, pattern: String) -> Bool {
        !pattern.isEmpty && (" " + payee + " ").contains(" " + pattern + " ")
    }

    static func resolve(payee: String, entries: [Entry], today: Date) -> Decision {
        let text = ImportPipeline.normalize(payee)
        guard !text.isEmpty else { return .none }
        let manual = entries.filter { $0.isManual && contains(text, pattern: $0.pattern) }
            .max { $0.pattern.count < $1.pattern.count }
        if let m = manual {
            return !m.isDisabled && (m.hasImage || m.symbolName != nil) ? .show(m.id) : .none
        }
        guard let merchant = MerchantDirectory.match(payee: text) else { return .none }
        if let auto = entries.first(where: { !$0.isManual && $0.domain == merchant.domain }) {
            if auto.hasImage { return .show(auto.id) }
            if let last = auto.lastAttempt,
               let days = Day.calendar.dateComponents([.day], from: Day.normalize(last), to: Day.normalize(today)).day,
               days < retryDays { return .none }
        }
        return .fetch(merchant)
    }

    /// Mot repère proposé : mot-clé de l'enseigne reconnue, sinon premier mot d'au moins 3 lettres (hors nombres).
    static func suggestedPattern(_ payee: String) -> String {
        if let m = MerchantDirectory.match(payee: payee) { return ImportPipeline.normalize(m.keywords[0]) }
        let words = ImportPipeline.normalize(payee).split(separator: " ").map(String.init)
        return words.first { $0.count >= 3 && !$0.allSatisfy(\.isNumber) } ?? words.first ?? ""
    }
}
