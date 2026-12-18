import XCTest
@testable import MacMoney

/// Saisie comme l'écran Revolut : quantité, prix, montant total (frais compris) ; frais déduits.
final class TradeEntryTests: XCTestCase {
    func testRevolutBuyAsShown() throws {
        // « Acheter NVDA −39,99 $ — 0,26404864 action · 147,32 $ », change 37,14 € → 39,93 $.
        let e = TradeEntry(kind: .buy, securityUID: UUID(), quantity: "0,26404864", price: "147,32", total: "39,99", rate: "1,0751")
        let v = try e.values(currency: "USD")
        XCTAssertEqual(v.quantityE8, 26_404_864)
        XCTAssertEqual(v.unitPriceMicros, 147_320_000)
        // 0,26404864 × 147,32 = 38,8996… $ → frais 1,0904 $
        XCTAssertEqual(v.feesMicros, 39_990_000 - 38_899_646)
        XCTAssertEqual(v.fxRateMicros, 1_075_100)
        // −39,99 ÷ 1,0751 = −37,20 €
        XCTAssertEqual(e.proposedAmountCents(currency: "USD"), -3_720)
    }

    func testRevolutSellAsShown() throws {
        let e = TradeEntry(kind: .sell, securityUID: UUID(), quantity: "0,26404864", price: "121,23", total: "30,94", rate: "1,0751")
        let v = try e.values(currency: "USD")
        XCTAssertEqual(v.feesMicros, 32_010_617 - 30_940_000)
        XCTAssertEqual(e.proposedAmountCents(currency: "USD"), 2_878)
    }

    func testTotalIsOptional() throws {
        let e = TradeEntry(kind: .sell, securityUID: UUID(), quantity: "2", price: "50", total: "", rate: "9")
        XCTAssertEqual(try e.values(currency: "EUR").feesMicros, 0)
        XCTAssertEqual(try e.values(currency: "EUR").fxRateMicros, 1_000_000)
        XCTAssertEqual(e.proposedAmountCents(currency: "EUR"), 10_000)
    }

    func testDividendIsTheAmountReceived() throws {
        let e = TradeEntry(kind: .dividend, securityUID: UUID(), total: "8,50", rate: "1,1")
        let v = try e.values(currency: "USD")
        XCTAssertEqual(v.quantityE8, 0)
        XCTAssertEqual(v.unitPriceMicros, 8_500_000)
        XCTAssertEqual(v.feesMicros, 0)
        XCTAssertEqual(e.proposedAmountCents(currency: "USD"), 773)
    }

    func testIncompleteEntries() {
        XCTAssertNil(TradeEntry(kind: .buy, securityUID: nil, quantity: "1", price: "1").proposedAmountCents(currency: "EUR"))
        XCTAssertThrowsError(try TradeEntry(kind: .buy, securityUID: nil, quantity: "1", price: "1").values(currency: "EUR"))
        XCTAssertThrowsError(try TradeEntry(kind: .buy, securityUID: UUID(), quantity: "0", price: "1").values(currency: "EUR"))
        XCTAssertThrowsError(try TradeEntry(kind: .buy, securityUID: UUID(), quantity: "1", price: "").values(currency: "EUR"))
        XCTAssertThrowsError(try TradeEntry(kind: .buy, securityUID: UUID(), quantity: "1", price: "2", rate: "").values(currency: "USD"))
        XCTAssertThrowsError(try TradeEntry(kind: .buy, securityUID: UUID(), quantity: "1", price: "2", total: "x").values(currency: "EUR"))
        XCTAssertThrowsError(try TradeEntry(kind: .dividend, securityUID: UUID(), total: "").values(currency: "EUR"))
    }

    func testAutoPayee() {
        XCTAssertEqual(TradeEntry(kind: .buy, quantity: "3").autoPayee(symbol: "FICT"), "Achat 3 FICT")
        XCTAssertEqual(TradeEntry(kind: .sell, quantity: "1.5").autoPayee(symbol: "FICT"), "Vente 1,5 FICT")
        XCTAssertEqual(TradeEntry(kind: .dividend).autoPayee(symbol: "FICT"), "Dividende FICT")
        XCTAssertEqual(TradeEntry(kind: .buy, quantity: "").autoPayee(symbol: "FICT"), "Achat FICT")
    }

    func testFromStoredValuesRoundTrips() throws {
        let original = TradeEntry(kind: .buy, securityUID: UUID(), quantity: "0,26404864", price: "147,32", total: "39,99", rate: "1,0751")
        let v = try original.values(currency: "USD")
        let e = TradeEntry(kind: .buy, securityUID: original.securityUID, quantityE8: v.quantityE8, unitPriceMicros: v.unitPriceMicros,
                           feesMicros: v.feesMicros, fxRateMicros: v.fxRateMicros, currency: "USD")
        XCTAssertEqual(e.quantity, "0,26404864")
        XCTAssertEqual(e.price, "147,32")
        XCTAssertEqual(e.total, "39,99")
        XCTAssertEqual(e.rate, "1,0751")
        let eur = TradeEntry(kind: .buy, securityUID: nil, quantityE8: 100_000_000, unitPriceMicros: 1_000_000,
                             feesMicros: 0, fxRateMicros: 1_000_000, currency: "EUR")
        XCTAssertEqual(eur.rate, "")
        XCTAssertEqual(eur.total, "1")
        let div = TradeEntry(kind: .dividend, securityUID: nil, quantityE8: 0, unitPriceMicros: 8_500_000, feesMicros: 0,
                             fxRateMicros: 1_100_000, currency: "USD")
        XCTAssertEqual(div.total, "8,5")
    }

    func testRateFromExchange() {
        // 37,14 € → 39,93 $ : 1 € = 1,075121… $
        XCTAssertEqual(TradeEntry.rateMicros(euros: "37,14", foreign: "39,93"), 1_075_121)
        XCTAssertNil(TradeEntry.rateMicros(euros: "0", foreign: "39,93"))
        XCTAssertNil(TradeEntry.rateMicros(euros: "", foreign: "1"))
    }

    func testFeesAndTotalStayLinked() throws {
        // Écran Revolut de la vente : valeur négociée 32,01 $, frais 1,07 $, crédit total 30,94 $.
        var e = TradeEntry(kind: .sell, securityUID: UUID(), quantity: "0,26404864", price: "121,23", rate: "1,0704")
        e.setFees("1,07")
        XCTAssertEqual(e.total, "30,94")
        e.setTotal("30,95")
        XCTAssertEqual(e.fees, "1,06")
        var b = TradeEntry(kind: .buy, securityUID: UUID(), quantity: "0,26404864", price: "147,32", rate: "1,0751")
        b.setFees("1,09")
        XCTAssertEqual(b.total, "39,99")
        // Saisie incomplète : l'autre champ n'est pas touché.
        var c = TradeEntry(kind: .buy, securityUID: UUID(), quantity: "", price: "147,32")
        c.setFees("1")
        XCTAssertEqual(c.total, "")
        XCTAssertEqual(c.fees, "1")
    }

    func testFeesAloneWithoutTotal() throws {
        let e = TradeEntry(kind: .buy, securityUID: UUID(), quantity: "2", price: "10", fees: "1", rate: "")
        XCTAssertEqual(try e.values(currency: "EUR").feesMicros, 1_000_000)
        XCTAssertEqual(e.proposedAmountCents(currency: "EUR"), -2_100)
    }

    func testStoredValuesShowFees() {
        let e = TradeEntry(kind: .sell, securityUID: nil, quantityE8: 26_404_864, unitPriceMicros: 121_230_000,
                           feesMicros: 1_070_617, fxRateMicros: 1_070_400, currency: "USD")
        XCTAssertEqual(e.fees, "1,07")
        XCTAssertEqual(e.total, "30,94")
    }

    func testECBResponseParsing() throws {
        let json = #"{"amount":1.0,"base":"EUR","date":"2026-11-27","rates":{"USD":1.0957}}"#.data(using: .utf8)!
        let r = try ExchangeRates.parse(json, currency: "USD")
        XCTAssertEqual(r.rateMicros, 1_095_700)
        XCTAssertEqual(r.date, Day.make(2026, 11, 27))
        XCTAssertThrowsError(try ExchangeRates.parse(Data("{}".utf8), currency: "USD"))
        XCTAssertEqual(ExchangeRates.url(date: Day.make(2026, 12, 16), currency: "USD").absoluteString,
                       "https://api.frankfurter.dev/v1/2026-12-16?base=EUR&symbols=USD")
    }
}
