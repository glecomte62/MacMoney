import XCTest
@testable import MacMoney

final class PortfolioMathTests: XCTestCase {
    typealias T = PortfolioMath.Trade
    let e8 = 100_000_000

    func buy(_ day: Int, _ q: Int, _ cents: Int) -> T { T(kind: .buy, date: Day.make(2026, 1, day), order: 0, quantityE8: q * e8, amountCents: -cents) }
    func sell(_ day: Int, _ q: Int, _ cents: Int) -> T { T(kind: .sell, date: Day.make(2026, 1, day), order: 0, quantityE8: q * e8, amountCents: cents) }

    func testTwoBuysGiveWeightedAverage() {
        let p = PortfolioMath.position([buy(2, 10, 100_000), buy(5, 10, 120_000)])
        XCTAssertEqual(p.quantityE8, 20 * e8)
        XCTAssertEqual(p.costCents, 220_000)
        XCTAssertEqual(p.averageCostCents, 11_000)
    }

    func testPartialSaleKeepsAverageAndRealizesGain() {
        let p = PortfolioMath.position([buy(2, 10, 100_000), sell(9, 4, 50_000)])
        XCTAssertEqual(p.quantityE8, 6 * e8)
        XCTAssertEqual(p.costCents, 60_000)
        XCTAssertEqual(p.averageCostCents, 10_000)
        XCTAssertEqual(p.realizedCents, 10_000)
    }

    func testFullSaleClosesLine() {
        let p = PortfolioMath.position([buy(2, 3, 30_001), sell(9, 3, 29_000)])
        XCTAssertEqual(p.quantityE8, 0)
        XCTAssertEqual(p.costCents, 0)
        XCTAssertNil(p.averageCostCents)
        XCTAssertEqual(p.realizedCents, -1_001)
    }

    func testOrderBySortsTradesByDate() {
        // Vente saisie avant l'achat dans la liste, mais datée après : le coût vendu part de l'achat.
        let p = PortfolioMath.position([sell(9, 5, 60_000), buy(2, 10, 100_000)])
        XCTAssertEqual(p.realizedCents, 10_000)
    }

    func testDividends() {
        let d = T(kind: .dividend, date: Day.make(2026, 2, 1), order: 0, quantityE8: 0, amountCents: 1_234)
        let p = PortfolioMath.position([buy(2, 1, 10_000), d, d])
        XCTAssertEqual(p.dividendsCents, 2_468)
        XCTAssertEqual(p.costCents, 10_000)
    }

    func testQuantityBefore() {
        let trades = [buy(2, 10, 100_000), sell(9, 4, 50_000)]
        XCTAssertEqual(PortfolioMath.quantity(trades, before: Day.make(2026, 1, 9), order: 0), 10 * e8)
        XCTAssertEqual(PortfolioMath.quantity(trades, before: Day.make(2026, 1, 10), order: 0), 6 * e8)
        XCTAssertEqual(PortfolioMath.quantity(trades, before: Day.make(2026, 1, 1), order: 0), 0)
    }

    func testValueInDollars() {
        // 10 × 200 $ ÷ 1,08 = 1 851,85 €
        XCTAssertEqual(PortfolioMath.valueCents(quantityE8: 10 * e8, priceMicros: 200_000_000, ratePerEurMicros: 1_080_000), 185_185)
        XCTAssertEqual(PortfolioMath.valueCents(quantityE8: 15 * e8 / 10, priceMicros: 80_500_000, ratePerEurMicros: 1_000_000), 12_075)
    }

    func testProposedAmounts() {
        // Achat 3 × 200 $ + 1 $ de frais au taux 1,08 → −556,48 €
        XCTAssertEqual(PortfolioMath.proposedAmountCents(kind: .buy, quantityE8: 3 * e8, unitPriceMicros: 200_000_000,
                                                         feesMicros: 1_000_000, fxRateMicros: 1_080_000), -55_648)
        // Vente 2 × 50 € − 1 € → +99 €
        XCTAssertEqual(PortfolioMath.proposedAmountCents(kind: .sell, quantityE8: 2 * e8, unitPriceMicros: 50_000_000,
                                                         feesMicros: 1_000_000, fxRateMicros: 1_000_000), 9_900)
        // Dividende brut 10 $ − 1,50 $ retenue, taux 1,10 → 7,73 €
        XCTAssertEqual(PortfolioMath.proposedAmountCents(kind: .dividend, quantityE8: 0, unitPriceMicros: 10_000_000,
                                                         feesMicros: 1_500_000, fxRateMicros: 1_100_000), 773)
    }

    func testParseAndFormat() {
        XCTAssertEqual(PortfolioMath.parse("1,5", scale: 8), 150_000_000)
        XCTAssertEqual(PortfolioMath.parse(" 2.25 ", scale: 6), 2_250_000)
        XCTAssertEqual(PortfolioMath.parse("0,00012345", scale: 8), 12_345)
        XCTAssertEqual(PortfolioMath.parse("1 234,5", scale: 2), 123_450)
        XCTAssertEqual(PortfolioMath.parse("12", scale: 6), 12_000_000)
        XCTAssertNil(PortfolioMath.parse("abc", scale: 8))
        XCTAssertNil(PortfolioMath.parse("-1", scale: 8))
        XCTAssertNil(PortfolioMath.parse("1,123456789", scale: 8))
        XCTAssertNil(PortfolioMath.parse("", scale: 8))
        XCTAssertEqual(PortfolioMath.format(150_000_000, scale: 8, maxFraction: 8), "1,5")
        XCTAssertEqual(PortfolioMath.format(12_345, scale: 8, maxFraction: 8), "0,00012345")
        XCTAssertEqual(PortfolioMath.format(200_000_000, scale: 6, maxFraction: 4), "200")
        XCTAssertEqual(PortfolioMath.format(1_083_456, scale: 6, maxFraction: 4), "1,0835")
    }

    func testRevolutNvdaRoundTripInDollarsAndEuros() {
        // Achat 39,99 $ (37,20 €), vente 30,94 $ (28,78 €) : perte 9,05 $ / 8,42 €.
        let q = 26_404_864
        let buy = T(kind: .buy, date: Day.make(2026, 11, 30), order: 0, quantityE8: q, amountCents: -3_720,
                    currencyMicros: PortfolioMath.currencyMicros(kind: .buy, quantityE8: q, unitPriceMicros: 147_320_000, feesMicros: 1_090_354))
        let sell = T(kind: .sell, date: Day.make(2026, 12, 16), order: 0, quantityE8: q, amountCents: 2_878,
                     currencyMicros: PortfolioMath.currencyMicros(kind: .sell, quantityE8: q, unitPriceMicros: 121_230_000, feesMicros: 1_070_617))
        XCTAssertEqual(buy.currencyMicros, -39_990_000)
        XCTAssertEqual(sell.currencyMicros, 30_940_000)
        let p = PortfolioMath.position([buy, sell])
        XCTAssertEqual(p.quantityE8, 0)
        XCTAssertEqual(p.realizedMicros, -9_050_000)
        XCTAssertEqual(p.realizedCents, -842)
        XCTAssertEqual(p.costMicros, 0)
    }
}
