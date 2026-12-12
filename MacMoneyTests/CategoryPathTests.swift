import SwiftData
import XCTest
@testable import MacMoney

@MainActor
final class CategoryPathTests: XCTestCase {
    func testSplitPath() {
        XCTAssertEqual(CategoryPath.components("Maison › Énergie"), ["Maison", "Énergie"])
        XCTAssertEqual(CategoryPath.components("Maison:Énergie"), ["Maison", "Énergie"])
        XCTAssertEqual(CategoryPath.components("  Auto  "), ["Auto"])
        XCTAssertEqual(CategoryPath.components(""), [])
    }

    func testResolveFindsOrCreates() throws {
        let container = try ModelContainer(for: Schema(SchemaModels.all),
                                           configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        let ctx = ModelContext(container)
        let house = Category(name: "Maison"); ctx.insert(house)
        let energy = Category(name: "Énergie", parent: house); ctx.insert(energy)
        try ctx.save()
        XCTAssertEqual(try CategoryPath.resolve("maison:énergie", in: ctx, create: false)?.persistentModelID,
                       energy.persistentModelID)
        XCTAssertNil(try CategoryPath.resolve("Loisirs", in: ctx, create: false))
        let created = try XCTUnwrap(CategoryPath.resolve("Loisirs › Cinéma", in: ctx, create: true))
        XCTAssertEqual(created.path, "Loisirs › Cinéma")
        XCTAssertEqual(try ctx.fetchCount(FetchDescriptor<MacMoney.Category>()), 4)
        // pas de doublon au second appel
        _ = try CategoryPath.resolve("Loisirs › Cinéma", in: ctx, create: true)
        XCTAssertEqual(try ctx.fetchCount(FetchDescriptor<MacMoney.Category>()), 4)
    }

    func testNormalizedKey() {
        XCTAssertEqual(CategoryPath.normalizedKey("Maison › Énergie"), CategoryPath.normalizedKey("maison:energie"))
        XCTAssertEqual(CategoryPath.normalizedKey(" Maison :  Énergie "), CategoryPath.normalizedKey("MAISON › ÉNERGIE"))
        XCTAssertNotEqual(CategoryPath.normalizedKey("Maison"), CategoryPath.normalizedKey("Maison › Énergie"))
    }
}
