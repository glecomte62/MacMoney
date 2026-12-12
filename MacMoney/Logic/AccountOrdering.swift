import Foundation
import SwiftData

/// Ordre d'affichage des comptes : groupes par ordre, puis comptes sans groupe ; dans chaque bloc, par ordre puis nom.
@MainActor
enum AccountOrdering {
    static func block(_ accounts: [Account], group: AccountGroup?) -> [Account] {
        let id = group?.persistentModelID
        return accounts.filter { $0.group?.persistentModelID == id }
            .sorted { ($0.order, $0.name) < ($1.order, $1.name) }
    }

    static func displayed(accounts: [Account], groups: [AccountGroup]) -> [Account] {
        groups.sorted { ($0.order, $0.name) < ($1.order, $1.name) }.flatMap { block(accounts, group: $0) }
            + block(accounts, group: nil)
    }

    /// Place `account` dans `group`, juste avant `target` (ou en fin de groupe si nil ou hors du groupe),
    /// puis renumérote tous les comptes dans l'ordre affiché.
    static func move(_ account: Account, before target: Account?, into group: AccountGroup?,
                     accounts: [Account], groups: [AccountGroup], context: ModelContext) throws {
        do {
            account.group = group
            let others = accounts.filter { $0.persistentModelID != account.persistentModelID }
            var targetBlock = block(others, group: group)
            if let target, let i = targetBlock.firstIndex(where: { $0.persistentModelID == target.persistentModelID }) {
                targetBlock.insert(account, at: i)
            } else {
                targetBlock.append(account)
            }
            let sortedGroups = groups.sorted { ($0.order, $0.name) < ($1.order, $1.name) }
            var ordered: [Account] = []
            for g in sortedGroups as [AccountGroup?] + [nil] {
                ordered += g?.persistentModelID == group?.persistentModelID ? targetBlock : block(others, group: g)
            }
            for (i, a) in ordered.enumerated() { a.order = i }
            try context.save()
        } catch {
            context.rollback()
            throw error
        }
    }
}
