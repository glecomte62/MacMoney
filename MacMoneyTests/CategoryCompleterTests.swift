import AppKit
import XCTest
@testable import MacMoney

final class CategoryCompleterTests: XCTestCase {
    let paths = ["Alimentation", "Alimentation › Restaurant", "Maison", "Maison › Énergie", "Loisirs › Cinéma", "Santé"]

    func testPrefixOfLastLevelComesFirst() {
        XCTAssertEqual(CategoryCompleter.suggestions("alim", paths: paths), ["Alimentation", "Alimentation › Restaurant"])
        XCTAssertEqual(CategoryCompleter.suggestions("rest", paths: paths), ["Alimentation › Restaurant"])
    }

    func testAccentsCaseAndSeveralWords() {
        XCTAssertEqual(CategoryCompleter.suggestions("ENER", paths: paths), ["Maison › Énergie"])
        XCTAssertEqual(CategoryCompleter.suggestions("maison ener", paths: paths), ["Maison › Énergie"])
        XCTAssertEqual(CategoryCompleter.suggestions("cine", paths: paths), ["Loisirs › Cinéma"])
        XCTAssertEqual(CategoryCompleter.suggestions("sante", paths: paths), [])   // déjà saisie exactement
    }

    func testEmptyAndUnknown() {
        XCTAssertEqual(CategoryCompleter.suggestions("", paths: paths), [])
        XCTAssertEqual(CategoryCompleter.suggestions("zzz", paths: paths), [])
        XCTAssertEqual(CategoryCompleter.suggestions("a", paths: paths, limit: 2).count, 2)
    }

    func testTransferAccounts() {
        let accounts = ["Épargne fictive", "Courant fictif", "Livret fictif"]
        XCTAssertEqual(CategoryCompleter.transferSuggestions("[epa", accounts: accounts), ["[Épargne fictive]"])
        XCTAssertEqual(CategoryCompleter.transferSuggestions("[", accounts: accounts), ["[Courant fictif]", "[Épargne fictive]", "[Livret fictif]"])
        XCTAssertEqual(CategoryCompleter.transferSuggestions("[Courant fictif]", accounts: accounts), [])
        XCTAssertEqual(CategoryCompleter.transferSuggestions("cou", accounts: accounts), [])
    }

    @MainActor
    func testMenuIconKeepsCategoryColor() {
        let colored = CategoryMenuLabel.image(symbol: "cart.fill", colorHex: 0xC0392B)
        XCTAssertNotNil(colored)
        XCTAssertEqual(colored?.isTemplate, false, "une image « modèle » serait affichée en noir dans le menu")
        XCTAssertEqual(CategoryMenuLabel.image(symbol: "cart.fill", colorHex: nil)?.isTemplate, true)
        XCTAssertNil(CategoryMenuLabel.image(symbol: "symbole.inexistant", colorHex: nil))
    }
}
