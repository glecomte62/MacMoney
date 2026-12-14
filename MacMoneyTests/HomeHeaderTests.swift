import SwiftData
import SwiftUI
import XCTest
@testable import MacMoney

/// En-tête de l'Accueil : une tuile par groupe, « Prêts » réunis avec leurs mensualités, net mis en avant.
@MainActor
final class HomeHeaderTests: XCTestCase {
    func testLabelsRestoreAccents() {
        XCTAssertEqual(HomeView.label("EPARGNE"), "Épargne")
        XCTAssertEqual(HomeView.label("PRETS"), "Prêts")
        XCTAssertEqual(HomeView.label("COMPTES"), "Comptes")
        XCTAssertEqual(HomeView.label("EPARGNE LONG TERME"), "Épargne long terme")
        XCTAssertEqual(HomeView.label("Épargne"), "Épargne")
    }

    func testTiles() throws {
        let container = try ModelContainer(for: Schema(SchemaModels.all), configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        let ctx = ModelContext(container)
        func acc(_ n: String, _ k: AccountKind) -> Account { let a = Account(name: n, kind: k); ctx.insert(a); return a }
        let sections = [
            SidebarModel.Section(id: .ungrouped, title: "COMPTES", group: nil,
                                 accounts: [acc("Courant", .checking), acc("Factures", .checking)], total: 1_018_240),
            SidebarModel.Section(id: .ungrouped, title: "EPARGNE", group: nil, accounts: [acc("Livret", .savings)], total: 922_261),
            SidebarModel.Section(id: .ungrouped, title: "CARTES", group: nil, accounts: [acc("Visa", .creditCard)], total: 0),
            SidebarModel.Section(id: .ungrouped, title: "PRETS", group: nil,
                                 accounts: [acc("Immo", .loan), acc("Auto", .loan)], total: -37_320_889),
        ]
        let proj = [LoanOutlook.Projection(key: "a", name: "Immo", colorIndex: 0, remainingCents: 1, monthlyCents: 98_000,
                                           endMonth: Day.make(2045, 4, 1), isEstimated: false, points: []),
                    LoanOutlook.Projection(key: "b", name: "Auto", colorIndex: 1, remainingCents: 1, monthlyCents: 32_000,
                                           endMonth: Day.make(2030, 2, 1), isEstimated: false, points: [])]
        let tiles = HomeView.tiles(sections: sections, net: -35_380_388, projections: proj)
        XCTAssertEqual(tiles.map(\.label), ["Comptes", "Épargne", "Cartes", "Prêts", "Net"])
        XCTAssertEqual(tiles.map(\.cents), [1_018_240, 922_261, 0, -37_320_889, -35_380_388])
        XCTAssertEqual(tiles[0].detail, "2 comptes")
        XCTAssertEqual(tiles[1].symbol, AccountKind.savings.symbol)
        XCTAssertEqual(tiles[3].detail, "2 prêts · \(Money.format(130_000, currency: true)) / mois")
        XCTAssertTrue(tiles[4].emphasized)
        XCTAssertEqual(tiles.filter(\.emphasized).count, 1)

        let view = LazyVGrid(columns: [GridItem(.adaptive(minimum: 190, maximum: 320), spacing: 12)], spacing: 12) {
            ForEach(tiles) { HomeTotalTile(tile: $0) }
        }
        .padding(12)
        .environment(\.theme, ResolvedTheme.make(.ledger, dark: false))
        let rep = try XCTUnwrap(ThemedComponentsTests.render(view, size: CGSize(width: 1100, height: 120)))
        if let out = ProcessInfo.processInfo.environment["MM_PREVIEW_OUT"] {
            try XCTUnwrap(rep.representation(using: .png, properties: [:]))
                .write(to: URL(fileURLWithPath: out).appendingPathComponent("accueil-tuiles.png"))
        }
    }
}
