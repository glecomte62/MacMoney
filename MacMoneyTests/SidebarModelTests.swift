import SwiftData
import XCTest
@testable import MacMoney

@MainActor
final class SidebarModelTests: XCTestCase {
    var ctx: ModelContext!

    override func setUp() async throws {
        let container = try ModelContainer(for: Schema(SchemaModels.all),
                                           configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        ctx = ModelContext(container)
    }

    func testSectionsSkipHiddenAndEmptyUngrouped() throws {
        let g = AccountGroup(name: "Courants fictifs", order: 0); ctx.insert(g)
        let empty = AccountGroup(name: "Vide fictif", order: 1); ctx.insert(empty)
        let a = Account(name: "A fictif", kind: .checking, group: g, order: 0); ctx.insert(a)
        let h = Account(name: "Caché fictif", kind: .checking, group: g, order: 1); ctx.insert(h)
        h.hidden = true

        let sections = SidebarModel.sections(accounts: [a, h], groups: [g, empty], showHidden: false)
        XCTAssertEqual(sections.map(\.title), ["Courants fictifs", "Vide fictif"])
        XCTAssertEqual(sections[0].accounts.map(\.name), ["A fictif"])
        XCTAssertTrue(sections[1].accounts.isEmpty)

        let all = SidebarModel.sections(accounts: [a, h], groups: [g, empty], showHidden: true)
        XCTAssertEqual(all[0].accounts.map(\.name), ["A fictif", "Caché fictif"])
    }

    func testUngroupedSectionLast() throws {
        let g = AccountGroup(name: "Courants fictifs", order: 0); ctx.insert(g)
        let a = Account(name: "Libre fictif", kind: .cash, group: nil, order: 0); ctx.insert(a)
        let sections = SidebarModel.sections(accounts: [a], groups: [g], showHidden: false)
        XCTAssertEqual(sections.map(\.title), ["Courants fictifs", SidebarModel.ungroupedTitle])
        XCTAssertEqual(sections.last?.id, SidebarModel.ungroupedID)
    }

    func testBalanceUntilToday() throws {
        let a = Account(name: "A fictif", kind: .checking); ctx.insert(a)
        a.openingBalanceCents = 1000
        let past = Transaction(account: a, date: Day.make(2026, 12, 1), payee: "Passé"); ctx.insert(past)
        past.setSplits([(-300, nil, "")])
        let future = Transaction(account: a, date: Day.make(2026, 12, 31), payee: "Futur"); ctx.insert(future)
        future.setSplits([(-500, nil, "")])
        XCTAssertEqual(SidebarModel.balance(a, today: Day.make(2026, 12, 12)), 700)
    }
}
