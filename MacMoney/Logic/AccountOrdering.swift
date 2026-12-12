import Foundation
import SwiftData

/// Ordre d'affichage des comptes : groupes par ordre, puis comptes sans groupe ; dans chaque bloc, par ordre puis nom.
@MainActor
enum AccountOrdering {
    static func block(_ accounts: [Account], group: AccountGroup?) -> [Account] {
        let id = group?.persistentModelID
        return accounts.filter { $0.group?.persistentModelID == id }
            .sorted(by: inDisplayOrder)
    }

    static func inDisplayOrder(_ a: Account, _ b: Account) -> Bool { (a.order, a.name) < (b.order, b.name) }
    static func inDisplayOrder(_ a: AccountGroup, _ b: AccountGroup) -> Bool { (a.order, a.name) < (b.order, b.name) }

    static func displayed(accounts: [Account], groups: [AccountGroup]) -> [Account] {
        groups.sorted(by: inDisplayOrder).flatMap { block(accounts, group: $0) }
            + block(accounts, group: nil)
    }

    /// Place `account` dans `group`, juste avant `target` (ou en fin de groupe si nil ou hors du groupe),
    /// puis renumérote tous les comptes dans l'ordre affiché.
    /// `accounts` doit contenir TOUS les comptes (cachés compris) et `groups` tous les groupes ;
    /// un compte dont le groupe est absent de `groups` n'est jamais perdu (placé à la fin).
    /// Si `target` est `account` lui-même, rien ne change.
    static func move(_ account: Account, before target: Account?, into group: AccountGroup?,
                     accounts: [Account], groups: [AccountGroup], context: ModelContext) throws {
        if let target, target.persistentModelID == account.persistentModelID { return }
        do {
            account.group = group
            let others = accounts.filter { $0.persistentModelID != account.persistentModelID }
            var targetBlock = block(others, group: group)
            if let target, let i = targetBlock.firstIndex(where: { $0.persistentModelID == target.persistentModelID }) {
                targetBlock.insert(account, at: i)
            } else {
                targetBlock.append(account)
            }
            let slots: [AccountGroup?] = groups.sorted(by: inDisplayOrder) + [nil]
            var ordered: [Account] = []
            for g in slots {
                ordered += g?.persistentModelID == group?.persistentModelID ? targetBlock : block(others, group: g)
            }
            let placed = Set(ordered.map(\.persistentModelID))
            ordered += (others + [account]).filter { !placed.contains($0.persistentModelID) }
                .sorted(by: inDisplayOrder)
            for (i, a) in ordered.enumerated() { a.order = i }
            try context.save()
        } catch {
            context.rollback()
            throw error
        }
    }
}
