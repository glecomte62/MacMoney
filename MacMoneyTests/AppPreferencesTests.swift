import SwiftUI
import XCTest
@testable import MacMoney

@MainActor
final class AppPreferencesTests: XCTestCase {
    var suite: String!
    var defaults: UserDefaults!

    override func setUp() async throws {
        suite = "mm-prefs-\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suite)
    }

    override func tearDown() async throws { defaults.removePersistentDomain(forName: suite) }

    func testDefaults() {
        let p = AppPreferences(defaults: defaults)
        XCTAssertEqual(p.theme, .ledger)
        XCTAssertEqual(p.appearance, .system)
        XCTAssertEqual(p.density, .normal)
        XCTAssertEqual(p.textScale, 1)
        XCTAssertTrue(p.alternatingRows)
        XCTAssertTrue(p.showSidebarBalances)
        XCTAssertFalse(p.showHiddenAccounts)
        XCTAssertFalse(p.showPlannedInRegister)
        XCTAssertNil(p.homeHiddenGroups)
        XCTAssertTrue(p.isHiddenOnHome("GRP - Archivés"))
        XCTAssertFalse(p.isHiddenOnHome("EPARGNE"))
        XCTAssertTrue(p.inspectorVisible)
        XCTAssertEqual(p.inspectorHeight, AppPreferences.defaultInspectorHeight)
        XCTAssertNil(p.accentHex(for: .ledger))
    }

    func testValuesPersist() {
        let p = AppPreferences(defaults: defaults)
        p.theme = .aqua
        p.appearance = .dark
        p.density = .compact
        p.textScale = 1.2
        p.alternatingRows = false
        p.collapsedGroups = ["Épargne fictive"]
        p.inspectorHeight = 300
        p.setAccentHex(0xC0392B, for: .aqua)

        let q = AppPreferences(defaults: defaults)
        XCTAssertEqual(q.theme, .aqua)
        XCTAssertEqual(q.appearance, .dark)
        XCTAssertEqual(q.density, .compact)
        XCTAssertEqual(q.textScale, 1.2, accuracy: 0.0001)
        XCTAssertFalse(q.alternatingRows)
        XCTAssertEqual(q.collapsedGroups, ["Épargne fictive"])
        XCTAssertEqual(q.inspectorHeight, 300)
        XCTAssertEqual(q.accentHex(for: .aqua), 0xC0392B)
        XCTAssertNil(q.accentHex(for: .ledger))
        q.setAccentHex(nil, for: .aqua)
        XCTAssertNil(AppPreferences(defaults: defaults).accentHex(for: .aqua))
    }

    func testInvalidValuesFallBack() {
        defaults.set("violet", forKey: "theme")
        defaults.set("énorme", forKey: "density")
        defaults.set(9.0, forKey: "textScale")
        defaults.set(5.0, forKey: "inspectorHeight")
        defaults.set(Data("pas du json".utf8), forKey: "columns.compte-fictif")
        let p = AppPreferences(defaults: defaults)
        XCTAssertEqual(p.theme, .ledger)
        XCTAssertEqual(p.density, .normal)
        XCTAssertEqual(p.textScale, AppPreferences.textScaleRange.upperBound)
        XCTAssertEqual(p.inspectorHeight, AppPreferences.inspectorHeightRange.lowerBound)
        XCTAssertEqual(p.columnCustomization(forAccount: "compte-fictif"), TableColumnCustomization<RegisterRowData>())
    }

    func testColumnsPerAccount() {
        let p = AppPreferences(defaults: defaults)
        var c = TableColumnCustomization<RegisterRowData>()
        c[visibility: "memo"] = .hidden
        p.setColumnCustomization(c, forAccount: "compte-a-fictif")

        let q = AppPreferences(defaults: defaults)
        XCTAssertEqual(q.columnCustomization(forAccount: "compte-a-fictif")[visibility: "memo"], .hidden)
        XCTAssertEqual(q.columnCustomization(forAccount: "compte-b-fictif"), TableColumnCustomization<RegisterRowData>())
    }

    func testRemoveColumnCustomization() {
        let p = AppPreferences(defaults: defaults)
        var c = TableColumnCustomization<RegisterRowData>()
        c[visibility: "memo"] = .hidden
        p.setColumnCustomization(c, forAccount: "compte-a-fictif")
        p.setColumnCustomization(c, forAccount: "compte-b-fictif")
        p.removeColumnCustomization(forAccount: "compte-a-fictif")

        XCTAssertNil(defaults.data(forKey: "columns.compte-a-fictif"))
        XCTAssertEqual(p.columnCustomization(forAccount: "compte-a-fictif"), TableColumnCustomization<RegisterRowData>())
        XCTAssertEqual(p.columnCustomization(forAccount: "compte-b-fictif")[visibility: "memo"], .hidden)
    }

    func testResolvedThemeUsesAccentOverride() {
        let p = AppPreferences(defaults: defaults)
        p.theme = .modern
        p.setAccentHex(0x123456, for: .modern)
        let t = p.resolvedTheme(dark: false)
        XCTAssertEqual(t.id, .modern)
        XCTAssertEqual(t.accent, 0x123456)
        XCTAssertEqual(p.resolvedTheme(dark: true).palette, ThemeID.modern.palette(dark: true))
    }

    func testHomeHiddenGroupsPersist() {
        let p = AppPreferences(defaults: defaults)
        p.setHiddenOnHome("EPARGNE", true, allGroups: ["EPARGNE", "GRP - ARCHIVES"])
        let q = AppPreferences(defaults: defaults)
        XCTAssertEqual(q.homeHiddenGroups, ["EPARGNE", "GRP - ARCHIVES"])   // la règle des archives est conservée
        XCTAssertTrue(q.isHiddenOnHome("EPARGNE"))
    }
}
