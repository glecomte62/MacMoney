import SwiftData
import XCTest
@testable import MacMoney

@MainActor
final class BudgetModelsTests: XCTestCase {
    func testBudgetModelsPersistAndCategoryDeletionNullifies() throws {
        let container = try ModelContainer(for: Schema(SchemaModels.all), configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        let ctx = container.mainContext
        let food = MacMoney.Category(name: "Courses fictives"); ctx.insert(food)
        let e = BudgetEnvelope(category: food, monthlyCents: 45_000, order: 0); ctx.insert(e)
        let s = BudgetSetup(startYear: 2026, startMonth: 12); ctx.insert(s)
        s.savingsAccountKey = "livret-fictif"
        let m = BudgetMonth(year: 2026, month: 11); ctx.insert(m)
        m.savedCents = 8_420
        try ctx.save()
        XCTAssertEqual(try ctx.fetch(FetchDescriptor<BudgetEnvelope>()).first?.category?.name, "Courses fictives")
        XCTAssertEqual(try ctx.fetch(FetchDescriptor<BudgetSetup>()).first?.savingsAccountKey, "livret-fictif")
        XCTAssertEqual(try ctx.fetch(FetchDescriptor<BudgetMonth>()).first?.savedCents, 8_420)
        ctx.delete(food)
        try ctx.save()
        let left = try ctx.fetch(FetchDescriptor<BudgetEnvelope>())
        XCTAssertEqual(left.count, 1)
        XCTAssertNil(left.first?.category)
    }
}
