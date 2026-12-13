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

@MainActor
final class RegisterCategoryIconTests: XCTestCase {
    func testIcons() throws {
        let container = try ModelContainer(for: Schema(SchemaModels.all),
                                           configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        let ctx = ModelContext(container)
        let a = Account(name: "Courant fictif", kind: .checking); ctx.insert(a)
        let b = Account(name: "Épargne fictive", kind: .savings); ctx.insert(b)
        let fuel = MacMoney.Category(name: "Carburant"); ctx.insert(fuel)
        fuel.colorHex = "C0392B"
        let other = MacMoney.Category(name: "Xyzzy"); ctx.insert(other)

        let simple = Transaction(account: a, date: Day.make(2027, 1, 1), payee: "Station fictive"); ctx.insert(simple)
        simple.setSplits([(-5_000, fuel, "")])
        XCTAssertEqual(RegisterModel.categoryIcon(simple, peers: [:]).symbol, "fuelpump.fill")
        XCTAssertEqual(RegisterModel.categoryIcon(simple, peers: [:]).colorHex, 0xC0392B)

        let split = Transaction(account: a, date: Day.make(2027, 1, 2), payee: "Fictif"); ctx.insert(split)
        split.setSplits([(-1_000, fuel, ""), (-2_000, other, "")])
        XCTAssertEqual(RegisterModel.categoryIcon(split, peers: [:]).symbol, "rectangle.split.3x1")

        let none = Transaction(account: a, date: Day.make(2027, 1, 3), payee: "Fictif"); ctx.insert(none)
        none.setSplits([(-1_000, nil, "")])
        XCTAssertNil(RegisterModel.categoryIcon(none, peers: [:]).symbol)

        let transfer = Transaction(account: a, date: Day.make(2027, 1, 4), payee: "Virement"); ctx.insert(transfer)
        transfer.setSplits([(-1_000, nil, "")])
        transfer.orderedSplits.first?.transferAccount = b
        XCTAssertEqual(RegisterModel.categoryIcon(transfer, peers: [:]).symbol, "arrow.left.arrow.right")

        let model = RegisterModel()
        model.reload(account: a, context: ctx)
        XCTAssertEqual(model.rows.first { $0.id == simple.uid }?.categorySymbol, "fuelpump.fill")
    }

    func testPlannedHiddenUnlessShownAndArrivedOnly() {
        func row(_ day: Int, planned: Bool) -> RegisterRowData {
            RegisterRowData(id: UUID(), date: Day.make(2026, 12, day), number: "", payee: "Fictif", category: "", memo: "",
                            amountCents: -100, status: .none, balanceCents: 0, isPlanned: planned)
        }
        let rows = [row(1, planned: false), row(5, planned: true), row(20, planned: true)]
        XCTAssertEqual(RegisterModel.filter(rows, query: "", showPlanned: false).count, 1)
        XCTAssertEqual(RegisterModel.filter(rows, query: "", showPlanned: true).count, 3)
        var p = row(7, planned: true); p.balanceCents = 10; p.projectedBalanceCents = 99
        XCTAssertEqual(RegisterModel.filter([p], query: "", showPlanned: true).first?.balanceCents, 99)
        XCTAssertEqual(RegisterModel.arrivedPlanned(rows, today: Day.make(2026, 12, 13)).map(\.date), [Day.make(2026, 12, 5)])
    }
}
