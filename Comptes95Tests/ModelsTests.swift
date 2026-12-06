import SwiftData
import XCTest
@testable import Comptes95

@MainActor
final class ModelsTests: XCTestCase {
    func makeContext() throws -> ModelContext {
        let container = try ModelContainer(for: Schema(SchemaModels.all),
                                           configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        return ModelContext(container)
    }

    func testTransactionAmountFollowsSplits() throws {
        let ctx = try makeContext()
        let account = Account(name: "Courant fictif", kind: .checking)
        ctx.insert(account)
        let food = Category(name: "Alimentation")
        ctx.insert(food)
        let t = Transaction(account: account, date: Day.make(2026, 12, 2), payee: "Supermarché")
        ctx.insert(t)
        t.setSplits([(-6000, food, ""), (-2420, nil, "divers")])
        XCTAssertEqual(t.amountCents, -8420)
        XCTAssertEqual(t.splits.count, 2)
        XCTAssertEqual(t.orderedSplits.map(\.amountCents), [-6000, -2420])
        try ctx.save()
    }

    func testCategoryPath() throws {
        let ctx = try makeContext()
        let house = Category(name: "Maison")
        let energy = Category(name: "Énergie", parent: house)
        ctx.insert(house); ctx.insert(energy)
        XCTAssertEqual(energy.path, "Maison › Énergie")
        XCTAssertEqual(house.path, "Maison")
    }

    func testDeletingAccountDeletesTransactionsAndSplits() throws {
        let ctx = try makeContext()
        let account = Account(name: "Compte fictif", kind: .savings)
        ctx.insert(account)
        let t = Transaction(account: account, date: Day.make(2026, 1, 1), payee: "X")
        ctx.insert(t)
        t.setSplits([(100, nil, "")])
        try ctx.save()
        ctx.delete(account)
        try ctx.save()
        XCTAssertEqual(try ctx.fetchCount(FetchDescriptor<Transaction>()), 0)
        XCTAssertEqual(try ctx.fetchCount(FetchDescriptor<Split>()), 0)
    }

    func testDayNormalisesToNoonLocal() {
        let d = Day.make(2026, 3, 29)
        let c = Calendar.current.dateComponents([.year, .month, .day, .hour], from: d)
        XCTAssertEqual([c.year, c.month, c.day, c.hour], [2026, 3, 29, 12])
        XCTAssertEqual(Day.parseISO("2026-03-29"), d)
        XCTAssertNil(Day.parseISO("29/03/2026"))
        XCTAssertEqual(Day.format(d), "29/03/26")
        XCTAssertNil(Day.parseISO("2026-02-31"))
        XCTAssertNil(Day.makeChecked(2026, 4, 31))
        XCTAssertNotNil(Day.makeChecked(2028, 2, 29))
        XCTAssertNil(Day.makeChecked(2026, 2, 29))
    }
}
