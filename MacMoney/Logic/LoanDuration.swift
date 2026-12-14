import Foundation

/// Durée d'un prêt sans conditions saisies : mois de la dernière mensualité, déduit au besoin du nombre de
/// mensualités (total et première) ou des mensualités restantes. Convention de `LoanOutlook` : les mensualités
/// restantes sont celles des mois suivant le mois en cours, jusqu'au mois de fin compris.
@MainActor
enum LoanDuration {
    /// Manière de saisir la durée dans la fiche du compte.
    enum Mode: String, CaseIterable, Identifiable {
        case endMonth, totalCount, remainingCount
        var id: String { rawValue }
        var title: String {
            switch self {
            case .endMonth: "Dernière mensualité"
            case .totalCount: "Nombre de mensualités"
            case .remainingCount: "Mensualités restantes"
            }
        }
    }

    /// Dernière mensualité d'un prêt de `count` mensualités dont la première tombe le mois `first`.
    static func endMonth(first: Date, count: Int) -> Date? {
        guard count > 0 else { return nil }
        return Day.calendar.date(byAdding: .month, value: count - 1, to: LoanOutlook.monthStart(first))
    }

    /// Dernière mensualité quand il en reste `remaining` après le mois en cours.
    static func endMonth(remaining: Int, today: Date) -> Date? {
        guard remaining > 0 else { return nil }
        return Day.calendar.date(byAdding: .month, value: remaining, to: LoanOutlook.monthStart(today))
    }

    /// Mensualités restantes jusqu'au mois de fin (0 si la fin est passée ou ce mois-ci).
    static func remaining(end: Date, today: Date) -> Int {
        max(Day.calendar.dateComponents([.month], from: LoanOutlook.monthStart(today), to: LoanOutlook.monthStart(end)).month ?? 0, 0)
    }
}
