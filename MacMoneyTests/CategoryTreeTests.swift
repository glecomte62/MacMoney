import SwiftData
import XCTest
@testable import MacMoney

@MainActor
final class CategoryTreeTests: XCTestCase {
    var ctx: ModelContext!

    override func setUp() async throws {
        let container = try ModelContainer(for: Schema(SchemaModels.all),
                                           configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        ctx = ModelContext(container)
    }

    func cat(_ name: String, _ parent: MacMoney.Category? = nil, order: Int = 0) -> MacMoney.Category {
        let c = MacMoney.Category(name: name, parent: parent); c.order = order; ctx.insert(c); return c
    }

    func testDepthFirstOrder() {
        let maison = cat("Maison", order: 1), alim = cat("Alimentation", order: 0)
        _ = cat("Gaz", maison, order: 1); _ = cat("Électricité", maison, order: 0)
        let all = try! ctx.fetch(FetchDescriptor<MacMoney.Category>())
        let rows = CategoryTree.rows(all, collapsed: [])
        XCTAssertEqual(rows.map(\.category.name), ["Alimentation", "Maison", "Électricité", "Gaz"])
        XCTAssertEqual(rows.map(\.depth), [0, 0, 1, 1])
        XCTAssertEqual(rows.map(\.hasChildren), [false, true, false, false])
        _ = alim
    }

    func testSameOrderSortsByName() {
        _ = cat("Loisirs"); _ = cat("épargne"); _ = cat("Banque")
        let rows = CategoryTree.rows(try! ctx.fetch(FetchDescriptor<MacMoney.Category>()), collapsed: [])
        XCTAssertEqual(rows.map(\.category.name), ["Banque", "épargne", "Loisirs"])
    }

    func testCollapsedHidesDescendants() throws {
        let maison = cat("Maison"), energie = cat("Énergie", maison)
        _ = cat("Gaz", energie)
        try ctx.save()
        let rows = CategoryTree.rows(try ctx.fetch(FetchDescriptor<MacMoney.Category>()), collapsed: [maison.persistentModelID])
        XCTAssertEqual(rows.map(\.category.name), ["Maison"])
    }
}
