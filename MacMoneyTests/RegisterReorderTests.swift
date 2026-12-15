import SwiftData
import XCTest
@testable import MacMoney

final class RegisterReorderTests: XCTestCase {
    typealias I = RegisterReorder.Item
    let a = UUID(), b = UUID(), c = UUID(), d = UUID(), e = UUID()
    var book: [I] {
        [I(id: a, date: Day.make(2026, 12, 14), sortIndex: 0), I(id: b, date: Day.make(2026, 12, 14), sortIndex: 1),
         I(id: c, date: Day.make(2026, 12, 15), sortIndex: 0), I(id: d, date: Day.make(2026, 12, 15), sortIndex: 1),
         I(id: e, date: Day.make(2026, 12, 15), sortIndex: 2)]
    }
    /// Affiché du plus récent au plus ancien.
    var shown: [UUID] { [e, d, c, b, a] }

    func testReorderWithinDay() throws {
        // c (le plus ancien du 15) monté tout en haut.
        let r = try XCTUnwrap(RegisterReorder.move(c, book: book, shown: shown, offset: 0, descending: true))
        XCTAssertEqual(r.date, Day.make(2026, 12, 15))
        XCTAssertEqual(r.sortIndexes, [d: 0, e: 1, c: 2])
    }

    func testMoveToAnotherDayTakesDateOfRowBelow() throws {
        // e (15) déposé entre b et a (14) : prend le 14, entre a et b.
        let r = try XCTUnwrap(RegisterReorder.move(e, book: book, shown: shown, offset: 4, descending: true))
        XCTAssertEqual(r.date, Day.make(2026, 12, 14))
        XCTAssertEqual(r.sortIndexes, [a: 0, e: 1, b: 2])
    }

    func testDayBoundaryKeepsOwnDate() throws {
        // b (14) déposé entre c (15) et b lui-même… ou a (14) déposé juste sous c : reste le 14, en haut du 14.
        let r = try XCTUnwrap(RegisterReorder.move(a, book: book, shown: shown, offset: 3, descending: true))
        XCTAssertEqual(r.date, Day.make(2026, 12, 14))
        XCTAssertEqual(r.sortIndexes, [b: 0, a: 1])
        // c (15) déposé au même endroit (entre c et b) : reste le 15, en bas du 15 (déjà le cas).
        XCTAssertNil(RegisterReorder.move(c, book: book, shown: shown, offset: 3, descending: true))
    }

    func testBottomOfListTakesDateOfRowAbove() throws {
        let r = try XCTUnwrap(RegisterReorder.move(e, book: book, shown: shown, offset: 5, descending: true))
        XCTAssertEqual(r.date, Day.make(2026, 12, 14))
        XCTAssertEqual(r.sortIndexes, [e: 0, a: 1, b: 2])
    }

    func testAscendingDisplay() throws {
        // Affiché du plus ancien au plus récent : a monté sous d, au-dessus de e → le 15, entre d et e.
        let r = try XCTUnwrap(RegisterReorder.move(a, book: book, shown: [a, b, c, d, e], offset: 4, descending: false))
        XCTAssertEqual(r.date, Day.make(2026, 12, 15))
        XCTAssertEqual(r.sortIndexes, [c: 0, d: 1, a: 2, e: 3])
    }

    func testNoChange() {
        XCTAssertNil(RegisterReorder.move(d, book: book, shown: shown, offset: 1, descending: true))
        XCTAssertNil(RegisterReorder.move(d, book: book, shown: shown, offset: 2, descending: true))
    }
}

@MainActor
final class RegisterMoveStoreTests: XCTestCase {
    func testMoveChangesDateOrderAndPeer() throws {
        let container = try ModelContainer(for: Schema(SchemaModels.all), configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        let ctx = ModelContext(container)
        let a = Account(name: "Courant fictif", kind: .checking); ctx.insert(a)
        let s = Account(name: "Épargne fictive", kind: .savings); ctx.insert(s)
        func make(_ day: Int, _ payee: String, to: Account? = nil) throws -> MacMoney.Transaction {
            try TransactionStore.create(TransactionDraft(date: Day.make(2026, 12, day), payee: payee, number: "", method: "", memo: "",
                                                         status: .none, splits: [.init(amountCents: -100, category: nil, memo: "")],
                                                         transferAccount: to), in: a, context: ctx)
        }
        let x = try make(14, "X"), y = try make(14, "Y"), z = try make(15, "Z", to: s)
        let book = a.transactions.map { RegisterReorder.Item(id: $0.uid, date: $0.date, sortIndex: $0.sortIndex) }
        // Z (15, virement) déposé entre Y et X : passe au 14, entre X et Y ; l'autre côté suit la date.
        let r = try XCTUnwrap(RegisterReorder.move(z.uid, book: book, shown: [z.uid, y.uid, x.uid], offset: 2, descending: true))
        try TransactionStore.move(z, to: r, context: ctx)
        XCTAssertEqual(z.date, Day.make(2026, 12, 14))
        XCTAssertEqual([x, z, y].map(\.sortIndex), [0, 1, 2])
        XCTAssertEqual(try TransactionStore.peer(of: z, context: ctx)?.date, Day.make(2026, 12, 14))

        y.status = .reconciled
        try ctx.save()
        let r2 = RegisterReorder.Result(date: Day.make(2026, 12, 20), sortIndexes: [y.uid: 0])
        XCTAssertThrowsError(try TransactionStore.move(y, to: r2, context: ctx))
        XCTAssertEqual(y.date, Day.make(2026, 12, 14))
    }
}
