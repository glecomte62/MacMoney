import SwiftData
import XCTest
@testable import MacMoney

@MainActor
final class AccountOrderingTests: XCTestCase {
    var ctx: ModelContext!
    var courants: AccountGroup!
    var epargne: AccountGroup!

    override func setUp() async throws {
        let container = try ModelContainer(for: Schema(SchemaModels.all),
                                           configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        ctx = ModelContext(container)
        courants = AccountGroup(name: "Courants fictifs", order: 0); ctx.insert(courants)
        epargne = AccountGroup(name: "Épargne fictive", order: 1); ctx.insert(epargne)
    }

    func make(_ name: String, _ group: AccountGroup?, _ order: Int) -> Account {
        let a = Account(name: name, kind: .checking, group: group, order: order); ctx.insert(a); return a
    }

    func names(_ list: [Account]) -> [String] { list.map(\.name) }

    func testDisplayedOrderGroupsThenUngrouped() throws {
        let c = make("C", nil, 0), b = make("B", epargne, 1), a = make("A", courants, 2)
        let shown = AccountOrdering.displayed(accounts: [c, b, a], groups: [epargne, courants])
        XCTAssertEqual(names(shown), ["A", "B", "C"])
    }

    func testMoveBeforeAccountInSameGroup() throws {
        let a = make("A", courants, 0), b = make("B", courants, 1), c = make("C", courants, 2)
        try AccountOrdering.move(c, before: a, into: courants, accounts: [a, b, c], groups: [courants, epargne], context: ctx)
        XCTAssertEqual(names(AccountOrdering.displayed(accounts: [a, b, c], groups: [courants, epargne])), ["C", "A", "B"])
    }

    func testMoveToEndOfOtherGroup() throws {
        let a = make("A", courants, 0), b = make("B", courants, 1), s = make("S", epargne, 2)
        try AccountOrdering.move(a, before: nil, into: epargne, accounts: [a, b, s], groups: [courants, epargne], context: ctx)
        XCTAssertEqual(a.group?.name, "Épargne fictive")
        XCTAssertEqual(names(AccountOrdering.displayed(accounts: [a, b, s], groups: [courants, epargne])), ["B", "S", "A"])
        XCTAssertEqual([b.order, s.order, a.order], [0, 1, 2])
    }

    func testMoveToUngrouped() throws {
        let a = make("A", courants, 0), b = make("B", nil, 1)
        try AccountOrdering.move(a, before: b, into: nil, accounts: [a, b], groups: [courants, epargne], context: ctx)
        XCTAssertNil(a.group)
        XCTAssertEqual(names(AccountOrdering.displayed(accounts: [a, b], groups: [courants, epargne])), ["A", "B"])
        XCTAssertEqual([a.order, b.order], [0, 1])
    }

    func testHiddenAccountIsRenumberedToo() throws {
        let a = make("A", courants, 0), h = make("H", courants, 1), c = make("C", courants, 2)
        h.hidden = true
        try AccountOrdering.move(c, before: a, into: courants, accounts: [a, h, c], groups: [courants, epargne], context: ctx)
        XCTAssertEqual(names(AccountOrdering.displayed(accounts: [a, h, c], groups: [courants, epargne])), ["C", "A", "H"])
        XCTAssertEqual([c.order, a.order, h.order], [0, 1, 2])
    }

    func testMoveOntoItselfIsNoOp() throws {
        let a = make("A", courants, 5), b = make("B", courants, 9)
        try AccountOrdering.move(a, before: a, into: epargne, accounts: [a, b], groups: [courants, epargne], context: ctx)
        XCTAssertEqual([a.order, b.order], [5, 9])
        XCTAssertEqual(a.group?.name, "Courants fictifs")
    }

    func testMoveDownWithinGroup() throws {
        let a = make("A", courants, 0), b = make("B", courants, 1), c = make("C", courants, 2)
        try AccountOrdering.move(a, before: c, into: courants, accounts: [a, b, c], groups: [courants, epargne], context: ctx)
        XCTAssertEqual(names(AccountOrdering.displayed(accounts: [a, b, c], groups: [courants, epargne])), ["B", "A", "C"])
    }

    func testAccountsOfUnlistedGroupAreKept() throws {
        let autre = AccountGroup(name: "Hors liste fictif", order: 2); ctx.insert(autre)
        let a = make("A", courants, 0), x = make("X", autre, 1)
        try AccountOrdering.move(a, before: nil, into: courants, accounts: [a, x], groups: [courants, epargne], context: ctx)
        XCTAssertEqual(Set([a.order, x.order]).count, 2)
    }
}
