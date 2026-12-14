import Foundation

extension Account {
    /// Banque affichée avec le logo en tête du registre : celle choisie dans la fiche du compte, sinon celle de
    /// la liaison bancaire, sinon une banque connue reconnue dans le nom du compte ; nil si aucune.
    var bankDisplayName: String? {
        let chosen = bankName.trimmingCharacters(in: .whitespaces)
        if !chosen.isEmpty { return chosen }
        if let linked = bankLinks.lazy.map({ $0.aspspName.trimmingCharacters(in: .whitespaces) }).first(where: { !$0.isEmpty }) {
            return linked
        }
        return BankDirectory.match(accountName: name)?.name
    }
}
