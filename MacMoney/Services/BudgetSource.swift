import Foundation
import SwiftData

/// Du modèle vers les calculs du budget : enveloppes, entrées des rapports (comptes inclus dans le total, prêts
/// ignorés, virements internes et opérations prévues exclus), mois et propositions.
@MainActor
enum BudgetSource {
    /// Enveloppes dans leur ordre ; celles sans catégorie (catégorie supprimée) sont ignorées.
    static func envelopes(context: ModelContext) -> [Budget.Envelope] {
        ((try? BudgetStore.envelopes(context: context)) ?? []).compactMap { e in
            guard let c = e.category else { return nil }
            return Budget.Envelope(id: e.uid.uuidString, path: c.path.components(separatedBy: " › "), capCents: e.monthlyCents)
        }
    }

    /// Toutes les entrées des rapports (à garder dans le `DataCache`, clé `budget.entries`).
    static func entries(context: ModelContext) -> [ReportEntry] {
        let accounts = (try? context.fetch(FetchDescriptor<Account>())) ?? []
        return ReportSource.entries(accounts: ReportSource.accounts(accounts))
    }

    static func month(_ month: ReportMonth, entries: [ReportEntry], context: ModelContext) -> Budget.Month {
        Budget.month(envelopes(context: context), entries: entries, month: month)
    }

    /// Propositions : catégories reliées à une charge fixe et enveloppes existantes écartées.
    static func suggestions(entries: [ReportEntry], current: ReportMonth, context: ModelContext) -> [Budget.Suggestion] {
        let charges = (try? context.fetch(FetchDescriptor<FixedCharge>())) ?? []
        let excluded = charges.compactMap { $0.category?.path.components(separatedBy: " › ") }
            + envelopes(context: context).map(\.path)
        return Budget.suggestions(entries: entries, current: current, excluded: excluded)
    }
}
