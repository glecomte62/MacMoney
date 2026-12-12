import SwiftData
import XCTest
@testable import MacMoney

@MainActor
final class CategoryStoreTests: XCTestCase {
    var ctx: ModelContext!
    var account: Account!

    override func setUp() async throws {
        let container = try ModelContainer(for: Schema(SchemaModels.all),
                                           configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        ctx = ModelContext(container)
        account = Account(name: "Courant fictif", kind: .checking); ctx.insert(account)
    }

    func cat(_ name: String, _ parent: MacMoney.Category? = nil) -> MacMoney.Category {
        let c = MacMoney.Category(name: name, parent: parent); ctx.insert(c); return c
    }

    func tx(_ c: MacMoney.Category?, _ cents: Int = -1_000) -> Transaction {
        let t = Transaction(account: account, date: Day.make(2027, 1, 10), payee: "Fictif"); ctx.insert(t)
        t.setSplits([(cents, c, "")])
        return t
    }

    // MARK: créer, renommer

    func testCreate() throws {
        let maison = try CategoryStore.create(name: "  Maison ", parent: nil, context: ctx)
        XCTAssertEqual(maison.name, "Maison")
        let energie = try CategoryStore.create(name: "Énergie", parent: maison, context: ctx)
        XCTAssertEqual(energie.parent?.name, "Maison")
        XCTAssertGreaterThan(energie.order, -1)
        XCTAssertThrowsError(try CategoryStore.create(name: "  ", parent: nil, context: ctx)) {
            XCTAssertEqual($0 as? CategoryStore.Failure, .emptyName)
        }
        XCTAssertThrowsError(try CategoryStore.create(name: "MAISON", parent: nil, context: ctx)) {
            XCTAssertEqual($0 as? CategoryStore.Failure, .duplicate("MAISON"))
        }
        XCTAssertNoThrow(try CategoryStore.create(name: "Énergie", parent: nil, context: ctx))   // autre parent
    }

    func testIncomeParentGivesIncomeChild() throws {
        let revenus = MacMoney.Category(name: "Revenus", kind: .income); ctx.insert(revenus)
        let c = try CategoryStore.create(name: "Prime", parent: revenus, context: ctx)
        XCTAssertEqual(c.kind, .income)
    }

    func testRename() throws {
        let a = cat("Alimentation")
        _ = cat("Loisirs")
        try CategoryStore.rename(a, to: "Courses", context: ctx)
        XCTAssertEqual(a.name, "Courses")
        XCTAssertNoThrow(try CategoryStore.rename(a, to: "courses", context: ctx))   // même catégorie
        XCTAssertThrowsError(try CategoryStore.rename(a, to: "Loisirs", context: ctx)) {
            XCTAssertEqual($0 as? CategoryStore.Failure, .duplicate("Loisirs"))
        }
        XCTAssertThrowsError(try CategoryStore.rename(a, to: "", context: ctx))
    }

    // MARK: déplacer

    func testMove() throws {
        let maison = cat("Maison"), energie = cat("Énergie"), gaz = cat("Gaz", energie)
        try CategoryStore.move(energie, to: maison, context: ctx)
        XCTAssertEqual(energie.parent?.name, "Maison")
        XCTAssertEqual(gaz.path, "Maison › Énergie › Gaz")
        try CategoryStore.move(energie, to: nil, context: ctx)
        XCTAssertNil(energie.parent)
    }

    func testMoveRefusesCycles() {
        let maison = cat("Maison"), energie = cat("Énergie", maison), gaz = cat("Gaz", energie)
        XCTAssertThrowsError(try CategoryStore.move(maison, to: gaz, context: ctx)) {
            XCTAssertEqual($0 as? CategoryStore.Failure, .cycle)
        }
        XCTAssertThrowsError(try CategoryStore.move(maison, to: maison, context: ctx))
    }

    func testMoveRefusesDuplicateName() {
        let maison = cat("Maison")
        _ = cat("Gaz", maison)
        let gaz = cat("Gaz")
        XCTAssertThrowsError(try CategoryStore.move(gaz, to: maison, context: ctx)) {
            XCTAssertEqual($0 as? CategoryStore.Failure, .duplicate("Gaz"))
        }
    }

    // MARK: compter, supprimer

    func testUsageCountCountsTransactions() throws {
        let food = cat("Alimentation"), fun = cat("Loisirs")
        _ = tx(food); _ = tx(food)
        let mixed = Transaction(account: account, date: Day.make(2027, 1, 11), payee: "Fictif"); ctx.insert(mixed)
        mixed.setSplits([(-500, food, ""), (-200, food, ""), (-300, fun, "")])
        XCTAssertEqual(CategoryStore.usageCount(food, context: ctx), 3)
        XCTAssertEqual(CategoryStore.usageCounts(context: ctx)[food.persistentModelID], 3)
        XCTAssertEqual(CategoryStore.usageCounts(context: ctx)[fun.persistentModelID], 1)
    }

    func testDeleteWithReplacement() throws {
        let food = cat("Alimentation"), courses = cat("Courses")
        let child = cat("Bio", food)
        let t = tx(food)
        let payee = Payee(name: "Épicerie fictive", lastCategory: food); ctx.insert(payee)
        try ctx.save()
        try CategoryStore.delete(food, replacement: courses, context: ctx)
        XCTAssertEqual(t.orderedSplits.first?.category?.name, "Courses")
        XCTAssertEqual(payee.lastCategory?.name, "Courses")
        XCTAssertNil(child.parent)                                   // sous-catégorie remontée
        XCTAssertNotNil(child.modelContext)
        let names = try ctx.fetch(FetchDescriptor<MacMoney.Category>()).map(\.name).sorted()
        XCTAssertEqual(names, ["Bio", "Courses"])
    }

    func testDeleteWithoutReplacement() throws {
        let maison = cat("Maison"), energie = cat("Énergie", maison), gaz = cat("Gaz", energie)
        let t = tx(energie)
        try ctx.save()
        try CategoryStore.delete(energie, replacement: nil, context: ctx)
        XCTAssertNil(t.orderedSplits.first?.category)
        XCTAssertEqual(gaz.parent?.name, "Maison")
    }

    func testDeleteRefusesItselfAsReplacement() {
        let food = cat("Alimentation")
        XCTAssertThrowsError(try CategoryStore.delete(food, replacement: food, context: ctx)) {
            XCTAssertEqual($0 as? CategoryStore.Failure, .sameAsReplacement)
        }
    }

    // MARK: jetons de glisser-déposer

    func testTokenRoundTrip() throws {
        let food = cat("Alimentation")
        try ctx.save()
        let token = try XCTUnwrap(CategoryStore.token(food))
        XCTAssertEqual(CategoryStore.category(token: token, context: ctx)?.name, "Alimentation")
        XCTAssertNil(CategoryStore.category(token: "n'importe quoi", context: ctx))
    }

    func testEveryFailureHasAFrenchMessage() {
        let all: [CategoryStore.Failure] = [.emptyName, .duplicate("Gaz"), .cycle, .sameAsReplacement]
        XCTAssertTrue(all.allSatisfy { !($0.errorDescription ?? "").isEmpty })
    }
}
