import XCTest
@testable import MacMoney

final class FixedChargesTests: XCTestCase {
    typealias FC = FixedCharges
    let elec = FC.Charge(id: "e", name: "Électricité fictive", kind: .monthly, amountCents: 9_000, matchText: "energie fictive", dueDay: 10)
    let net = FC.Charge(id: "n", name: "Internet fictif", kind: .monthly, amountCents: 4_000, matchText: "fournisseur net")
    let taxe = FC.Charge(id: "t", name: "Taxe fictive", kind: .annual, monthAmounts: [3: 12_000, 9: 12_000], matchText: "taxe")

    func mv(_ id: String, _ m: Int, _ d: Int, _ amount: Int, _ payee: String) -> FC.Movement {
        FC.Movement(id: id, date: Day.make(2026, m, d), amountCents: amount, payee: payee)
    }

    func testPlannedAndDeposit() {
        XCTAssertEqual(taxe.planned(month: 3), 12_000)
        XCTAssertNil(taxe.planned(month: 4))
        XCTAssertEqual(FC.monthlyDeposit([elec, net, taxe]), 15_000)   // 90 + 40 + 240/12
        var off = net; off.active = false
        XCTAssertEqual(FC.monthlyDeposit([elec, off]), 9_000)
    }

    func testMatchClosestAmountAndUseOnce() {
        let moves = [mv("1", 3, 5, -9_500, "ENERGIE FICTIVE SA"), mv("2", 3, 20, -9_000, "Énergie fictive régul"),
                     mv("3", 3, 8, 9_000, "energie fictive remboursement"), mv("4", 4, 1, -9_000, "energie fictive")]
        let twin = FC.Charge(id: "e2", name: "Deuxième compteur", kind: .monthly, amountCents: 9_400, matchText: "energie fictive")
        let m = FC.match([elec, twin], movements: moves, year: 2026, month: 3, overrides: [:])
        XCTAssertEqual(m["e"]?.id, "2")
        XCTAssertEqual(m["e2"]?.id, "1")
    }

    func testMatchByCategory() {
        var c = net; c.matchText = ""; c.categoryKey = "maison › internet"
        var move = mv("1", 5, 3, -4_000, "Prélèvement 123"); move.categoryKey = "maison › internet"
        XCTAssertEqual(FC.match([c], movements: [move], year: 2026, month: 5, overrides: [:])["n"]?.id, "1")
    }

    func testStates() {
        let today = Day.make(2026, 6, 20)
        let paid = FC.cell(elec, month: 5, year: 2026, override: nil, matched: mv("1", 5, 9, -9_000, "x"), today: today)
        XCTAssertEqual(paid.state, .paid)
        XCTAssertEqual(FC.cell(elec, month: 5, year: 2026, override: nil, matched: mv("1", 5, 9, -9_300, "x"), today: today).state, .mismatch)
        XCTAssertEqual(FC.cell(elec, month: 5, year: 2026, override: nil, matched: nil, today: today).state, .missing)
        XCTAssertEqual(FC.cell(elec, month: 6, year: 2026, override: nil, matched: nil, today: today).state, .missing)  // 10 + 5 < 20
        XCTAssertEqual(FC.cell(net, month: 6, year: 2026, override: nil, matched: nil, today: today).state, .expected)
        XCTAssertEqual(FC.cell(elec, month: 7, year: 2026, override: nil, matched: nil, today: today).state, .expected)
        XCTAssertEqual(FC.cell(taxe, month: 4, year: 2026, override: nil, matched: nil, today: today).state, .notDue)
        let manual = FC.cell(elec, month: 5, year: 2026, override: .init(actualCents: 9_000), matched: nil, today: today)
        XCTAssertEqual(manual.state, .paid); XCTAssertTrue(manual.manual)
        XCTAssertEqual(FC.cell(elec, month: 5, year: 2026, override: .init(notDue: true), matched: nil, today: today).state, .notDue)
    }

    func testSummariesChainRealEnds() {
        let today = Day.make(2026, 3, 15)
        let moves = [mv("1", 1, 10, -9_000, "energie fictive"), mv("2", 1, 12, -4_000, "fournisseur net"),
                     mv("3", 2, 10, -9_200, "energie fictive"), mv("4", 2, 11, -4_000, "fournisseur net"),
                     mv("5", 3, 10, -9_000, "energie fictive")]
        let charges = [elec, net, taxe]
        let grid = FC.grid(charges, movements: moves, overrides: [:], year: 2026, today: today)
        let s = FC.summaries(charges, grid: grid, year: 2026, opening: 50_000, deposits: [2: 20_000], startBalances: [:], today: today)
        XCTAssertEqual(s[0].start, 50_000); XCTAssertEqual(s[0].deposit, 15_000); XCTAssertEqual(s[0].toPay, 13_000)
        XCTAssertEqual(s[0].paid, 13_000); XCTAssertEqual(s[0].realEnd, 52_000)
        XCTAssertEqual(s[1].start, 52_000); XCTAssertEqual(s[1].deposit, 20_000); XCTAssertEqual(s[1].realEnd, 58_800)
        XCTAssertEqual(s[2].toPay, 25_000); XCTAssertEqual(s[2].paid, 9_000)
        XCTAssertNil(s[3].realEnd)
        XCTAssertEqual(s[3].start, s[2].realEnd)
        XCTAssertEqual(s[4].start, s[3].plannedEnd)
        let withBalance = FC.summaries(charges, grid: grid, year: 2026, opening: 50_000, deposits: [:], startBalances: [2: 1_000], today: today)
        XCTAssertEqual(withBalance[1].start, 1_000)
    }
}
