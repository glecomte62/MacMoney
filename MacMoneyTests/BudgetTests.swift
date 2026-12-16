import XCTest
@testable import MacMoney

final class BudgetTests: XCTestCase {
    let dec = ReportMonth(year: 2026, month: 12)

    func entry(_ day: Int, _ cents: Int, _ path: [String], month: Int = 12) -> ReportEntry {
        ReportEntry(date: Day.make(2026, month, day), amountCents: cents, kind: cents < 0 ? .expense : .income,
                    root: path[0], sub: nil, payee: "Fictif", account: "Courant fictif", path: path)
    }

    func testMostPreciseEnvelopeWinsAndAccentsIgnored() {
        let envs = [Budget.Envelope(id: "a", path: ["Reste à vivre"], capCents: 50_000),
                    Budget.Envelope(id: "b", path: ["Reste à vivre", "Courses"], capCents: 40_000)]
        XCTAssertEqual(Budget.envelope(for: ["RESTE A VIVRE", "courses", "Épicerie"], among: envs)?.id, "b")
        XCTAssertEqual(Budget.envelope(for: ["Reste à vivre", "Horeca"], among: envs)?.id, "a")
        XCTAssertNil(Budget.envelope(for: ["Voiture"], among: envs))
    }

    func testEmptyPathEnvelopeMatchesNothing() {
        let envs = [Budget.Envelope(id: "vide", path: [], capCents: 10_000)]
        XCTAssertNil(Budget.envelope(for: ["Reste à vivre", "Courses"], among: envs))
    }

    func testMonthSpentNetOfRefundsBoundedAndRemainingIsNet() {
        let envs = [Budget.Envelope(id: "c", path: ["Courses"], capCents: 30_000),
                    Budget.Envelope(id: "h", path: ["Horeca"], capCents: 10_000),
                    Budget.Envelope(id: "v", path: ["Voiture"], capCents: 5_000)]
        let entries = [entry(2, -25_000, ["Courses"]), entry(5, -8_000, ["Courses", "Marché"]),
                       entry(6, 3_000, ["Courses"]),            // remboursement : réduit le dépensé
                       entry(7, -5_000, ["Horeca"]),
                       entry(8, 2_000, ["Voiture"]),            // seulement une entrée d'argent : 0, pas négatif
                       entry(30, -9_999, ["Courses"], month: 11), // autre mois : ignoré
                       entry(9, -4_000, ["Loisirs"])]           // sans enveloppe : ignoré
        let m = Budget.month(envs, entries: entries, month: dec)
        XCTAssertEqual(m.lines.map(\.spentCents), [30_000, 5_000, 0])
        XCTAssertEqual(m.capCents, 45_000)
        XCTAssertEqual(m.spentCents, 35_000)
        XCTAssertEqual(m.remainingCents, 10_000)
        XCTAssertEqual(Budget.toSave(m), 10_000)
    }

    func testOverspentMonthSavesNothing() {
        let envs = [Budget.Envelope(id: "c", path: ["Courses"], capCents: 10_000),
                    Budget.Envelope(id: "h", path: ["Horeca"], capCents: 5_000)]
        let m = Budget.month(envs, entries: [entry(2, -13_000, ["Courses"]), entry(3, -3_000, ["Horeca"])], month: dec)
        XCTAssertEqual(m.remainingCents, -1_000)
        XCTAssertEqual(Budget.toSave(m), 0)
    }

    func testLevels() {
        XCTAssertEqual(Budget.level(spentCents: 7_900, capCents: 10_000), .ok)
        XCTAssertEqual(Budget.level(spentCents: 8_000, capCents: 10_000), .warning)
        XCTAssertEqual(Budget.level(spentCents: 10_000, capCents: 10_000), .warning)
        XCTAssertEqual(Budget.level(spentCents: 10_001, capCents: 10_000), .over)
        XCTAssertEqual(Budget.level(spentCents: 0, capCents: 0), .ok)
        XCTAssertEqual(Budget.level(spentCents: 1, capCents: 0), .over)
    }

    func testPaceAndPerDay() {
        // 31 jours en décembre ; le 10 : 10/31 du plafond, 22 jours restants (aujourd'hui compris).
        XCTAssertEqual(Budget.paceCents(capCents: 31_000, month: dec, today: Day.make(2026, 12, 10)), 10_000)
        XCTAssertNil(Budget.paceCents(capCents: 31_000, month: dec, today: Day.make(2027, 1, 2)))
        XCTAssertEqual(Budget.perDayCents(remainingCents: 22_000, month: dec, today: Day.make(2026, 12, 10)), 1_000)
        XCTAssertNil(Budget.perDayCents(remainingCents: -5, month: dec, today: Day.make(2026, 12, 10)))
        XCTAssertNil(Budget.perDayCents(remainingCents: 22_000, month: dec, today: Day.make(2026, 11, 30)))
    }
}
