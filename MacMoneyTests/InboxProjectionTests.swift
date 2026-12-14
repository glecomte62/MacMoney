import XCTest
@testable import MacMoney

@MainActor
final class InboxProjectionTests: XCTestCase {
    func pending(_ amount: Int, duplicate: Bool = false, match: Bool = false) -> PendingTransaction {
        let line = ImportLine(date: Day.make(2026, 12, 14), amountCents: amount, payee: "Fictif")
        let proposal = ImportPipeline.Proposal(line: line, fingerprint: "f\(amount)", payee: "Fictif", categoryText: "",
                                               duplicateUID: duplicate ? UUID() : nil, matchUID: match ? UUID() : nil)
        return PendingTransaction(account: nil, proposal: proposal, origin: .file)
    }

    func testFutureBalanceSkipsDuplicatesAndMatches() {
        let lines = [pending(-478), pending(-610, duplicate: true), pending(10_000), pending(-4_280, match: true)]
        let result = InboxSection.projectedBalances(start: 100_000, lines: lines)
        XCTAssertEqual(result.after, [99_522, 99_522, 109_522, 109_522])
        XCTAssertEqual(result.total, 109_522)
        XCTAssertFalse(InboxSection.addsToBalance(lines[1]))
        XCTAssertFalse(InboxSection.addsToBalance(lines[3]))
    }

    func testNoLinesKeepsBalance() {
        XCTAssertEqual(InboxSection.projectedBalances(start: -250, lines: []).total, -250)
    }
}
