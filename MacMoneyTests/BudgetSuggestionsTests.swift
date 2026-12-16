import XCTest
@testable import MacMoney

final class BudgetSuggestionsTests: XCTestCase {
    let current = ReportMonth(year: 2026, month: 12)

    func entry(_ month: Int, _ cents: Int, _ path: [String], kind: CategoryKind = .expense) -> ReportEntry {
        ReportEntry(date: Day.make(2026, month, 10), amountCents: cents, kind: kind, root: path[0], sub: nil,
                    payee: "Fictif", account: "Courant fictif", path: path)
    }

    func testSuggestionsAverageOverSixFullMonthsRoundedUpToTenEuros() {
        // Courses : 6 mois de juin à novembre, 300,50 € par mois → moyenne 300,50 → 310 €.
        var entries = (6...11).map { entry($0, -30_050, ["Reste à vivre", "Courses", "Marché"]) }
        // Horeca : 3 mois seulement (100 € chacun) → moyenne 50 € → 50 €.
        entries += [7, 9, 11].map { entry($0, -10_000, ["Reste à vivre", "Horeca"]) }
        // Cadeaux : 2 mois → écarté (moins de 3 mois sur 6).
        entries += [8, 10].map { entry($0, -5_000, ["Reste à vivre", "Cadeaux"]) }
        // Mois en cours et mois trop ancien : ignorés.
        entries += [entry(12, -99_900, ["Reste à vivre", "Courses"]), entry(5, -99_900, ["Reste à vivre", "Courses"])]
        let s = Budget.suggestions(entries: entries, current: current, excluded: [])
        XCTAssertEqual(s.map(\.path), [["Reste à vivre", "Courses"], ["Reste à vivre", "Horeca"]])
        XCTAssertEqual(s.map(\.capCents), [31_000, 5_000])
        XCTAssertEqual(s.map(\.months), [6, 3])
    }

    func testExclusions() {
        var entries: [ReportEntry] = []
        for m in 6...11 {
            entries.append(entry(m, -50_000, ["Crédits & emprunts", "Prêt auto"]))       // mot exclu
            entries.append(entry(m, -4_000, ["Frais fixes", "Assurance auto"]))          // mot exclu
            entries.append(entry(m, 200_000, ["Salaire"], kind: .income))                // revenu
            entries.append(entry(m, -20_000, ["Énergie", "Électricité"]))                // charge fixe
            entries.append(entry(m, -6_000, ["Reste à vivre", "Voiture"]))               // enveloppe existante
            entries.append(entry(m, -7_000, [Reports.uncategorized]))                    // sans catégorie
            entries.append(entry(m, -8_000, ["Reste à vivre", "Horeca"]))                // gardé
        }
        let s = Budget.suggestions(entries: entries, current: current,
                                   excluded: [["Énergie", "Électricité"], ["Reste à vivre", "Voiture"]])
        XCTAssertEqual(s.map(\.path), [["Reste à vivre", "Horeca"]])
    }

    func testRootCategoryWithoutChildIsItsOwnLine() {
        let entries = (6...11).map { entry($0, -2_000, ["Tabac"]) }
        XCTAssertEqual(Budget.suggestions(entries: entries, current: current, excluded: []).first?.path, ["Tabac"])
    }
}
