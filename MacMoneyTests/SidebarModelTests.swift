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
        XCTAssertEqual(sections.last?.id, .ungrouped)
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

    func testPlannedPastExcludedFromBalance() throws {
        let a = Account(name: "A fictif", kind: .checking); ctx.insert(a)
        let real = Transaction(account: a, date: Day.make(2026, 12, 1), payee: "Réelle"); ctx.insert(real)
        real.setSplits([(1000, nil, "")])
        let planned = Transaction(account: a, date: Day.make(2026, 12, 5), payee: "Prévue passée"); ctx.insert(planned)
        planned.setSplits([(-3000, nil, "")])
        planned.isPlanned = true
        XCTAssertEqual(SidebarModel.balance(a, today: Day.make(2026, 12, 12)), 1000)
    }

    func testGroupTotalsAndGrandTotal() throws {
        let g = AccountGroup(name: "Groupe fictif", order: 0); ctx.insert(g)
        let a = Account(name: "A fictif", kind: .checking); ctx.insert(a); a.group = g; a.openingBalanceCents = 1000
        let b = Account(name: "B fictif", kind: .checking); ctx.insert(b); b.group = g; b.openingBalanceCents = -250
        b.hidden = true
        let c = Account(name: "C fictif", kind: .checking); ctx.insert(c); c.openingBalanceCents = 40
        let excluded = Account(name: "D fictif", kind: .checking); ctx.insert(excluded); excluded.group = g
        excluded.openingBalanceCents = 99_999; excluded.includedInTotal = false
        let sections = SidebarModel.sections(accounts: [a, b, c, excluded], groups: [g], showHidden: false,
                                             today: Day.make(2026, 12, 12))
        XCTAssertEqual(sections.first?.total, 750)   // compte caché compté, compte exclu du total ignoré
        XCTAssertEqual(sections.last?.total, 40)
        XCTAssertEqual(SidebarModel.grandTotal(accounts: [a, b, c, excluded], today: Day.make(2026, 12, 12)), 790)
    }

    func testHomeSectionsSkipArchivesAndUncountedSections() {
        let courant = AccountGroup(name: "COMPTES", order: 0); ctx.insert(courant)
        let archives = AccountGroup(name: "GRP - ARCHIVES", order: 1); ctx.insert(archives)
        let a = Account(name: "A fictif", kind: .checking); ctx.insert(a); a.group = courant
        let old = Account(name: "Ancien fictif", kind: .checking); ctx.insert(old); old.group = archives
        let owner = Account(name: "Titulaire fictif", kind: .other); ctx.insert(owner); owner.includedInTotal = false
        let prefs = AppPreferences(defaults: UserDefaults(suiteName: "test-\(UUID().uuidString)")!)
        let titles = { SidebarModel.homeSections(accounts: [a, old, owner], groups: [courant, archives],
                                                 hiddenOnHome: prefs.isHiddenOnHome).map(\.title) }
        XCTAssertEqual(titles(), ["COMPTES"])
        prefs.setHiddenOnHome("GRP - ARCHIVES", false, allGroups: ["COMPTES", "GRP - ARCHIVES"])
        XCTAssertEqual(titles(), ["COMPTES", "GRP - ARCHIVES"])
        prefs.setHiddenOnHome("COMPTES", true, allGroups: ["COMPTES", "GRP - ARCHIVES"])
        XCTAssertEqual(titles(), ["GRP - ARCHIVES"])
    }
}
