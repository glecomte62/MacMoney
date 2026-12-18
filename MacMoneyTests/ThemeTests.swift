import XCTest
@testable import MacMoney

final class ThemeTests: XCTestCase {
    func testContrastFormula() {
        XCTAssertEqual(Contrast.ratio(0x000000, 0xFFFFFF), 21, accuracy: 0.01)
        XCTAssertEqual(Contrast.ratio(0x777777, 0x777777), 1, accuracy: 0.001)
    }

    func testEveryPaletteIsReadable() {
        for id in ThemeID.allCases {
            for dark in [false, true] {
                let p = id.palette(dark: dark)
                let name = "\(id.rawValue) \(dark ? "sombre" : "clair")"
                func check(_ a: UInt32, _ b: UInt32, _ min: Double, _ what: String) {
                    XCTAssertGreaterThanOrEqual(Contrast.ratio(a, b), min, "\(name) : \(what)")
                }
                check(p.registerText, p.paper, 4.5, "texte / papier")
                check(p.registerText, p.paperAlt, 4.5, "texte / ligne alternée")
                check(p.registerSecondaryText, p.paper, 4.5, "texte secondaire / papier")
                check(p.registerSecondaryText, p.paperAlt, 4.5, "texte secondaire / ligne alternée")
                check(p.registerText, p.fieldBackground, 4.5, "texte / champ")
                check(p.sidebarText, p.sidebarTop, 4.5, "barre latérale haut")
                check(p.sidebarText, p.sidebarBottom, 4.5, "barre latérale bas")
                check(p.sidebarSecondaryText, p.sidebarBottom, 3, "soldes barre latérale")
                check(p.sidebarSecondaryText, p.sidebarTop, 3, "soldes barre latérale haut")
                check(p.sidebarNegative, p.sidebarTop, 3, "solde négatif barre latérale haut")
                check(p.sidebarNegative, p.sidebarBottom, 3, "solde négatif barre latérale bas")
                check(p.sidebarSelectionText, p.sidebarSelection, 4.5, "sélection barre latérale")
                check(p.buttonText, p.buttonBottom, 4.5, "bouton")
                check(p.prominentText, p.prominentBottom, 4.5, "bouton principal")
                check(p.prominentText, p.prominentTop, 3, "bouton principal (haut du dégradé)")
                check(p.buttonText, p.buttonTop, 4.5, "bouton (haut du dégradé)")
                check(p.statusText, p.statusBackground, 4.5, "barre d'état")
                check(p.debit, p.paper, 3, "débit / papier")
                check(p.debit, p.paperAlt, 3, "débit / ligne alternée")
                check(p.credit, p.paper, 3, "crédit / papier")
                check(p.credit, p.paperAlt, 3, "crédit / ligne alternée")
                // Sélection du registre et pastilles : texte blanc sur l'accent (anciens thèmes sombres tolérés).
                if !(dark && (id == .ledger || id == .aqua)) { check(0xFFFFFF, p.accent, 3, "texte blanc / accent") }
                check(p.accent, p.paper, dark ? 2.5 : 1.5, "accent visible sur le papier")
            }
        }
    }

    func testThemesAreDistinct() {
        let all = ThemeID.allCases.flatMap { [$0.palette(dark: false), $0.palette(dark: true)] }
        for i in all.indices { for j in all.indices where j > i { XCTAssertNotEqual(all[i], all[j], "palettes \(i) et \(j) identiques") } }
        XCTAssertEqual(ThemeID.allCases.count, 17)
        XCTAssertEqual(ThemeID.foret.family, .ledger)
        XCTAssertTrue(ThemeID.bordeaux.style.paperMargin)
        XCTAssertEqual(ThemeID.listing.style.titleDesign, .monospaced)
        XCTAssertNotEqual(ThemeID.ledger.palette(dark: false).paper, ThemeID.ledger.palette(dark: true).paper)
        XCTAssertTrue(ThemeID.ledger.style.paperMargin)
        XCTAssertFalse(ThemeID.modern.style.relief)
    }

    func testIsDark() {
        XCTAssertTrue(ResolvedTheme.make(.ledger, dark: true).isDark)
        XCTAssertFalse(ResolvedTheme.make(.aqua, dark: false).isDark)
    }
}
