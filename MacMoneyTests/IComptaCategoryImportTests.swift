import SwiftData
import XCTest
@testable import MacMoney

@MainActor
final class IComptaCategoryImportTests: XCTestCase {
    var container: ModelContainer!
    var ctx: ModelContext!
    var file: URL!

    override func setUp() async throws {
        container = try ModelContainer(for: Schema(SchemaModels.all), configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        ctx = container.mainContext
        file = try IComptaFixture.make(extraSQL: "UPDATE ICCategory SET color='1 0 0 1' WHERE ID='C4';")
    }

    override func tearDown() async throws { try? FileManager.default.removeItem(at: file) }

    var categories: [MacMoney.Category] { (try? ctx.fetch(FetchDescriptor<MacMoney.Category>())) ?? [] }
    func named(_ name: String) -> MacMoney.Category? { categories.first { $0.name == name } }

    func testEmptyBaseGetsAllCategoriesWithHierarchy() throws {
        let r = try IComptaCategoryImport.merge(source: file, context: ctx)
        XCTAssertEqual(r.created, 4)
        XCTAssertEqual(r.alreadyPresent, 0)
        XCTAssertEqual(named("Énergie")?.parent?.name, "Maison")
        XCTAssertEqual(named("Revenus")?.kind, .income)
        XCTAssertEqual(named("Alimentation")?.order, 2)
        XCTAssertEqual(named("Alimentation")?.colorHex, "FF0000")
        XCTAssertNil(named("Maison")?.colorHex, "noir = couleur par défaut d'iCompta, non reprise")
        XCTAssertEqual(try ctx.fetchCount(FetchDescriptor<Transaction>()), 0, "aucune opération importée")
        XCTAssertEqual(try ctx.fetchCount(FetchDescriptor<Account>()), 0)
    }

    func testMergeKeepsExistingAndAddsMissingOnly() throws {
        let food = MacMoney.Category(name: "alimentation"); ctx.insert(food)
        food.colorHex = "00FF00"
        let leisure = MacMoney.Category(name: "Loisirs"); ctx.insert(leisure)
        let maison = MacMoney.Category(name: "Maison"); ctx.insert(maison)
        let account = Account(name: "Courant fictif", kind: .checking); ctx.insert(account)
        let t = Transaction(account: account, date: Day.make(2026, 12, 1), payee: "Épicerie fictive"); ctx.insert(t)
        t.setSplits([(-500, food, "")])
        try ctx.save()

        let r = try IComptaCategoryImport.merge(source: file, context: ctx)
        XCTAssertEqual(r.created, 2)          // Énergie (sous Maison) et Revenus
        XCTAssertEqual(r.alreadyPresent, 2)   // Maison et Alimentation
        XCTAssertEqual(categories.count, 5)
        XCTAssertEqual(food.sourceID, "C4")
        XCTAssertEqual(food.colorHex, "00FF00", "une couleur choisie dans Mac Money est gardée")
        XCTAssertEqual(named("Énergie")?.parent?.persistentModelID, maison.persistentModelID)
        XCTAssertEqual(t.splits.first?.category?.persistentModelID, food.persistentModelID)
        XCTAssertEqual(account.transactions.count, 1)

        let again = try IComptaCategoryImport.merge(source: file, context: ctx)
        XCTAssertEqual(again.created, 0)
        XCTAssertEqual(again.alreadyPresent, 4)
        XCTAssertEqual(categories.count, 5)
    }

    func testOrphanBecomesRoot() throws {
        try? FileManager.default.removeItem(at: file)
        file = try IComptaFixture.make(extraSQL: "INSERT INTO ICCategory VALUES (9,'C9','DISPARU',5,'Orpheline','0 0 0 1',1,0);")
        _ = try IComptaCategoryImport.merge(source: file, context: ctx)
        XCTAssertNotNil(named("Orpheline"))
        XCTAssertNil(named("Orpheline")?.parent)
    }

    func testFullImportKeepsColors() throws {
        _ = try IComptaImporter.run(source: file, context: ctx, replaceExisting: false, today: Day.make(2026, 12, 6))
        XCTAssertEqual(named("Alimentation")?.colorHex, "FF0000")
        XCTAssertNil(named("Maison")?.colorHex)
    }

    func testColorParsing() {
        XCTAssertEqual(IComptaCategoryImport.hex(fromICompta: "1 0 0 1"), "FF0000")
        XCTAssertEqual(IComptaCategoryImport.hex(fromICompta: "0.2 0.4 0.6 1"), "336699")
        XCTAssertNil(IComptaCategoryImport.hex(fromICompta: "0 0 0 1"))
        XCTAssertNil(IComptaCategoryImport.hex(fromICompta: "n'importe quoi"))
        XCTAssertNil(IComptaCategoryImport.hex(fromICompta: nil))
    }
}
