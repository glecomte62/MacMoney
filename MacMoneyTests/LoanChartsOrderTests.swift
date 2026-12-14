import XCTest
@testable import MacMoney

/// « Durée restante des prêts » : du prêt qui finit le plus tôt au plus tard ; les couleurs ne changent pas.
@MainActor
final class LoanChartsOrderTests: XCTestCase {
    private func loan(_ name: String, _ color: Int, end: Date?) -> LoanOutlook.Projection {
        LoanOutlook.Projection(key: name, name: name, colorIndex: color, remainingCents: 100_000, monthlyCents: 1_000,
                               endMonth: end, isEstimated: false, points: [])
    }

    func testSortedByEndMonthAscending() {
        let sorted = LoanChartsView.byEnd([
            loan("Immobilier", 0, end: Day.make(2045, 4, 1)),
            loan("Regroupement", 1, end: Day.make(2030, 11, 1)),
            loan("Sans durée", 2, end: nil),
            loan("Caravane", 3, end: Day.make(2031, 7, 1)),
            loan("Voiture", 4, end: Day.make(2029, 5, 1)),
            loan("Atelier", 5, end: Day.make(2030, 11, 1)),
        ])
        XCTAssertEqual(sorted.map(\.name), ["Voiture", "Atelier", "Regroupement", "Caravane", "Immobilier"])
        XCTAssertEqual(sorted.map(\.colorIndex), [4, 5, 1, 3, 0], "chaque prêt garde sa couleur")
    }
}
