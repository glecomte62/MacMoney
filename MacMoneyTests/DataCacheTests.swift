import SwiftData
import XCTest
@testable import MacMoney

@MainActor
final class DataCacheTests: XCTestCase {
    func testBalanceKeptUntilSaveThenRecomputed() throws {
        let container = try ModelContainer(for: Schema(SchemaModels.all),
                                           configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        let ctx = container.mainContext
        let a = Account(name: "Fictif", kind: .checking); ctx.insert(a)
        a.openingBalanceCents = 1_000
        try ctx.save()
        let cache = DataCache()
        XCTAssertEqual(cache.balance(a), 1_000)

        a.openingBalanceCents = 2_500                    // pas encore enregistré : valeur gardée
        XCTAssertEqual(cache.balance(a), 1_000)
        let before = cache.generation
        try ctx.save()                                   // l'enregistrement vide le cache
        XCTAssertGreaterThan(cache.generation, before)
        XCTAssertEqual(cache.balance(a), 2_500)
    }

    func testValueMemoizedByKeyUntilInvalidate() {
        let cache = DataCache(observe: false)
        var calls = 0
        XCTAssertEqual(cache.value("k") { calls += 1; return 7 }, 7)
        XCTAssertEqual(cache.value("k") { calls += 1; return 8 }, 7)
        XCTAssertEqual(cache.value("autre") { calls += 1; return 9 }, 9)
        XCTAssertEqual(calls, 2)
        cache.invalidate()
        XCTAssertEqual(cache.value("k") { calls += 1; return 8 }, 8)
    }

    /// Un échec n'est pas gardé : le calcul est refait au prochain accès.
    func testAttemptDoesNotKeepFailures() {
        struct Boom: Error {}
        let cache = DataCache(observe: false)
        var calls = 0
        if case .success = cache.attempt("k", compute: { () throws -> Int in calls += 1; throw Boom() }) { XCTFail("échec attendu") }
        XCTAssertEqual(try cache.attempt("k") { calls += 1; return 5 }.get(), 5)
        XCTAssertEqual(try cache.attempt("k") { calls += 1; return 6 }.get(), 5)
        XCTAssertEqual(calls, 2)
    }
}
