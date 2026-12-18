import XCTest
@testable import MacMoney

final class TradeEntryTests: XCTestCase {
    func testValuesInDollars() throws {
        let e = TradeEntry(kind: .buy, securityUID: UUID(), quantity: "1,5", price: "200", fees: "1", rate: "1,08")
        let v = try e.values(currency: "USD")
        XCTAssertEqual(v.quantityE8, 150_000_000)
        XCTAssertEqual(v.unitPriceMicros, 200_000_000)
        XCTAssertEqual(v.feesMicros, 1_000_000)
        XCTAssertEqual(v.fxRateMicros, 1_080_000)
        // −(1,5 × 200 + 1) ÷ 1,08 = −278,70 €
        XCTAssertEqual(e.proposedAmountCents(currency: "USD"), -27_870)
    }

    func testEuroIgnoresRateAndFeesAreOptional() throws {
        let e = TradeEntry(kind: .sell, securityUID: UUID(), quantity: "2", price: "50", fees: "", rate: "9")
        XCTAssertEqual(try e.values(currency: "EUR").fxRateMicros, 1_000_000)
        XCTAssertEqual(e.proposedAmountCents(currency: "EUR"), 10_000)
    }

    func testDividendNeedsNoQuantity() throws {
        let e = TradeEntry(kind: .dividend, securityUID: UUID(), quantity: "", price: "10", fees: "1,5", rate: "1,1")
        XCTAssertEqual(try e.values(currency: "USD").quantityE8, 0)
        XCTAssertEqual(e.proposedAmountCents(currency: "USD"), 773)
    }

    func testIncompleteEntries() {
        XCTAssertNil(TradeEntry(kind: .buy, securityUID: nil, quantity: "1", price: "1").proposedAmountCents(currency: "EUR"))
        XCTAssertThrowsError(try TradeEntry(kind: .buy, securityUID: nil, quantity: "1", price: "1").values(currency: "EUR"))
        XCTAssertThrowsError(try TradeEntry(kind: .buy, securityUID: UUID(), quantity: "0", price: "1").values(currency: "EUR"))
        XCTAssertThrowsError(try TradeEntry(kind: .buy, securityUID: UUID(), quantity: "1", price: "").values(currency: "EUR"))
        XCTAssertThrowsError(try TradeEntry(kind: .buy, securityUID: UUID(), quantity: "1", price: "2", rate: "").values(currency: "USD"))
        XCTAssertThrowsError(try TradeEntry(kind: .buy, securityUID: UUID(), quantity: "1", price: "2", fees: "x").values(currency: "EUR"))
    }

    func testAutoPayee() {
        XCTAssertEqual(TradeEntry(kind: .buy, quantity: "3").autoPayee(symbol: "FICT"), "Achat 3 FICT")
        XCTAssertEqual(TradeEntry(kind: .sell, quantity: "1.5").autoPayee(symbol: "FICT"), "Vente 1,5 FICT")
        XCTAssertEqual(TradeEntry(kind: .dividend).autoPayee(symbol: "FICT"), "Dividende FICT")
        XCTAssertEqual(TradeEntry(kind: .buy, quantity: "").autoPayee(symbol: "FICT"), "Achat FICT")
    }

    func testFromStoredValuesRoundTrips() {
        let e = TradeEntry(kind: .buy, securityUID: nil, quantityE8: 150_000_000, unitPriceMicros: 200_500_000,
                           feesMicros: 0, fxRateMicros: 1_083_456, currency: "USD")
        XCTAssertEqual(e.quantity, "1,5")
        XCTAssertEqual(e.price, "200,5")
        XCTAssertEqual(e.fees, "")
        XCTAssertEqual(e.rate, "1,083456")
        let eur = TradeEntry(kind: .buy, securityUID: nil, quantityE8: 100_000_000, unitPriceMicros: 1_000_000,
                             feesMicros: 0, fxRateMicros: 1_000_000, currency: "EUR")
        XCTAssertEqual(eur.rate, "")
    }
}
