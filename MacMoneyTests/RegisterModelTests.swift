import SwiftData
import XCTest
@testable import MacMoney

@MainActor
final class RegisterModelTests: XCTestCase {
    var ctx: ModelContext!
    var account: Account!

    override func setUp() async throws {
        let container = try ModelContainer(for: Schema(SchemaModels.all),
                                           configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        ctx = ModelContext(container)
        account = Account(name: "Courant fictif", kind: .checking); ctx.insert(account)
        account.openingBalanceCents = 10_000
    }

    func add(_ day: Int, _ payee: String, _ cents: Int, status: TransactionStatus = .none) -> Transaction {
        let t = Transaction(account: account, date: Day.make(2026, 12, day), payee: payee); ctx.insert(t)
        t.setSplits([(cents, nil, "")])
        t.status = status
        return t
    }

    func testRowsInLedgerOrderWithBalancesAndOrder() throws {
        _ = add(5, "Salaire fictif", 200_000)
        let b = add(2, "Boulangerie fictive", -640, status: .cleared)
        b.valueDate = Day.make(2026, 12, 3)
        try ctx.save()
        let model = RegisterModel()
        model.reload(account: account, context: ctx, today: Day.make(2026, 12, 12))
        XCTAssertEqual(model.rows.map(\.payee), ["Boulangerie fictive", "Salaire fictif"])
        XCTAssertEqual(model.rows.map(\.balanceCents), [9_360, 209_360])
        XCTAssertEqual(model.rows.map(\.order), [0, 1])
        XCTAssertEqual(model.rows[0].valueDate, Day.make(2026, 12, 3))
        XCTAssertEqual(model.summary.cleared, 9_360)
        XCTAssertEqual(model.summary.unclearedCount, 1)
        XCTAssertEqual(model.byID.count, 2)
        XCTAssertEqual(model.revision, 1)
    }

    func testFilterMatchesPayeeCategoryMemoAndAmount() {
        let row = RegisterRowData(id: UUID(), date: Day.make(2026, 12, 2), number: "CB", payee: "Électricité fictive",
                                  category: "Maison › Énergie", memo: "facture décembre", amountCents: -9_200,
                                  status: .none, balanceCents: 0, isPlanned: false)
        XCTAssertEqual(RegisterModel.filter([row], query: "").count, 1)
        XCTAssertEqual(RegisterModel.filter([row], query: "electricite").count, 1)
        XCTAssertEqual(RegisterModel.filter([row], query: "énergie").count, 1)
        XCTAssertEqual(RegisterModel.filter([row], query: "DÉCEMBRE").count, 1)
        XCTAssertEqual(RegisterModel.filter([row], query: "92,00").count, 1)
        XCTAssertEqual(RegisterModel.filter([row], query: "boulangerie").count, 0)
    }

    func testFilterAmountIgnoresSpacesAndAcceptsDotDecimal() {
        let row = RegisterRowData(id: UUID(), date: Day.make(2026, 12, 2), number: "", payee: "Boulangerie fictive",
                                  category: "", memo: "", amountCents: -123_456,
                                  status: .none, balanceCents: 0, isPlanned: false)
        for q in ["1 234,56", "1234,56", "1\u{00A0}234,56", "1234.56"] {
            XCTAssertEqual(RegisterModel.filter([row], query: q).count, 1, q)
        }
        XCTAssertEqual(RegisterModel.filter([row], query: "1234,57").count, 0)
        XCTAssertEqual(RegisterModel.filter([row], query: "boulangerie fictive").count, 1)
    }
}
