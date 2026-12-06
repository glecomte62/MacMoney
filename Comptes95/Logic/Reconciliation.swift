import Foundation
import SwiftData

@MainActor
enum Reconciliation {
    /// Écart entre le solde du relevé et le solde pointé (0 = rapprochement possible).
    nonisolated static func difference(clearedCents: Int, statementCents: Int) -> Int { statementCents - clearedCents }

    /// Passe les opérations pointées du compte à « rapprochée ». Renvoie leur nombre.
    @discardableResult
    static func finish(account: Account, context: ModelContext) throws -> Int {
        let cleared = account.transactions.filter { $0.status == .cleared }
        do {
            for t in cleared { t.status = .reconciled }
            try context.save()
        } catch {
            context.rollback()
            throw error
        }
        return cleared.count
    }
}
