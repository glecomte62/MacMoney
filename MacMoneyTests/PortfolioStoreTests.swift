import SwiftData
import XCTest
@testable import MacMoney

@MainActor
final class PortfolioStoreTests: XCTestCase {
    var container: ModelContainer!
    var ctx: ModelContext { container.mainContext }
    var titres: Account!

    override func setUp() async throws {
        container = try ModelContainer(for: Schema(SchemaModels.all), configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        titres = Account(name: "Titres fictif", kind: .investment, order: 0); ctx.insert(titres)
        try ctx.save()
    }

    func testModelsPersistAndCascade() throws {
        let s = Security(name: "Société fictive", symbol: "FICT", currency: "USD")
        ctx.insert(s); s.account = titres
        let t = Transaction(account: titres, date: Day.make(2026, 3, 2), payee: "Achat fictif")
        ctx.insert(t)
        t.setSplits([(amountCents: -10_000, category: nil, memo: "")])
        let trade = SecurityTrade(kind: .buy)
        ctx.insert(trade); trade.transaction = t; trade.security = s
        try ctx.save()
        XCTAssertEqual(titres.securities.count, 1)
        XCTAssertEqual(t.securityTrade?.kind, .buy)
        XCTAssertEqual(s.trades.count, 1)

        ctx.delete(t); try ctx.save()
        XCTAssertTrue(try ctx.fetch(FetchDescriptor<SecurityTrade>()).isEmpty)
        ctx.delete(titres); try ctx.save()
        XCTAssertTrue(try ctx.fetch(FetchDescriptor<Security>()).isEmpty)
    }
}
