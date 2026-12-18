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

    // MARK: - Store

    let e8 = 100_000_000

    @discardableResult
    func trade(_ kind: SecurityTradeKind, _ s: Security, day: Int, qty: Int, priceMicros: Int, fx: Int = 1_000_000,
               amountCents: Int, planned: Bool = false) throws -> Transaction {
        let t = Transaction(account: titres, date: Day.make(2026, 1, day), payee: "Opération fictive")
        ctx.insert(t)
        t.isPlanned = planned
        t.setSplits([(amountCents: amountCents, category: nil, memo: "")])
        try PortfolioStore.apply(TradeDraft(kind: kind, security: s, quantityE8: qty * e8, unitPriceMicros: priceMicros,
                                            feesMicros: 0, fxRateMicros: fx), to: t, context: ctx)
        return t
    }

    func testAccountValueIsCashPlusSecurities() throws {
        titres.openingBalanceCents = 300_000
        let s = try PortfolioStore.createSecurity(in: titres, name: "Société fictive", symbol: "FICT", isin: "", currency: "USD", context: ctx)
        try trade(.buy, s, day: 2, qty: 10, priceMicros: 200_000_000, fx: 1_080_000, amountCents: -185_185)
        let today = Day.make(2026, 2, 1)
        // Sans cours : compté à son coût.
        XCTAssertEqual(AccountBalance.current(titres, today: today), 300_000)
        XCTAssertTrue(PortfolioStore.summary(titres, today: today).missingPrice)
        try PortfolioStore.setPrice(s, micros: 216_000_000, date: today, context: ctx)
        try PortfolioStore.setRate("USD", micros: 1_080_000, date: today, context: ctx)
        let summary = PortfolioStore.summary(titres, today: today)
        XCTAssertEqual(summary.securitiesCents, 200_000)
        XCTAssertEqual(summary.unrealizedCents, 14_815)
        XCTAssertFalse(summary.missingPrice)
        XCTAssertFalse(summary.stale)
        XCTAssertEqual(AccountBalance.current(titres, today: today), 300_000 - 185_185 + 200_000)
        XCTAssertEqual(AccountBalance.cleared(titres, today: today), 300_000)
        XCTAssertTrue(PortfolioStore.summary(titres, today: Day.make(2026, 2, 9)).stale)
    }

    func testRateIsUpdatedNotDuplicated() throws {
        try PortfolioStore.setRate("USD", micros: 1_080_000, date: Day.make(2026, 1, 1), context: ctx)
        try PortfolioStore.setRate("USD", micros: 1_100_000, date: Day.make(2026, 1, 2), context: ctx)
        XCTAssertEqual(try ctx.fetch(FetchDescriptor<CurrencyRate>()).count, 1)
        XCTAssertEqual(PortfolioStore.rateMicros("USD", context: ctx), 1_100_000)
        XCTAssertEqual(PortfolioStore.rateMicros("EUR", context: ctx), 1_000_000)
    }

    func testOversellIsRefused() throws {
        let s = try PortfolioStore.createSecurity(in: titres, name: "ETF fictif", symbol: "ETF", isin: "", currency: "EUR", context: ctx)
        let buy = try trade(.buy, s, day: 2, qty: 5, priceMicros: 10_000_000, amountCents: -5_000)
        let draft = TradeDraft(kind: .sell, security: s, quantityE8: 6 * e8, unitPriceMicros: 10_000_000, feesMicros: 0, fxRateMicros: 1_000_000)
        XCTAssertThrowsError(try PortfolioStore.validate(draft, date: Day.make(2026, 1, 9), excluding: nil))
        var ok = draft; ok.quantityE8 = 5 * e8
        XCTAssertNoThrow(try PortfolioStore.validate(ok, date: Day.make(2026, 1, 9), excluding: nil))
        // Avant l'achat : rien à vendre.
        XCTAssertThrowsError(try PortfolioStore.validate(ok, date: Day.make(2026, 1, 1), excluding: nil))
        // Modifier l'achat lui-même en vente : l'achat est exclu du contrôle.
        XCTAssertThrowsError(try PortfolioStore.validate(ok, date: Day.make(2026, 1, 2), excluding: buy.uid))
    }

    func testApplyNilRemovesTradeAndDeleteSecurityGuard() throws {
        let s = try PortfolioStore.createSecurity(in: titres, name: "ETF fictif", symbol: "ETF", isin: "", currency: "EUR", context: ctx)
        let t = try trade(.buy, s, day: 2, qty: 1, priceMicros: 10_000_000, amountCents: -1_000)
        XCTAssertThrowsError(try PortfolioStore.deleteSecurity(s, context: ctx))
        try PortfolioStore.apply(nil, to: t, context: ctx)
        XCTAssertNil(t.securityTrade)
        XCTAssertTrue(try ctx.fetch(FetchDescriptor<SecurityTrade>()).isEmpty)
        XCTAssertNoThrow(try PortfolioStore.deleteSecurity(s, context: ctx))
        XCTAssertTrue(titres.securities.isEmpty)
    }

    func testApplyReplacesExistingTrade() throws {
        let s = try PortfolioStore.createSecurity(in: titres, name: "ETF fictif", symbol: "ETF", isin: "", currency: "EUR", context: ctx)
        let t = try trade(.buy, s, day: 2, qty: 1, priceMicros: 10_000_000, amountCents: -1_000)
        try PortfolioStore.apply(TradeDraft(kind: .buy, security: s, quantityE8: 2 * e8, unitPriceMicros: 5_000_000, feesMicros: 0,
                                            fxRateMicros: 1_000_000), to: t, context: ctx)
        XCTAssertEqual(try ctx.fetch(FetchDescriptor<SecurityTrade>()).count, 1)
        XCTAssertEqual(t.securityTrade?.quantityE8, 2 * e8)
    }

    func testPlannedOperationsAreIgnored() throws {
        let s = try PortfolioStore.createSecurity(in: titres, name: "ETF fictif", symbol: "ETF", isin: "", currency: "EUR", context: ctx)
        try trade(.buy, s, day: 2, qty: 1, priceMicros: 10_000_000, amountCents: -1_000, planned: true)
        XCTAssertTrue(PortfolioStore.trades(of: s).isEmpty)
    }

    func testDividendCategoryIsIncomeAndCreatedOnce() throws {
        let a = try PortfolioStore.dividendCategory(context: ctx)
        let b = try PortfolioStore.dividendCategory(context: ctx)
        XCTAssertEqual(a.persistentModelID, b.persistentModelID)
        XCTAssertEqual(a.path, "Placements › Dividendes")
        XCTAssertEqual(a.kind, .income)
    }

    func testClosedLinesAreSeparated() throws {
        let s = try PortfolioStore.createSecurity(in: titres, name: "ETF fictif", symbol: "ETF", isin: "", currency: "EUR", context: ctx)
        try trade(.buy, s, day: 2, qty: 2, priceMicros: 10_000_000, amountCents: -2_000)
        try trade(.sell, s, day: 5, qty: 2, priceMicros: 12_000_000, amountCents: 2_400)
        let summary = PortfolioStore.summary(titres, today: Day.make(2026, 2, 1))
        XCTAssertTrue(summary.open.isEmpty)
        XCTAssertEqual(summary.closed.first?.position.realizedCents, 400)
        XCTAssertEqual(summary.securitiesCents, 0)
        XCTAssertFalse(summary.missingPrice)
    }
}
