import XCTest
@testable import MacMoney

final class BanknotesTests: XCTestCase {
    func testSeries() {
        XCTAssertEqual(Banknotes.values, [5, 10, 20, 50, 100, 200, 500])
        let mains = Banknotes.values.map(Banknotes.mainColor)
        XCTAssertEqual(Set(mains).count, mains.count, "une couleur par valeur")
        XCTAssertEqual(Banknotes.mainColor(50), 0x8C2F39)
        XCTAssertTrue(Banknotes.values.allSatisfy { !Banknotes.words($0).isEmpty })
        XCTAssertEqual(Banknotes.words(200), "DEUX CENTS")
    }

    func testMix() {
        XCTAssertEqual(Banknotes.mix(0x000000, 0xFFFFFF, 0.5), 0x808080)
        XCTAssertEqual(Banknotes.mix(0x123456, 0xFFFFFF, 0), 0x123456)
        XCTAssertEqual(Banknotes.mix(0x123456, 0xFFFFFF, 1), 0xFFFFFF)
    }

    func testDarkPaleIsDarker() {
        func luminance(_ c: UInt32) -> Int { Int((c >> 16) & 0xFF) + Int((c >> 8) & 0xFF) + Int(c & 0xFF) }
        for v in Banknotes.values {
            XCTAssertLessThan(luminance(Banknotes.colors(v, dark: true).pale), luminance(Banknotes.colors(v, dark: false).pale), "\(v)")
        }
    }

    func testInkStandsOutFromPale() {
        func luminance(_ c: UInt32) -> Int { Int((c >> 16) & 0xFF) + Int((c >> 8) & 0xFF) + Int(c & 0xFF) }
        for v in Banknotes.values {
            for dark in [false, true] {
                let c = Banknotes.colors(v, dark: dark)
                XCTAssertGreaterThan(abs(luminance(c.ink) - luminance(c.pale)), 250, "\(v) sombre=\(dark)")
            }
        }
    }

    func testSerial() {
        XCTAssertTrue(Banknotes.serial(50).hasPrefix("MM 0050 "))
        XCTAssertEqual(Banknotes.serial(50), Banknotes.serial(50))
        XCTAssertEqual(Banknotes.serial(50).count, 12)
    }

    func testTiers() {
        XCTAssertEqual(Banknotes.tier(totalCents: -1), 0)
        XCTAssertEqual(Banknotes.tier(totalCents: 0), 1)
        XCTAssertEqual(Banknotes.tier(totalCents: 99_999), 1)
        XCTAssertEqual(Banknotes.tier(totalCents: 100_000), 2)
        XCTAssertEqual(Banknotes.tier(totalCents: 499_999), 2)
        XCTAssertEqual(Banknotes.tier(totalCents: 500_000), 3)
        XCTAssertEqual(Banknotes.tier(totalCents: 1_999_999), 3)
        XCTAssertEqual(Banknotes.tier(totalCents: 2_000_000), 4)
        XCTAssertEqual(Banknotes.tier(totalCents: 9_999_999), 4)
        XCTAssertEqual(Banknotes.tier(totalCents: 10_000_000), 5)
    }

    func testStackValues() {
        XCTAssertEqual(Banknotes.stackValues(tier: 0), [10])
        XCTAssertEqual(Banknotes.stackValues(tier: 1), [10])
        XCTAssertEqual(Banknotes.stackValues(tier: 3), [10, 20, 50])
        XCTAssertEqual(Banknotes.stackValues(tier: 5), [10, 20, 50, 100, 200])
        XCTAssertEqual(Banknotes.stackValues(tier: 9), [10, 20, 50, 100, 200])
    }
}
