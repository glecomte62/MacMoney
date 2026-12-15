import XCTest
@testable import MacMoney

final class SimilarRecentTests: XCTestCase {
    typealias P = ImportPipeline

    func e(_ m: Int, _ d: Int, _ amount: Int, _ payee: String, planned: Bool = false, uid: UUID = UUID()) -> P.Existing {
        P.Existing(uid: uid, date: Day.make(2026, m, d), amountCents: amount, payee: payee, sourceID: nil,
                   isUncleared: false, isPlanned: planned)
    }

    func testSameAmountOrCloseIsKeptMostRecentFirst() {
        let existing = [
            e(12, 1, -640, "Pain"),                  // même montant
            e(12, 3, -999, "BOULANGERIE FICTIVE"),   // bénéficiaire proche
            e(12, 4, -123, "Garage"),                // ni l'un ni l'autre
            e(9, 1, -640, "Pain"),                   // trop ancien
            e(12, 30, -640, "Pain"),                 // trop loin après
            e(12, 2, -640, "Pain", planned: true),   // échéance
        ]
        let r = P.similarRecent(date: Day.make(2026, 12, 5), amountCents: -640, payees: ["Boulangerie Fictive"], existing: existing)
        XCTAssertEqual(r.map(\.date), [Day.make(2026, 12, 3), Day.make(2026, 12, 1)])
    }

    func testLimitKeepsDetectedDuplicate() {
        let dup = UUID()
        var existing = (1...10).map { e(12, $0, -640, "Pain") }
        existing.append(e(10, 1, -640, "Pain", uid: dup))   // hors fenêtre mais c'est le doublon détecté
        let r = P.similarRecent(date: Day.make(2026, 12, 12), amountCents: -640, payees: ["Pain"], existing: existing, keep: dup, limit: 4)
        XCTAssertEqual(r.count, 4)
        XCTAssertEqual(r.last?.uid, dup)
        XCTAssertEqual(r.first?.date, Day.make(2026, 12, 10))
    }
}
