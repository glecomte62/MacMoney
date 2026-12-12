import XCTest
@testable import MacMoney

final class WalletCountTests: XCTestCase {
    func testDenominations() {
        XCTAssertEqual(WalletCount.notes, [50_000, 20_000, 10_000, 5_000, 2_000, 1_000, 500])
        XCTAssertEqual(WalletCount.coins, [200, 100, 50, 20, 10, 5, 2, 1])
    }

    func testTotal() {
        XCTAssertEqual(WalletCount.total([2_000: 2, 500: 1, 200: 3, 1: 4]), 4_000 + 500 + 600 + 4)
        XCTAssertEqual(WalletCount.total([:]), 0)
        XCTAssertEqual(WalletCount.total([1_000: -3]), 0)   // jamais négatif
    }

    func testEncodeDecode() {
        let counts = [2_000: 2, 500: 1, 50: 0, 1: 4]
        XCTAssertEqual(WalletCount.encode(counts), "2000:2,500:1,1:4")
        XCTAssertEqual(WalletCount.decode("2000:2,500:1,1:4"), [2_000: 2, 500: 1, 1: 4])
        XCTAssertEqual(WalletCount.decode(""), [:])
        XCTAssertEqual(WalletCount.decode("2000:2,abc,7:3,500:-1,100:x"), [2_000: 2])   // inconnus et illisibles ignorés
    }

    func testLabels() {
        XCTAssertEqual(WalletCount.label(50_000), "500\u{00A0}€")
        XCTAssertEqual(WalletCount.label(200), "2\u{00A0}€")
        XCTAssertEqual(WalletCount.label(50), "0,50\u{00A0}€")
    }
}
