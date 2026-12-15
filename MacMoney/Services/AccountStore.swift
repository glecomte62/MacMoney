import Foundation
import SwiftData

@MainActor
enum AccountStore {
    /// Donne une clé aux comptes qui n'en ont pas (bases créées avant Mac Money). Renvoie leur nombre.
    @discardableResult
    static func assignMissingKeys(context: ModelContext) throws -> Int {
        let missing = try context.fetch(FetchDescriptor<Account>(predicate: #Predicate { $0.key == "" }))
        guard !missing.isEmpty else { return 0 }
        for a in missing { a.key = UUID().uuidString }
        do { try context.save() } catch { context.rollback(); throw error }
        return missing.count
    }

    /// Nombre de virements de ce compte dont l'autre côté est dans un autre compte.
    static func linkedTransferCount(_ account: Account, context: ModelContext) -> Int {
        let own = account.persistentModelID
        return account.transactions.filter { t in
            guard t.transferGroupID != nil, let peer = try? TransactionStore.peer(of: t, context: context) else { return false }
            return peer.account?.persistentModelID != own
        }.count
    }

    /// Question posée avant la suppression (nombre de virements qui deviendront des opérations simples).
    static func deleteConfirmation(_ account: Account, context: ModelContext) -> String {
        var text = "Supprimer le compte « \(account.name) » et toutes ses opérations ?"
        if account.modelContext != nil {
            let n = linkedTransferCount(account, context: context)
            if n > 0 { text += " \(n) virement(s) vers d'autres comptes deviendront des opérations simples." }
        }
        return text
    }

    /// Suppression depuis l'interface : sauvegarde de la base d'abord (sans elle, rien n'est supprimé), puis
    /// suppression ; l'historique d'annulation est vidé (il viserait des opérations disparues).
    static func deleteAfterBackup(_ account: Account, context: ModelContext, prefs: AppPreferences) throws {
        let key = account.key
        // Base en mémoire (URL /dev/null) : rien à sauvegarder.
        if let store = context.container.configurations.first?.url, store.path != "/dev/null",
           FileManager.default.fileExists(atPath: store.path) {
            do { try Backup.run(storeURL: store, reason: "avant-suppression-compte") }
            catch { throw DeleteError.backupFailed(error.localizedDescription) }
        }
        try delete(account, context: context)
        context.undoManager?.removeAllActions()
        prefs.removeColumnCustomization(forAccount: key)
    }

    enum DeleteError: LocalizedError {
        case backupFailed(String)
        var errorDescription: String? {
            switch self { case .backupFailed(let m): "Compte non supprimé (sauvegarde impossible) : \(m)" }
        }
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
            // Ventilations : les contreparties dans d'autres comptes restent, sans lien ; une ventilation d'un autre
            // compte dont la contrepartie disparaît garde le compte mémorisé (effacé avec lui).
            for t in account.transactions {
                for child in try TransactionStore.splitPeers(of: t, context: context) where child.account?.persistentModelID != own {
                    child.splitParentUID = nil
                }
                if let parent = try TransactionStore.splitParent(of: t, context: context) {
                    for s in parent.splits where s.linkedTransactionUID == t.uid { s.linkedTransactionUID = nil }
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
