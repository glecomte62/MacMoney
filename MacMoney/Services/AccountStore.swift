import Foundation
import SwiftData

@MainActor
enum AccountStore {
    /// Nombre de virements de ce compte dont l'autre côté est dans un autre compte.
    static func linkedTransferCount(_ account: Account, context: ModelContext) -> Int {
        let own = account.persistentModelID
        return account.transactions.filter { t in
            guard t.transferGroupID != nil, let peer = try? TransactionStore.peer(of: t, context: context) else { return false }
            return peer.account?.persistentModelID != own
        }.count
    }

    /// Supprime le compte et ses opérations. Les contreparties des virements, dans les autres
    /// comptes, sont conservées comme opérations simples (sans catégorie).
    static func delete(_ account: Account, context: ModelContext) throws {
        do {
            let own = account.persistentModelID
            for t in account.transactions where t.transferGroupID != nil {
                if let peer = try TransactionStore.peer(of: t, context: context),
                   peer.account?.persistentModelID != own {
                    peer.transferGroupID = nil
                }
            }
            context.delete(account)
            try context.save()
        } catch {
            context.rollback()
            throw error
        }
    }
}
