# Mac Money 2026 — Plan 3 : catégories et icônes — Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal :** chaque catégorie a une icône (déduite de son nom ou choisie) et une couleur facultative, visibles dans le registre, le champ catégorie et les ventilations ; un écran **Catégories** permet de créer, renommer, déplacer (glisser-déposer), habiller et supprimer les catégories (avec catégorie de remplacement).

**Architecture :** logique pure et testée dans `Logic/` (`CategoryIcons` : mots-clés français → symbole SF ; `SymbolCatalog` : ~200 symboles avec termes de recherche ; `CategoryTree` : arbre aplati pour l'affichage) ; opérations sur les données dans `Services/CategoryStore.swift` (créer, renommer, déplacer, compter, supprimer avec remplacement, jeton de glisser-déposer) ; deux propriétés facultatives sur `Category` (migration légère automatique) ; vues dans `Views/Categories/`.

**Tech Stack :** Swift 5, SwiftUI, SwiftData, AppKit (`NSImage(systemSymbolName:)` dans les tests), XCTest, XcodeGen. macOS 27, Xcode 27.2.

**Spec :** `docs/superpowers/specs/2026-12-12-macmoney-credits-categories-billets-design.md`, partie B.

**Choix précisés par rapport à la spec :**
- Correspondance par nom : le premier mot-clé **de la table** présent dans le nom gagne ; la table va du plus précis au plus général (« Frais de carburant » → carburant ; « Assurance voiture » → assurance). Pluriels : un `s` ou `x` final est retiré des mots de plus de trois lettres, des deux côtés.
- La couleur s'hérite du parent comme l'icône ; sans couleur, l'icône prend la couleur secondaire du thème.
- Supprimer une catégorie : ses opérations passent à la catégorie de remplacement (ou restent sans catégorie), les bénéficiaires qui la mémorisaient aussi ; **ses sous-catégories remontent d'un niveau** (rien n'est perdu). Une sauvegarde « avant-suppression-categorie » est faite d'abord ; l'historique d'annulation est vidé après.

---

## Règles constantes (à respecter à chaque tâche)

- Dépôt (chemin iCloud, toujours entre guillemets) : `"/Users/guillaumelecomte/Library/Mobile Documents/com~apple~CloudDocs/Documents/XCODE/COMPTES95"`, branche `plan1-socle`.
- Tests : `scripts/test.sh` (XcodeGen + `xcodebuild test -quiet`, affiche `TESTS OK`) ; une classe : `scripts/test.sh -only-testing:MacMoneyTests/NomDeLaClasse`. Délai Bash 600000 ms. En cas d'échec sans message, lire le `.xcresult` le plus récent de `~/Library/Developer/Xcode/DerivedData/MacMoney-cli/Logs/Test/` avec `xcrun xcresulttool get test-results tests --path …`.
- TDD : test d'abord, le voir échouer, coder, le voir passer, puis la suite complète.
- Données de test **toujours fictives**. Ne jamais lire, ouvrir ni écrire sous `Documents/COMPTES` (données réelles).
- Commits en français, terminés par `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>`. Jamais de push.
- Les espaces avant « € » et « % » produites par l'app sont insécables (`Money.nbsp`).
- Si le compilateur dit « unable to type-check this expression in reasonable time » sur une chaîne de modificateurs, découper en fonctions (`reactions(_:)`, `dialogs(_:)` comme dans `AccountDetailView`) et regarder l'erreur réelle qui apparaît ensuite.

## Fichiers

| Fichier | Rôle |
|---|---|
| `MacMoney/Logic/CategoryIcons.swift` (créé) | mots-clés → symbole, découpage en mots, symbole neutre |
| `MacMoney/Logic/SymbolCatalog.swift` (créé) | ~200 symboles proposés, termes français, recherche |
| `MacMoney/Logic/CategoryTree.swift` (créé) | arbre aplati (profondeur, enfants, repli) |
| `MacMoney/Logic/CategoryPath.swift` (modifié) | `normalizedKey` : chemin saisi ↔ chemin d'une catégorie |
| `MacMoney/Models/Models.swift` (modifié) | `Category.symbolName`, `Category.colorHex`, `displaySymbol`, `displayColorHex` |
| `MacMoney/Services/CategoryStore.swift` (créé) | créer, renommer, déplacer, compter, supprimer, jetons |
| `MacMoney/Logic/RegisterModel.swift` (modifié) | icône de la colonne Catégorie |
| `MacMoney/Views/Categories/CategoryIconView.swift` (créé) | pastille d'icône |
| `MacMoney/Views/Categories/CategoriesView.swift` (créé) | écran Catégories |
| `MacMoney/Views/Categories/CategoryEditorSheet.swift` (créé) | nom, icône, couleur |
| `MacMoney/Views/Categories/CategoryDeleteSheet.swift` (créé) | suppression avec remplacement |
| `MacMoney/Views/Register/RegisterTable.swift`, `EntryFields.swift`, `SplitEditorSheet.swift` (modifiés) | icônes |
| `MacMoney/Views/MainWindow.swift` (modifié) | destination `.categories` |
| Tests | `CategoryIconsTests`, `SymbolCatalogTests`, `CategoryAppearanceTests`, `CategoryStoreTests`, `CategoryTreeTests`, `CategoryPathTests` (ajout), `RegisterModelTests` (ajout), `ScreenSmokeTests` (ajouts) |

---

### Task 1 : Icône déduite du nom

**Files :**
- Create : `MacMoney/Logic/CategoryIcons.swift`
- Test : `MacMoneyTests/CategoryIconsTests.swift`

- [ ] **Step 1 : écrire les tests**

`MacMoneyTests/CategoryIconsTests.swift` :

```swift
import AppKit
import XCTest
@testable import MacMoney

final class CategoryIconsTests: XCTestCase {
    func testCommonNames() {
        XCTAssertEqual(CategoryIcons.symbol(forName: "Alimentation"), "cart.fill")
        XCTAssertEqual(CategoryIcons.symbol(forName: "Électricité"), "bolt.fill")
        XCTAssertEqual(CategoryIcons.symbol(forName: "Impôts"), "building.columns.fill")
        XCTAssertEqual(CategoryIcons.symbol(forName: "ULM"), "airplane")
        XCTAssertEqual(CategoryIcons.symbol(forName: "Salaire"), "banknote.fill")
        XCTAssertEqual(CategoryIcons.symbol(forName: "Divers"), "square.grid.2x2.fill")
    }

    func testAccentsAndCaseAreIgnored() {
        XCTAssertEqual(CategoryIcons.symbol(forName: "SUPERMARCHÉ"), "cart.fill")
        XCTAssertEqual(CategoryIcons.symbol(forName: "electricite"), "bolt.fill")
        XCTAssertEqual(CategoryIcons.symbol(forName: "Péage"), "road.lanes")
    }

    func testPluralsMatch() {
        XCTAssertEqual(CategoryIcons.symbol(forName: "Restaurants"), "fork.knife")
        XCTAssertEqual(CategoryIcons.symbol(forName: "Cadeaux"), "gift.fill")
        XCTAssertEqual(CategoryIcons.symbol(forName: "Travaux"), "hammer.fill")
    }

    func testWholeWordsOnly() {
        XCTAssertNil(CategoryIcons.symbol(forName: "Gazette"))     // pas « gaz »
        XCTAssertNil(CategoryIcons.symbol(forName: "Barbecue"))    // pas « bar »
        XCTAssertNil(CategoryIcons.symbol(forName: "Xyzzy"))
        XCTAssertNil(CategoryIcons.symbol(forName: ""))
    }

    func testTableOrderDecides() {
        XCTAssertEqual(CategoryIcons.symbol(forName: "Frais de carburant"), "fuelpump.fill")
        XCTAssertEqual(CategoryIcons.symbol(forName: "Frais bancaires"), "building.columns")
        XCTAssertEqual(CategoryIcons.symbol(forName: "Assurance voiture"), "shield.lefthalf.filled")
        XCTAssertEqual(CategoryIcons.symbol(forName: "Voiture : entretien"), "wrench.and.screwdriver.fill")
    }

    func testWords() {
        XCTAssertEqual(CategoryIcons.words("Frais d'Électricité"), ["frai", "d", "electricite"])
        XCTAssertEqual(CategoryIcons.words("Bus"), ["bus"])
    }

    func testEverySymbolExists() {
        XCTAssertGreaterThanOrEqual(CategoryIcons.keywords.count, 100)
        for (keyword, symbol) in CategoryIcons.keywords {
            XCTAssertNotNil(NSImage(systemSymbolName: symbol, accessibilityDescription: nil), "\(keyword) → \(symbol)")
        }
        XCTAssertNotNil(NSImage(systemSymbolName: CategoryIcons.neutral, accessibilityDescription: nil))
    }
}
```

- [ ] **Step 2 : vérifier l'échec**

Run : `scripts/test.sh -only-testing:MacMoneyTests/CategoryIconsTests`
Expected : échec de compilation (`cannot find 'CategoryIcons' in scope`).

- [ ] **Step 3 : implémenter**

`MacMoney/Logic/CategoryIcons.swift` :

```swift
import Foundation

/// Icône d'une catégorie déduite de son nom (mots-clés français, mot entier, sans accents ni casse).
enum CategoryIcons {
    /// Étiquette neutre quand rien ne correspond (ni nom, ni parent).
    static let neutral = "tag.fill"

    /// Mot-clé (ou expression de plusieurs mots) → symbole SF. L'ordre est la priorité : le premier mot-clé
    /// présent dans le nom gagne. Du plus précis au plus général.
    static let keywords: [(String, String)] = [
        // Revenus, épargne
        ("salaire", "banknote.fill"), ("paie", "banknote.fill"), ("pension", "banknote.fill"),
        ("retraite", "banknote.fill"), ("allocation", "banknote.fill"), ("prime", "star.fill"),
        ("revenu", "arrow.down.circle.fill"), ("remboursement", "arrow.uturn.backward.circle.fill"),
        ("dividende", "chart.line.uptrend.xyaxis"), ("interet", "percent"), ("agios", "percent"),
        ("epargne", "chart.line.uptrend.xyaxis"), ("placement", "chart.line.uptrend.xyaxis"),
        ("bourse", "chart.line.uptrend.xyaxis"),
        // Impôts
        ("impot", "building.columns.fill"), ("taxe", "building.columns.fill"), ("csg", "building.columns.fill"),
        ("amende", "exclamationmark.triangle.fill"),
        // Alimentation
        ("supermarche", "cart.fill"), ("course", "cart.fill"), ("alimentation", "cart.fill"),
        ("nourriture", "cart.fill"), ("epicerie", "basket.fill"), ("boulangerie", "basket.fill"),
        ("marche", "basket.fill"), ("restaurant", "fork.knife"), ("resto", "fork.knife"),
        ("cantine", "fork.knife"), ("repas", "fork.knife"), ("cafe", "cup.and.saucer.fill"),
        ("bar", "wineglass.fill"), ("vin", "wineglass.fill"), ("fast food", "takeoutbag.and.cup.and.straw.fill"),
        ("livraison", "takeoutbag.and.cup.and.straw.fill"),
        // Transports
        ("carburant", "fuelpump.fill"), ("essence", "fuelpump.fill"), ("gasoil", "fuelpump.fill"),
        ("gazole", "fuelpump.fill"), ("diesel", "fuelpump.fill"), ("recharge", "ev.charger.fill"),
        ("peage", "road.lanes"), ("autoroute", "road.lanes"), ("parking", "parkingsign.circle.fill"),
        ("stationnement", "parkingsign.circle.fill"), ("train", "tram.fill"), ("sncf", "tram.fill"),
        ("metro", "tram.fill"), ("tram", "tram.fill"), ("bus", "bus.fill"), ("taxi", "car.fill"),
        ("velo", "bicycle"), ("ulm", "airplane"), ("aviation", "airplane"), ("avion", "airplane"),
        ("aeroclub", "airplane"), ("vol", "airplane.departure"), ("bateau", "sailboat.fill"),
        ("ferry", "ferry.fill"), ("entretien", "wrench.and.screwdriver.fill"),
        ("reparation", "wrench.and.screwdriver.fill"), ("garage", "wrench.and.screwdriver.fill"),
        ("pneu", "tirepressure"), ("controle technique", "checkmark.seal.fill"),
        // Logement, énergie, communications
        ("loyer", "key.fill"), ("electricite", "bolt.fill"), ("edf", "bolt.fill"), ("gaz", "flame.fill"),
        ("fioul", "flame.fill"), ("chauffage", "heater.vertical.fill"), ("eau", "drop.fill"),
        ("internet", "wifi"), ("telephone", "phone.fill"), ("mobile", "iphone"), ("portable", "iphone"),
        ("streaming", "play.rectangle.fill"), ("abonnement", "repeat.circle.fill"),
        // Santé, soins
        ("pharmacie", "pills.fill"), ("medicament", "pills.fill"), ("medecin", "stethoscope"),
        ("docteur", "stethoscope"), ("dentiste", "cross.case.fill"), ("hopital", "cross.fill"),
        ("mutuelle", "cross.case.fill"), ("opticien", "eyeglasses"), ("lunette", "eyeglasses"),
        ("kine", "bandage.fill"), ("sante", "cross.case.fill"), ("coiffeur", "scissors"),
        ("beaute", "sparkles"), ("hygiene", "shower.fill"),
        // Banque
        ("frais bancaire", "building.columns"), ("cotisation", "creditcard.fill"), ("carte", "creditcard.fill"),
        ("retrait", "banknote"), ("espece", "banknote"), ("virement", "arrow.left.arrow.right"),
        ("pret", "building.columns"), ("credit", "building.columns"), ("banque", "building.columns"),
        // Loisirs
        ("cinema", "film.fill"), ("film", "film.fill"), ("musique", "music.note"), ("concert", "music.note"),
        ("spectacle", "theatermasks.fill"), ("theatre", "theatermasks.fill"), ("livre", "book.fill"),
        ("librairie", "books.vertical.fill"), ("journal", "newspaper.fill"), ("presse", "newspaper.fill"),
        ("magazine", "magazine.fill"), ("jeu", "gamecontroller.fill"), ("fitness", "dumbbell.fill"),
        ("musculation", "dumbbell.fill"), ("piscine", "figure.pool.swim"), ("tennis", "tennis.racket"),
        ("golf", "figure.golf"), ("ski", "figure.skiing.downhill"), ("randonnee", "figure.hiking"),
        ("sport", "sportscourt.fill"), ("photo", "camera.fill"), ("sortie", "ticket.fill"),
        ("billet", "ticket.fill"), ("loisir", "gamecontroller.fill"),
        // Voyages
        ("hotel", "bed.double.fill"), ("hebergement", "bed.double.fill"), ("camping", "tent.fill"),
        ("voyage", "suitcase.fill"), ("sejour", "suitcase.fill"), ("vacance", "beach.umbrella.fill"),
        // Achats, maison
        ("vetement", "tshirt.fill"), ("habillement", "tshirt.fill"), ("chaussure", "shoe.fill"),
        ("bijou", "sparkles"), ("cadeau", "gift.fill"), ("don", "heart.fill"), ("association", "heart.fill"),
        ("informatique", "desktopcomputer"), ("ordinateur", "laptopcomputer"),
        ("electromenager", "washer.fill"), ("meuble", "sofa.fill"), ("ameublement", "sofa.fill"),
        ("decoration", "lamp.desk.fill"), ("bricolage", "hammer.fill"), ("travaux", "hammer.fill"),
        ("jardin", "leaf.fill"), ("jardinage", "leaf.fill"),
        // Famille
        ("bebe", "stroller.fill"), ("creche", "stroller.fill"), ("enfant", "figure.and.child.holdinghands"),
        ("garde", "figure.and.child.holdinghands"), ("ecole", "graduationcap.fill"),
        ("scolarite", "graduationcap.fill"), ("etude", "graduationcap.fill"), ("formation", "graduationcap.fill"),
        ("jouet", "teddybear.fill"), ("veterinaire", "pawprint.fill"), ("chien", "dog.fill"),
        ("chat", "cat.fill"), ("animal", "pawprint.fill"), ("animaux", "pawprint.fill"),
        // Travail, administratif
        ("travail", "briefcase.fill"), ("professionnel", "briefcase.fill"), ("bureau", "briefcase.fill"),
        ("poste", "envelope.fill"), ("courrier", "envelope.fill"), ("administratif", "doc.text.fill"),
        ("avocat", "scalemass.fill"), ("notaire", "signature"),
        // Mots généraux (en dernier)
        ("assurance", "shield.lefthalf.filled"), ("frais", "creditcard.fill"), ("voiture", "car.fill"),
        ("auto", "car.fill"), ("vehicule", "car.fill"), ("transport", "bus.fill"),
        ("logement", "house.fill"), ("habitation", "house.fill"), ("maison", "house.fill"),
        ("menage", "house.fill"), ("divers", "square.grid.2x2.fill"), ("autre", "square.grid.2x2.fill"),
    ]

    private static let table: [([String], String)] = keywords.map { (words($0.0), $0.1) }

    /// Mots sans accents ni majuscules ; `s` / `x` final retiré au-delà de trois lettres.
    static func words(_ text: String) -> [String] {
        CategoryPath.key(text).lowercased()
            .split(whereSeparator: { !$0.isLetter && !$0.isNumber })
            .map { stem(String($0)) }
    }

    static func stem(_ word: String) -> String {
        word.count > 3 && (word.hasSuffix("s") || word.hasSuffix("x")) ? String(word.dropLast()) : word
    }

    /// Symbole du premier mot-clé de la table présent (mots consécutifs) dans le nom ; nil sinon.
    static func symbol(forName name: String) -> String? {
        let ws = words(name)
        guard !ws.isEmpty else { return nil }
        for (phrase, symbol) in table where contains(ws, phrase) { return symbol }
        return nil
    }

    private static func contains(_ ws: [String], _ phrase: [String]) -> Bool {
        guard !phrase.isEmpty, phrase.count <= ws.count else { return false }
        for start in 0...(ws.count - phrase.count) where Array(ws[start..<start + phrase.count]) == phrase { return true }
        return false
    }
}
```

- [ ] **Step 4 : vérifier le succès**

Run : `scripts/test.sh -only-testing:MacMoneyTests/CategoryIconsTests` → `TESTS OK`, puis `scripts/test.sh` → `TESTS OK`.

- [ ] **Step 5 : commit**

```bash
git add MacMoney/Logic/CategoryIcons.swift MacMoneyTests/CategoryIconsTests.swift
git commit -m "Catégories : icône déduite du nom (mots-clés français, mot entier, sans accents)

Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>"
```

---

### Task 2 : Icône et couleur sur le modèle `Category`

**Files :**
- Modify : `MacMoney/Models/Models.swift` (classe `Category`)
- Test : `MacMoneyTests/CategoryAppearanceTests.swift`

- [ ] **Step 1 : écrire les tests**

`MacMoneyTests/CategoryAppearanceTests.swift` :

```swift
import SwiftData
import XCTest
@testable import MacMoney

@MainActor
final class CategoryAppearanceTests: XCTestCase {
    var ctx: ModelContext!

    override func setUp() async throws {
        let container = try ModelContainer(for: Schema(SchemaModels.all),
                                           configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        ctx = ModelContext(container)
    }

    func testNameGivesTheSymbol() {
        let c = MacMoney.Category(name: "Carburant"); ctx.insert(c)
        XCTAssertEqual(c.displaySymbol, "fuelpump.fill")
        XCTAssertTrue(c.isSymbolAutomatic)
    }

    func testUserChoiceWins() {
        let c = MacMoney.Category(name: "Carburant"); ctx.insert(c)
        c.symbolName = "car.fill"
        XCTAssertEqual(c.displaySymbol, "car.fill")
        XCTAssertFalse(c.isSymbolAutomatic)
    }

    func testInheritsFromParent() {
        let parent = MacMoney.Category(name: "Maison"); ctx.insert(parent)
        let child = MacMoney.Category(name: "Xyzzy", parent: parent); ctx.insert(child)
        XCTAssertEqual(child.displaySymbol, "house.fill")
        parent.symbolName = "building.fill"
        XCTAssertEqual(child.displaySymbol, "building.fill")
    }

    func testNeutralWhenNothingMatches() {
        let c = MacMoney.Category(name: "Xyzzy"); ctx.insert(c)
        XCTAssertEqual(c.displaySymbol, CategoryIcons.neutral)
    }

    func testColorIsInherited() {
        let parent = MacMoney.Category(name: "Maison"); ctx.insert(parent)
        let child = MacMoney.Category(name: "Énergie", parent: parent); ctx.insert(child)
        XCTAssertNil(child.displayColorHex)
        parent.colorHex = "27AE60"
        XCTAssertEqual(child.displayColorHex, 0x27AE60)
        child.colorHex = "C0392B"
        XCTAssertEqual(child.displayColorHex, 0xC0392B)
        child.colorHex = "pas une couleur"
        XCTAssertEqual(child.displayColorHex, 0x27AE60)
    }

    func testStored() throws {
        let c = MacMoney.Category(name: "Fictive"); ctx.insert(c)
        c.symbolName = "star.fill"
        c.colorHex = "2E86DE"
        try ctx.save()
        let fetched = try XCTUnwrap(try ctx.fetch(FetchDescriptor<MacMoney.Category>()).first)
        XCTAssertEqual(fetched.symbolName, "star.fill")
        XCTAssertEqual(fetched.colorHex, "2E86DE")
    }
}
```

- [ ] **Step 2 : vérifier l'échec**

Run : `scripts/test.sh -only-testing:MacMoneyTests/CategoryAppearanceTests` → échec de compilation (`value of type 'Category' has no member 'displaySymbol'`).

- [ ] **Step 3 : implémenter**

Dans `MacMoney/Models/Models.swift`, classe `Category`, sous `var sourceID: String?` :

```swift
    /// Symbole SF choisi ; nil = déduit du nom (voir `displaySymbol`).
    var symbolName: String?
    /// Couleur « RRGGBB » choisie ; nil = celle du parent, sinon couleur secondaire du thème.
    var colorHex: String?
```

et, sous la propriété `path` :

```swift
    /// Choix de l'utilisateur, sinon déduite du nom ; sinon même règle sur le parent ; sinon étiquette neutre.
    var displaySymbol: String {
        var current: Category? = self
        var guardCount = 0
        while let c = current, guardCount < 20 {
            if let s = c.symbolName ?? CategoryIcons.symbol(forName: c.name) { return s }
            current = c.parent
            guardCount += 1
        }
        return CategoryIcons.neutral
    }

    var isSymbolAutomatic: Bool { symbolName == nil }

    /// Couleur choisie (valide) de la catégorie ou du plus proche parent ; nil sinon.
    var displayColorHex: UInt32? {
        var current: Category? = self
        var guardCount = 0
        while let c = current, guardCount < 20 {
            if let hex = c.colorHex.flatMap(Hex.parse) { return hex }
            current = c.parent
            guardCount += 1
        }
        return nil
    }
```

(Deux propriétés facultatives ajoutées : migration légère automatique de SwiftData.)

- [ ] **Step 4 : vérifier le succès**

Run : `scripts/test.sh -only-testing:MacMoneyTests/CategoryAppearanceTests` → `TESTS OK`, puis `scripts/test.sh` → `TESTS OK`.

- [ ] **Step 5 : commit**

```bash
git add MacMoney/Models/Models.swift MacMoneyTests/CategoryAppearanceTests.swift
git commit -m "Catégories : icône et couleur facultatives, héritées du parent

Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>"
```

---

### Task 3 : Catalogue de symboles

**Files :**
- Create : `MacMoney/Logic/SymbolCatalog.swift`
- Test : `MacMoneyTests/SymbolCatalogTests.swift`

- [ ] **Step 1 : écrire les tests**

`MacMoneyTests/SymbolCatalogTests.swift` :

```swift
import AppKit
import XCTest
@testable import MacMoney

final class SymbolCatalogTests: XCTestCase {
    func testEverySymbolExistsOnce() {
        let symbols = SymbolCatalog.entries.map(\.symbol)
        XCTAssertGreaterThanOrEqual(symbols.count, 180)
        XCTAssertEqual(Set(symbols).count, symbols.count, "doublons")
        for s in symbols { XCTAssertNotNil(NSImage(systemSymbolName: s, accessibilityDescription: nil), s) }
    }

    func testKeywordSymbolsAreOffered() {
        let offered = Set(SymbolCatalog.entries.map(\.symbol))
        for (_, s) in CategoryIcons.keywords { XCTAssertTrue(offered.contains(s), s) }
        XCTAssertTrue(offered.contains(CategoryIcons.neutral))
    }

    func testEmptySearchGivesAll() {
        XCTAssertEqual(SymbolCatalog.search(""), SymbolCatalog.entries.map(\.symbol))
        XCTAssertEqual(SymbolCatalog.search("   "), SymbolCatalog.entries.map(\.symbol))
    }

    func testSearchInFrench() {
        XCTAssertTrue(SymbolCatalog.search("voiture").contains("car.fill"))
        XCTAssertTrue(SymbolCatalog.search("ÉNERGIE").contains("bolt.fill"))
        XCTAssertTrue(SymbolCatalog.search("avion").contains("airplane"))
        XCTAssertTrue(SymbolCatalog.search("fuelpump").contains("fuelpump.fill"))   // nom du symbole
        XCTAssertTrue(SymbolCatalog.search("xyzzy").isEmpty)
    }

    func testAllWordsMustMatch() {
        let r = SymbolCatalog.search("chien animal")
        XCTAssertTrue(r.contains("dog.fill"))
        XCTAssertFalse(r.contains("cat.fill"))
    }
}
```

- [ ] **Step 2 : vérifier l'échec**

Run : `scripts/test.sh -only-testing:MacMoneyTests/SymbolCatalogTests` → échec de compilation.

- [ ] **Step 3 : implémenter**

`MacMoney/Logic/SymbolCatalog.swift` :

```swift
import Foundation

/// Symboles proposés pour une catégorie, avec des termes de recherche en français.
enum SymbolCatalog {
    struct Entry: Equatable {
        var symbol: String
        var terms: String
    }

    static let entries: [Entry] = [
        // Argent, banque
        .init(symbol: "banknote.fill", terms: "billet argent salaire paie revenu"),
        .init(symbol: "banknote", terms: "billet especes retrait liquide"),
        .init(symbol: "eurosign.circle.fill", terms: "euro argent monnaie"),
        .init(symbol: "dollarsign.circle.fill", terms: "dollar argent monnaie"),
        .init(symbol: "creditcard.fill", terms: "carte bancaire paiement frais cotisation"),
        .init(symbol: "building.columns.fill", terms: "impot taxe etat administration tresor"),
        .init(symbol: "building.columns", terms: "banque credit pret frais bancaires"),
        .init(symbol: "percent", terms: "pourcentage interet agios taux"),
        .init(symbol: "chart.line.uptrend.xyaxis", terms: "epargne placement bourse dividende hausse"),
        .init(symbol: "chart.pie.fill", terms: "graphique repartition budget"),
        .init(symbol: "chart.bar.fill", terms: "graphique barres statistiques"),
        .init(symbol: "arrow.down.circle.fill", terms: "revenu entree recette"),
        .init(symbol: "arrow.up.circle.fill", terms: "depense sortie"),
        .init(symbol: "arrow.uturn.backward.circle.fill", terms: "remboursement retour avoir"),
        .init(symbol: "arrow.left.arrow.right", terms: "virement transfert echange"),
        .init(symbol: "star.fill", terms: "prime etoile favori bonus"),
        .init(symbol: "scalemass.fill", terms: "justice avocat balance juridique"),
        .init(symbol: "signature", terms: "notaire signature contrat acte"),
        .init(symbol: "doc.text.fill", terms: "document administratif papier"),
        .init(symbol: "doc.richtext.fill", terms: "document facture"),
        .init(symbol: "checkmark.seal.fill", terms: "controle certificat garantie"),
        .init(symbol: "exclamationmark.triangle.fill", terms: "amende alerte penalite"),
        // Alimentation
        .init(symbol: "cart.fill", terms: "courses supermarche alimentation caddie"),
        .init(symbol: "cart.badge.plus", terms: "courses achat ajout"),
        .init(symbol: "basket.fill", terms: "panier epicerie marche boulangerie"),
        .init(symbol: "bag.fill", terms: "sac achats shopping"),
        .init(symbol: "handbag.fill", terms: "sac a main maroquinerie"),
        .init(symbol: "storefront.fill", terms: "magasin boutique commerce"),
        .init(symbol: "fork.knife", terms: "restaurant repas cantine manger"),
        .init(symbol: "cup.and.saucer.fill", terms: "cafe the boisson"),
        .init(symbol: "takeoutbag.and.cup.and.straw.fill", terms: "fast food livraison emporter"),
        .init(symbol: "wineglass.fill", terms: "vin bar alcool apero"),
        .init(symbol: "birthday.cake.fill", terms: "gateau anniversaire patisserie"),
        .init(symbol: "carrot.fill", terms: "legume primeur bio"),
        .init(symbol: "fish.fill", terms: "poisson poissonnerie peche"),
        .init(symbol: "refrigerator.fill", terms: "refrigerateur frigo electromenager"),
        .init(symbol: "oven.fill", terms: "four cuisine electromenager"),
        // Transports
        .init(symbol: "car.fill", terms: "voiture auto vehicule taxi"),
        .init(symbol: "car.2.fill", terms: "voitures covoiturage location"),
        .init(symbol: "fuelpump.fill", terms: "carburant essence gasoil diesel station"),
        .init(symbol: "fuelpump.circle.fill", terms: "carburant station service"),
        .init(symbol: "ev.charger.fill", terms: "recharge electrique borne"),
        .init(symbol: "road.lanes", terms: "peage autoroute route"),
        .init(symbol: "parkingsign.circle.fill", terms: "parking stationnement"),
        .init(symbol: "wrench.and.screwdriver.fill", terms: "entretien reparation garage outils"),
        .init(symbol: "tirepressure", terms: "pneu pneumatique"),
        .init(symbol: "steeringwheel", terms: "volant conduite permis"),
        .init(symbol: "engine.combustion.fill", terms: "moteur mecanique"),
        .init(symbol: "tram.fill", terms: "train tram metro sncf"),
        .init(symbol: "train.side.front.car", terms: "train tgv voyage"),
        .init(symbol: "bus.fill", terms: "bus car transport"),
        .init(symbol: "bicycle", terms: "velo cyclisme"),
        .init(symbol: "airplane", terms: "avion ulm aviation aeroclub"),
        .init(symbol: "airplane.departure", terms: "vol decollage aeroport"),
        .init(symbol: "sailboat.fill", terms: "bateau voile port"),
        .init(symbol: "ferry.fill", terms: "ferry traversee bateau"),
        .init(symbol: "truck.box.fill", terms: "camion livraison"),
        .init(symbol: "box.truck.fill", terms: "demenagement camion"),
        .init(symbol: "shippingbox.fill", terms: "colis envoi carton"),
        // Logement, énergie
        .init(symbol: "house.fill", terms: "maison logement habitation menage"),
        .init(symbol: "house.lodge.fill", terms: "chalet gite location vacances"),
        .init(symbol: "building.fill", terms: "immeuble appartement copropriete syndic"),
        .init(symbol: "building.2.fill", terms: "immeubles ville entreprise"),
        .init(symbol: "key.fill", terms: "cle loyer location"),
        .init(symbol: "lock.fill", terms: "cadenas securite"),
        .init(symbol: "bolt.fill", terms: "electricite energie edf courant"),
        .init(symbol: "flame.fill", terms: "gaz fioul feu chauffage"),
        .init(symbol: "heater.vertical.fill", terms: "chauffage radiateur"),
        .init(symbol: "fan.fill", terms: "ventilateur"),
        .init(symbol: "air.conditioner.horizontal.fill", terms: "climatisation clim"),
        .init(symbol: "drop.fill", terms: "eau goutte"),
        .init(symbol: "spigot.fill", terms: "robinet eau plomberie"),
        .init(symbol: "lightbulb.fill", terms: "ampoule eclairage idee"),
        .init(symbol: "shower.fill", terms: "douche hygiene salle de bain"),
        .init(symbol: "bathtub.fill", terms: "baignoire salle de bain"),
        .init(symbol: "toilet.fill", terms: "toilettes sanitaires"),
        .init(symbol: "washer.fill", terms: "lave linge electromenager"),
        .init(symbol: "sofa.fill", terms: "canape meuble ameublement salon"),
        .init(symbol: "bed.double.fill", terms: "lit hotel hebergement chambre"),
        .init(symbol: "chair.lounge.fill", terms: "fauteuil detente jardin"),
        .init(symbol: "lamp.desk.fill", terms: "lampe decoration bureau"),
        .init(symbol: "hammer.fill", terms: "bricolage travaux marteau"),
        .init(symbol: "paintbrush.fill", terms: "peinture pinceau decoration"),
        .init(symbol: "leaf.fill", terms: "jardin jardinage plante nature"),
        .init(symbol: "tree.fill", terms: "arbre jardin foret"),
        .init(symbol: "trash.fill", terms: "poubelle ordures dechets"),
        // Communications, numérique
        .init(symbol: "wifi", terms: "internet box wifi"),
        .init(symbol: "phone.fill", terms: "telephone fixe appel"),
        .init(symbol: "iphone", terms: "mobile portable smartphone forfait"),
        .init(symbol: "antenna.radiowaves.left.and.right", terms: "antenne radio forfait reseau"),
        .init(symbol: "envelope.fill", terms: "courrier poste lettre timbre"),
        .init(symbol: "repeat.circle.fill", terms: "abonnement recurrent mensuel"),
        .init(symbol: "play.rectangle.fill", terms: "streaming video abonnement"),
        .init(symbol: "tv.fill", terms: "television tele"),
        .init(symbol: "desktopcomputer", terms: "informatique ordinateur"),
        .init(symbol: "laptopcomputer", terms: "ordinateur portable informatique"),
        .init(symbol: "printer.fill", terms: "imprimante encre"),
        .init(symbol: "headphones", terms: "casque audio musique"),
        .init(symbol: "externaldrive.fill", terms: "disque stockage sauvegarde"),
        .init(symbol: "server.rack", terms: "serveur hebergement web"),
        .init(symbol: "icloud.fill", terms: "cloud stockage en ligne"),
        .init(symbol: "app.badge.fill", terms: "application logiciel"),
        .init(symbol: "cable.connector", terms: "cable accessoire"),
        // Santé, soins
        .init(symbol: "cross.case.fill", terms: "sante mutuelle trousse dentiste"),
        .init(symbol: "cross.fill", terms: "hopital urgence croix"),
        .init(symbol: "pills.fill", terms: "pharmacie medicament"),
        .init(symbol: "stethoscope", terms: "medecin docteur consultation"),
        .init(symbol: "bandage.fill", terms: "pansement soin kine"),
        .init(symbol: "syringe.fill", terms: "vaccin piqure"),
        .init(symbol: "brain.head.profile", terms: "psychologue mental"),
        .init(symbol: "eye.fill", terms: "oeil ophtalmologue"),
        .init(symbol: "eyeglasses", terms: "lunettes opticien"),
        .init(symbol: "ear.fill", terms: "oreille orl"),
        .init(symbol: "hearingdevice.ear.fill", terms: "audition appareil auditif"),
        .init(symbol: "mouth.fill", terms: "bouche dentiste"),
        .init(symbol: "allergens.fill", terms: "allergie"),
        .init(symbol: "facemask.fill", terms: "masque protection"),
        .init(symbol: "heart.fill", terms: "coeur don association amour"),
        .init(symbol: "heart.circle.fill", terms: "sante coeur bien etre"),
        .init(symbol: "scissors", terms: "coiffeur ciseaux couture"),
        .init(symbol: "comb.fill", terms: "peigne coiffure"),
        .init(symbol: "mustache.fill", terms: "barbier rasage"),
        .init(symbol: "sparkles", terms: "beaute bijou eclat cosmetique"),
        .init(symbol: "hands.sparkles.fill", terms: "hygiene lavage proprete"),
        .init(symbol: "hands.and.sparkles.fill", terms: "soin massage spa"),
        // Loisirs, sport, culture
        .init(symbol: "gamecontroller.fill", terms: "jeu jeux video loisirs"),
        .init(symbol: "gamecontroller", terms: "console jeux"),
        .init(symbol: "puzzlepiece.fill", terms: "puzzle jeu societe"),
        .init(symbol: "film.fill", terms: "cinema film"),
        .init(symbol: "theatermasks.fill", terms: "theatre spectacle"),
        .init(symbol: "ticket.fill", terms: "billet sortie entree evenement"),
        .init(symbol: "music.note", terms: "musique concert"),
        .init(symbol: "guitars.fill", terms: "guitare instrument"),
        .init(symbol: "pianokeys", terms: "piano cours de musique"),
        .init(symbol: "paintpalette.fill", terms: "peinture art loisir creatif"),
        .init(symbol: "camera.fill", terms: "photo appareil"),
        .init(symbol: "book.fill", terms: "livre lecture"),
        .init(symbol: "books.vertical.fill", terms: "librairie bibliotheque livres"),
        .init(symbol: "newspaper.fill", terms: "journal presse"),
        .init(symbol: "magazine.fill", terms: "magazine revue"),
        .init(symbol: "sportscourt.fill", terms: "sport terrain club"),
        .init(symbol: "dumbbell.fill", terms: "fitness musculation salle de sport"),
        .init(symbol: "figure.run", terms: "course a pied running"),
        .init(symbol: "figure.pool.swim", terms: "piscine natation"),
        .init(symbol: "tennis.racket", terms: "tennis raquette"),
        .init(symbol: "figure.golf", terms: "golf"),
        .init(symbol: "figure.skiing.downhill", terms: "ski montagne neige"),
        .init(symbol: "figure.hiking", terms: "randonnee marche"),
        .init(symbol: "soccerball", terms: "football foot"),
        .init(symbol: "basketball.fill", terms: "basket"),
        .init(symbol: "medal.fill", terms: "medaille competition"),
        .init(symbol: "trophy.fill", terms: "trophee victoire"),
        .init(symbol: "party.popper.fill", terms: "fete soiree celebration"),
        .init(symbol: "balloon.2.fill", terms: "ballons anniversaire fete"),
        // Voyages
        .init(symbol: "suitcase.fill", terms: "voyage valise sejour"),
        .init(symbol: "beach.umbrella.fill", terms: "vacances plage"),
        .init(symbol: "tent.fill", terms: "camping tente"),
        .init(symbol: "mountain.2.fill", terms: "montagne randonnee"),
        .init(symbol: "globe.europe.africa.fill", terms: "monde international etranger"),
        .init(symbol: "map.fill", terms: "carte voyage itineraire"),
        .init(symbol: "mappin.circle.fill", terms: "lieu adresse"),
        .init(symbol: "location.fill", terms: "position localisation"),
        .init(symbol: "flag.fill", terms: "drapeau objectif"),
        .init(symbol: "sun.max.fill", terms: "soleil ete"),
        .init(symbol: "snowflake", terms: "neige hiver"),
        .init(symbol: "umbrella.fill", terms: "parapluie"),
        .init(symbol: "cloud.rain.fill", terms: "pluie meteo"),
        // Achats
        .init(symbol: "tshirt.fill", terms: "vetement habillement mode"),
        .init(symbol: "shoe.fill", terms: "chaussure"),
        .init(symbol: "watch.analog", terms: "montre horlogerie"),
        .init(symbol: "gift.fill", terms: "cadeau present"),
        .init(symbol: "gift.circle.fill", terms: "cadeau carte cadeau"),
        .init(symbol: "crown.fill", terms: "luxe couronne"),
        .init(symbol: "tag.fill", terms: "etiquette categorie divers neutre"),
        .init(symbol: "square.grid.2x2.fill", terms: "divers autre"),
        .init(symbol: "questionmark.circle.fill", terms: "inconnu a classer"),
        // Famille, enfants, animaux
        .init(symbol: "figure.and.child.holdinghands", terms: "enfant garde famille"),
        .init(symbol: "figure.2.and.child.holdinghands", terms: "famille parents"),
        .init(symbol: "stroller.fill", terms: "bebe poussette creche"),
        .init(symbol: "teddybear.fill", terms: "jouet peluche"),
        .init(symbol: "graduationcap.fill", terms: "ecole etudes scolarite formation"),
        .init(symbol: "backpack.fill", terms: "cartable fournitures scolaires"),
        .init(symbol: "pencil", terms: "crayon papeterie"),
        .init(symbol: "ruler.fill", terms: "regle fournitures"),
        .init(symbol: "person.fill", terms: "personne moi"),
        .init(symbol: "person.2.fill", terms: "personnes couple amis"),
        .init(symbol: "pawprint.fill", terms: "animal animaux veterinaire"),
        .init(symbol: "dog.fill", terms: "chien animal"),
        .init(symbol: "cat.fill", terms: "chat animal"),
        .init(symbol: "bird.fill", terms: "oiseau animal"),
        // Travail, temps
        .init(symbol: "briefcase.fill", terms: "travail professionnel bureau"),
        .init(symbol: "gearshape.fill", terms: "reglages service technique"),
        .init(symbol: "shield.lefthalf.filled", terms: "assurance protection"),
        .init(symbol: "lifepreserver.fill", terms: "bouee secours aide"),
        .init(symbol: "hand.raised.fill", terms: "main benevolat"),
        .init(symbol: "megaphone.fill", terms: "publicite annonce"),
        .init(symbol: "bell.fill", terms: "cloche rappel notification"),
        .init(symbol: "clock.fill", terms: "horloge heure temps"),
        .init(symbol: "calendar", terms: "calendrier echeance date"),
        .init(symbol: "hourglass", terms: "sablier attente"),
    ]

    /// Symboles dont le nom ou les termes contiennent tous les mots de la recherche (sans accents ni casse).
    static func search(_ query: String) -> [String] {
        let words = CategoryPath.key(query).lowercased().split(separator: " ").map(String.init)
        guard !words.isEmpty else { return entries.map(\.symbol) }
        return entries.filter { e in
            let haystack = CategoryPath.key(e.terms + " " + e.symbol).lowercased()
            return words.allSatisfy { haystack.contains($0) }
        }.map(\.symbol)
    }
}
```

- [ ] **Step 4 : vérifier le succès**

Run : `scripts/test.sh -only-testing:MacMoneyTests/SymbolCatalogTests` → `TESTS OK`. (Si `testEverySymbolExistsOnce` signale un doublon ou un symbole absent, retirer l'entrée fautive en gardant au moins 180 entrées et tous les symboles de `CategoryIcons.keywords`.)

- [ ] **Step 5 : commit**

```bash
git add MacMoney/Logic/SymbolCatalog.swift MacMoneyTests/SymbolCatalogTests.swift
git commit -m "Catégories : catalogue d'environ deux cents symboles avec recherche en français

Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>"
```

---

### Task 4 : Opérations sur les catégories (`CategoryStore`)

**Files :**
- Create : `MacMoney/Services/CategoryStore.swift`
- Test : `MacMoneyTests/CategoryStoreTests.swift`

- [ ] **Step 1 : écrire les tests**

`MacMoneyTests/CategoryStoreTests.swift` :

```swift
import SwiftData
import XCTest
@testable import MacMoney

@MainActor
final class CategoryStoreTests: XCTestCase {
    var ctx: ModelContext!
    var account: Account!

    override func setUp() async throws {
        let container = try ModelContainer(for: Schema(SchemaModels.all),
                                           configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        ctx = ModelContext(container)
        account = Account(name: "Courant fictif", kind: .checking); ctx.insert(account)
    }

    func cat(_ name: String, _ parent: MacMoney.Category? = nil) -> MacMoney.Category {
        let c = MacMoney.Category(name: name, parent: parent); ctx.insert(c); return c
    }

    func tx(_ c: MacMoney.Category?, _ cents: Int = -1_000) -> Transaction {
        let t = Transaction(account: account, date: Day.make(2027, 1, 10), payee: "Fictif"); ctx.insert(t)
        t.setSplits([(cents, c, "")])
        return t
    }

    // MARK: créer, renommer

    func testCreate() throws {
        let maison = try CategoryStore.create(name: "  Maison ", parent: nil, context: ctx)
        XCTAssertEqual(maison.name, "Maison")
        let energie = try CategoryStore.create(name: "Énergie", parent: maison, context: ctx)
        XCTAssertEqual(energie.parent?.name, "Maison")
        XCTAssertGreaterThan(energie.order, -1)
        XCTAssertThrowsError(try CategoryStore.create(name: "  ", parent: nil, context: ctx)) {
            XCTAssertEqual($0 as? CategoryStore.Failure, .emptyName)
        }
        XCTAssertThrowsError(try CategoryStore.create(name: "MAISON", parent: nil, context: ctx)) {
            XCTAssertEqual($0 as? CategoryStore.Failure, .duplicate("MAISON"))
        }
        XCTAssertNoThrow(try CategoryStore.create(name: "Énergie", parent: nil, context: ctx))   // autre parent
    }

    func testIncomeParentGivesIncomeChild() throws {
        let revenus = MacMoney.Category(name: "Revenus", kind: .income); ctx.insert(revenus)
        let c = try CategoryStore.create(name: "Prime", parent: revenus, context: ctx)
        XCTAssertEqual(c.kind, .income)
    }

    func testRename() throws {
        let a = cat("Alimentation")
        _ = cat("Loisirs")
        try CategoryStore.rename(a, to: "Courses", context: ctx)
        XCTAssertEqual(a.name, "Courses")
        XCTAssertNoThrow(try CategoryStore.rename(a, to: "courses", context: ctx))   // même catégorie
        XCTAssertThrowsError(try CategoryStore.rename(a, to: "Loisirs", context: ctx)) {
            XCTAssertEqual($0 as? CategoryStore.Failure, .duplicate("Loisirs"))
        }
        XCTAssertThrowsError(try CategoryStore.rename(a, to: "", context: ctx))
    }

    // MARK: déplacer

    func testMove() throws {
        let maison = cat("Maison"), energie = cat("Énergie"), gaz = cat("Gaz", energie)
        try CategoryStore.move(energie, to: maison, context: ctx)
        XCTAssertEqual(energie.parent?.name, "Maison")
        XCTAssertEqual(gaz.path, "Maison › Énergie › Gaz")
        try CategoryStore.move(energie, to: nil, context: ctx)
        XCTAssertNil(energie.parent)
    }

    func testMoveRefusesCycles() {
        let maison = cat("Maison"), energie = cat("Énergie", maison), gaz = cat("Gaz", energie)
        XCTAssertThrowsError(try CategoryStore.move(maison, to: gaz, context: ctx)) {
            XCTAssertEqual($0 as? CategoryStore.Failure, .cycle)
        }
        XCTAssertThrowsError(try CategoryStore.move(maison, to: maison, context: ctx))
    }

    func testMoveRefusesDuplicateName() {
        let maison = cat("Maison")
        _ = cat("Gaz", maison)
        let gaz = cat("Gaz")
        XCTAssertThrowsError(try CategoryStore.move(gaz, to: maison, context: ctx)) {
            XCTAssertEqual($0 as? CategoryStore.Failure, .duplicate("Gaz"))
        }
    }

    // MARK: compter, supprimer

    func testUsageCountCountsTransactions() throws {
        let food = cat("Alimentation"), fun = cat("Loisirs")
        _ = tx(food); _ = tx(food)
        let mixed = Transaction(account: account, date: Day.make(2027, 1, 11), payee: "Fictif"); ctx.insert(mixed)
        mixed.setSplits([(-500, food, ""), (-200, food, ""), (-300, fun, "")])
        XCTAssertEqual(CategoryStore.usageCount(food, context: ctx), 3)
        XCTAssertEqual(CategoryStore.usageCounts(context: ctx)[food.persistentModelID], 3)
        XCTAssertEqual(CategoryStore.usageCounts(context: ctx)[fun.persistentModelID], 1)
    }

    func testDeleteWithReplacement() throws {
        let food = cat("Alimentation"), courses = cat("Courses")
        let child = cat("Bio", food)
        let t = tx(food)
        let payee = Payee(name: "Épicerie fictive", lastCategory: food); ctx.insert(payee)
        try ctx.save()
        try CategoryStore.delete(food, replacement: courses, context: ctx)
        XCTAssertEqual(t.orderedSplits.first?.category?.name, "Courses")
        XCTAssertEqual(payee.lastCategory?.name, "Courses")
        XCTAssertNil(child.parent)                                   // sous-catégorie remontée
        XCTAssertNotNil(child.modelContext)
        let names = try ctx.fetch(FetchDescriptor<MacMoney.Category>()).map(\.name).sorted()
        XCTAssertEqual(names, ["Bio", "Courses"])
    }

    func testDeleteWithoutReplacement() throws {
        let maison = cat("Maison"), energie = cat("Énergie", maison), gaz = cat("Gaz", energie)
        let t = tx(energie)
        try ctx.save()
        try CategoryStore.delete(energie, replacement: nil, context: ctx)
        XCTAssertNil(t.orderedSplits.first?.category)
        XCTAssertEqual(gaz.parent?.name, "Maison")
    }

    func testDeleteRefusesItselfAsReplacement() {
        let food = cat("Alimentation")
        XCTAssertThrowsError(try CategoryStore.delete(food, replacement: food, context: ctx)) {
            XCTAssertEqual($0 as? CategoryStore.Failure, .sameAsReplacement)
        }
    }

    // MARK: jetons de glisser-déposer

    func testTokenRoundTrip() throws {
        let food = cat("Alimentation")
        try ctx.save()
        let token = try XCTUnwrap(CategoryStore.token(food))
        XCTAssertEqual(CategoryStore.category(token: token, context: ctx)?.name, "Alimentation")
        XCTAssertNil(CategoryStore.category(token: "n'importe quoi", context: ctx))
    }

    func testEveryFailureHasAFrenchMessage() {
        let all: [CategoryStore.Failure] = [.emptyName, .duplicate("Gaz"), .cycle, .sameAsReplacement]
        XCTAssertTrue(all.allSatisfy { !($0.errorDescription ?? "").isEmpty })
    }
}
```

- [ ] **Step 2 : vérifier l'échec**

Run : `scripts/test.sh -only-testing:MacMoneyTests/CategoryStoreTests` → échec de compilation (`cannot find 'CategoryStore'`).

- [ ] **Step 3 : implémenter**

`MacMoney/Services/CategoryStore.swift` :

```swift
import Foundation
import SwiftData

/// Créer, renommer, déplacer et supprimer des catégories. Chaque opération enregistre (ou annule tout).
@MainActor
enum CategoryStore {
    enum Failure: Error, Equatable, LocalizedError {
        case emptyName, duplicate(String), cycle, sameAsReplacement

        var errorDescription: String? {
            switch self {
            case .emptyName: "Le nom de la catégorie est vide."
            case .duplicate(let name): "Une catégorie « \(name) » existe déjà à cet endroit."
            case .cycle: "Une catégorie ne peut pas être rangée dans elle-même ni dans ses sous-catégories."
            case .sameAsReplacement: "La catégorie de remplacement doit être une autre catégorie."
            }
        }
    }

    static func children(of parent: Category?, context: ModelContext) throws -> [Category] {
        let id = parent?.persistentModelID
        return try context.fetch(FetchDescriptor<Category>()).filter { $0.parent?.persistentModelID == id }
    }

    private static func cleanName(_ name: String) throws -> String {
        let n = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !n.isEmpty else { throw Failure.emptyName }
        return n
    }

    private static func checkUnique(_ name: String, under parent: Category?, excluding: Category?, context: ModelContext) throws {
        let key = CategoryPath.key(name)
        let clash = try children(of: parent, context: context).contains {
            $0.persistentModelID != excluding?.persistentModelID && CategoryPath.key($0.name) == key
        }
        if clash { throw Failure.duplicate(name) }
    }

    private static func save(_ context: ModelContext) throws {
        do { try context.save() } catch { context.rollback(); throw error }
    }

    @discardableResult
    static func create(name: String, parent: Category?, context: ModelContext) throws -> Category {
        let n = try cleanName(name)
        try checkUnique(n, under: parent, excluding: nil, context: context)
        let c = Category(name: n, parent: parent, kind: parent?.kind ?? .expense)
        c.order = (try children(of: parent, context: context).map(\.order).max() ?? -1) + 1
        context.insert(c)
        try save(context)
        return c
    }

    static func rename(_ category: Category, to name: String, context: ModelContext) throws {
        let n = try cleanName(name)
        try checkUnique(n, under: category.parent, excluding: category, context: context)
        category.name = n
        try save(context)
    }

    /// Range `category` sous `newParent` (nil = premier niveau), en dernier.
    static func move(_ category: Category, to newParent: Category?, context: ModelContext) throws {
        var p = newParent
        var guardCount = 0
        while let current = p, guardCount < 50 {
            if current.persistentModelID == category.persistentModelID { throw Failure.cycle }
            p = current.parent
            guardCount += 1
        }
        guard category.parent?.persistentModelID != newParent?.persistentModelID else { return }
        try checkUnique(category.name, under: newParent, excluding: category, context: context)
        category.order = (try children(of: newParent, context: context).map(\.order).max() ?? -1) + 1
        category.parent = newParent
        try save(context)
    }

    /// Nombre d'opérations ayant au moins une ventilation dans chaque catégorie.
    static func usageCounts(context: ModelContext) -> [PersistentIdentifier: Int] {
        let splits = (try? context.fetch(FetchDescriptor<Split>())) ?? []
        var seen: [PersistentIdentifier: Set<PersistentIdentifier>] = [:]
        for s in splits {
            guard let c = s.category, let t = s.transaction else { continue }
            seen[c.persistentModelID, default: []].insert(t.persistentModelID)
        }
        return seen.mapValues(\.count)
    }

    static func usageCount(_ category: Category, context: ModelContext) -> Int {
        usageCounts(context: context)[category.persistentModelID] ?? 0
    }

    /// Ventilations et bénéficiaires passent à `replacement` (ou sans catégorie) ; les sous-catégories
    /// remontent d'un niveau ; puis la catégorie est supprimée.
    static func delete(_ category: Category, replacement: Category?, context: ModelContext) throws {
        let id = category.persistentModelID
        if replacement?.persistentModelID == id { throw Failure.sameAsReplacement }
        for s in try context.fetch(FetchDescriptor<Split>()) where s.category?.persistentModelID == id {
            s.category = replacement
        }
        for p in try context.fetch(FetchDescriptor<Payee>()) where p.lastCategory?.persistentModelID == id {
            p.lastCategory = replacement
        }
        for child in Array(category.children) { child.parent = category.parent }
        context.delete(category)
        try save(context)
    }

    // MARK: glisser-déposer

    /// Identifiant texte d'une catégorie enregistrée (pour le glisser-déposer).
    static func token(_ category: Category) -> String? {
        (try? JSONEncoder().encode(category.persistentModelID)).map { $0.base64EncodedString() }
    }

    static func category(token: String, context: ModelContext) -> Category? {
        guard let data = Data(base64Encoded: token),
              let id = try? JSONDecoder().decode(PersistentIdentifier.self, from: data) else { return nil }
        return context.model(for: id) as? Category
    }
}
```

(Si `context.model(for:)` renvoie un objet pour un identifiant d'une catégorie supprimée, `category(token:)` doit vérifier `!c.isDeleted` ; ajouter ce garde si un test le montre.)

- [ ] **Step 4 : vérifier le succès**

Run : `scripts/test.sh -only-testing:MacMoneyTests/CategoryStoreTests` → `TESTS OK`, puis `scripts/test.sh` → `TESTS OK`.

- [ ] **Step 5 : commit**

```bash
git add MacMoney/Services/CategoryStore.swift MacMoneyTests/CategoryStoreTests.swift
git commit -m "Catégories : créer, renommer, déplacer, compter, supprimer avec remplacement

Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>"
```

---

### Task 5 : Arbre aplati et chemin normalisé

**Files :**
- Create : `MacMoney/Logic/CategoryTree.swift`
- Modify : `MacMoney/Logic/CategoryPath.swift`
- Test : `MacMoneyTests/CategoryTreeTests.swift`, `MacMoneyTests/CategoryPathTests.swift` (ajout)

- [ ] **Step 1 : écrire les tests**

`MacMoneyTests/CategoryTreeTests.swift` :

```swift
import SwiftData
import XCTest
@testable import MacMoney

@MainActor
final class CategoryTreeTests: XCTestCase {
    var ctx: ModelContext!

    override func setUp() async throws {
        let container = try ModelContainer(for: Schema(SchemaModels.all),
                                           configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        ctx = ModelContext(container)
    }

    func cat(_ name: String, _ parent: MacMoney.Category? = nil, order: Int = 0) -> MacMoney.Category {
        let c = MacMoney.Category(name: name, parent: parent); c.order = order; ctx.insert(c); return c
    }

    func testDepthFirstOrder() {
        let maison = cat("Maison", order: 1), alim = cat("Alimentation", order: 0)
        _ = cat("Gaz", maison, order: 1); _ = cat("Électricité", maison, order: 0)
        let all = try! ctx.fetch(FetchDescriptor<MacMoney.Category>())
        let rows = CategoryTree.rows(all, collapsed: [])
        XCTAssertEqual(rows.map(\.category.name), ["Alimentation", "Maison", "Électricité", "Gaz"])
        XCTAssertEqual(rows.map(\.depth), [0, 0, 1, 1])
        XCTAssertEqual(rows.map(\.hasChildren), [false, true, false, false])
        _ = alim
    }

    func testSameOrderSortsByName() {
        _ = cat("Loisirs"); _ = cat("épargne"); _ = cat("Banque")
        let rows = CategoryTree.rows(try! ctx.fetch(FetchDescriptor<MacMoney.Category>()), collapsed: [])
        XCTAssertEqual(rows.map(\.category.name), ["Banque", "épargne", "Loisirs"])
    }

    func testCollapsedHidesDescendants() throws {
        let maison = cat("Maison"), energie = cat("Énergie", maison)
        _ = cat("Gaz", energie)
        try ctx.save()
        let rows = CategoryTree.rows(try ctx.fetch(FetchDescriptor<MacMoney.Category>()), collapsed: [maison.persistentModelID])
        XCTAssertEqual(rows.map(\.category.name), ["Maison"])
    }
}
```

Dans `MacMoneyTests/CategoryPathTests.swift`, ajouter dans la classe :

```swift
    func testNormalizedKey() {
        XCTAssertEqual(CategoryPath.normalizedKey("Maison › Énergie"), CategoryPath.normalizedKey("maison:energie"))
        XCTAssertEqual(CategoryPath.normalizedKey(" Maison :  Énergie "), CategoryPath.normalizedKey("MAISON › ÉNERGIE"))
        XCTAssertNotEqual(CategoryPath.normalizedKey("Maison"), CategoryPath.normalizedKey("Maison › Énergie"))
    }
```

- [ ] **Step 2 : vérifier l'échec**

Run : `scripts/test.sh -only-testing:MacMoneyTests/CategoryTreeTests` → échec de compilation.

- [ ] **Step 3 : implémenter**

`MacMoney/Logic/CategoryTree.swift` :

```swift
import Foundation
import SwiftData

/// Arbre des catégories aplati pour l'affichage : parcours en profondeur, frères triés par ordre puis nom.
enum CategoryTree {
    struct Row: Identifiable {
        var category: Category
        var depth: Int
        var hasChildren: Bool
        var id: PersistentIdentifier { category.persistentModelID }
    }

    static func rows(_ all: [Category], collapsed: Set<PersistentIdentifier>) -> [Row] {
        var byParent: [PersistentIdentifier?: [Category]] = [:]
        for c in all { byParent[c.parent?.persistentModelID, default: []].append(c) }
        for key in byParent.keys {
            byParent[key]?.sort { ($0.order, CategoryPath.key($0.name)) < ($1.order, CategoryPath.key($1.name)) }
        }
        var out: [Row] = []
        func walk(_ parent: PersistentIdentifier?, depth: Int) {
            guard depth < 20 else { return }
            for c in byParent[parent] ?? [] {
                let kids = byParent[c.persistentModelID] ?? []
                out.append(Row(category: c, depth: depth, hasChildren: !kids.isEmpty))
                if !collapsed.contains(c.persistentModelID) { walk(c.persistentModelID, depth: depth + 1) }
            }
        }
        walk(nil, depth: 0)
        return out
    }
}
```

Dans `MacMoney/Logic/CategoryPath.swift`, dans `enum CategoryPath`, après `components` :

```swift
    /// Clé de comparaison d'un chemin, quelle que soit la façon de l'écrire (« › » ou « : », casse, accents).
    static func normalizedKey(_ path: String) -> String {
        components(path).map(key).joined(separator: "›")
    }
```

- [ ] **Step 4 : vérifier le succès**

Run : `scripts/test.sh -only-testing:MacMoneyTests/CategoryTreeTests` puis `scripts/test.sh -only-testing:MacMoneyTests/CategoryPathTests` → `TESTS OK`.

(`CategoryPath.key` replie la casse avec `.caseInsensitive` ; si `testSameOrderSortsByName` échoue parce que « épargne » n'est pas trié comme « epargne », ajouter `.lowercased()` dans le tri de `CategoryTree`.)

- [ ] **Step 5 : commit**

```bash
git add MacMoney/Logic/CategoryTree.swift MacMoney/Logic/CategoryPath.swift MacMoneyTests/CategoryTreeTests.swift MacMoneyTests/CategoryPathTests.swift
git commit -m "Catégories : arbre aplati pour l'affichage, comparaison de chemins

Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>"
```

---

### Task 6 : Icônes dans le registre, le champ catégorie et les ventilations

**Files :**
- Create : `MacMoney/Views/Categories/CategoryIconView.swift`
- Modify : `MacMoney/Logic/RegisterModel.swift`, `MacMoney/Views/Register/RegisterTable.swift`, `MacMoney/Views/Register/EntryFields.swift` (`CategoryField`), `MacMoney/Views/Register/SplitEditorSheet.swift`
- Test : `MacMoneyTests/RegisterModelTests.swift` (ajout), `MacMoneyTests/ScreenSmokeTests.swift` (ajout)

- [ ] **Step 1 : écrire les tests**

Dans `MacMoneyTests/RegisterModelTests.swift`, ajouter une classe à la fin du fichier :

```swift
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
}
```

Dans `MacMoneyTests/ScreenSmokeTests.swift`, ajouter :

```swift
    func testCategoryIconViewRenders() {
        renderInEveryTheme({ HStack { CategoryIconView(symbol: "fuelpump.fill", colorHex: 0xC0392B); CategoryIconView(symbol: "tag.fill", colorHex: nil) } },
                           size: CGSize(width: 80, height: 30))
        renderInEveryTheme({ CategoryField(text: .constant("Alimentation"), excluding: firstAccount) }, size: CGSize(width: 320, height: 40))
    }
```

- [ ] **Step 2 : vérifier l'échec**

Run : `scripts/test.sh -only-testing:MacMoneyTests/RegisterCategoryIconTests` → échec de compilation (`categoryIcon`).

- [ ] **Step 3 : implémenter le modèle du registre**

Dans `MacMoney/Logic/RegisterModel.swift` :

1. Dans `RegisterRowData`, après `var order: Int = 0` :

```swift
    /// Icône de la colonne Catégorie (nil : pas de catégorie) et sa couleur (nil : couleur du thème).
    var categorySymbol: String? = nil
    var categoryColorHex: UInt32? = nil
```

2. Dans `reload`, remplacer la construction de la ligne par :

```swift
            let icon = Self.categoryIcon(t, peers: peers)
            return RegisterRowData(id: t.uid, date: t.date, number: t.number.isEmpty ? t.method : t.number,
                                   payee: t.payee, category: Self.categoryLabel(t, peers: peers), memo: t.memo,
                                   amountCents: t.amountCents, status: t.status,
                                   balanceCents: balances[t.uid] ?? 0, isPlanned: t.isPlanned,
                                   valueDate: t.valueDate, order: i,
                                   categorySymbol: icon.symbol, categoryColorHex: icon.colorHex)
```

3. Sous `categoryLabel` :

```swift
    /// Même règle que `categoryLabel` : virement, ventilée, catégorie, ou rien.
    static func categoryIcon(_ t: Transaction, peers: [UUID: [Transaction]]) -> (symbol: String?, colorHex: UInt32?) {
        if let g = t.transferGroupID, peers[g]?.contains(where: { $0.uid != t.uid }) == true {
            return ("arrow.left.arrow.right", nil)
        }
        let splits = t.orderedSplits
        if splits.count > 1 { return ("rectangle.split.3x1", nil) }
        if splits.first?.transferAccount != nil { return ("arrow.left.arrow.right", nil) }
        guard let c = splits.first?.category else { return (nil, nil) }
        return (c.displaySymbol, c.displayColorHex)
    }
```

- [ ] **Step 4 : la pastille et les vues**

`MacMoney/Views/Categories/CategoryIconView.swift` :

```swift
import SwiftUI

/// Icône d'une catégorie, dans sa couleur (sinon couleur secondaire du thème).
struct CategoryIconView: View {
    var symbol: String
    var colorHex: UInt32?
    var size: CGFloat = 12
    @Environment(\.theme) private var theme

    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: size, weight: .semibold))
            .foregroundStyle((colorHex ?? theme.palette.registerSecondaryText).color)
            .frame(width: size + 6, height: size + 4)
    }
}

extension CategoryIconView {
    init(category: Category, size: CGFloat = 12) {
        self.init(symbol: category.displaySymbol, colorHex: category.displayColorHex, size: size)
    }
}
```

Dans `MacMoney/Views/Register/RegisterTable.swift`, remplacer la colonne Catégorie :

```swift
                TableColumn("Catégorie", value: \.category) { r in
                    HStack(spacing: 4) {
                        if let s = r.categorySymbol {
                            CategoryIconView(symbol: s, colorHex: r.categoryColorHex, size: 11).opacity(r.isPlanned ? 0.55 : 1)
                        }
                        text(r.category, r, color: theme.palette.registerSecondaryText)
                    }
                }
                .width(min: 100, ideal: 190).customizationID("category")
```

Dans `MacMoney/Views/Register/EntryFields.swift`, remplacer `CategoryField` entier par :

```swift
struct CategoryField: View {
    @Binding var text: String
    var excluding: Account
    @Query(sort: \Category.name) private var categories: [Category]
    @Query(sort: \Account.name) private var accounts: [Account]

    private var sortedCategories: [Category] { categories.sorted { $0.path < $1.path } }
    private var otherAccounts: [Account] { accounts.filter { $0.persistentModelID != excluding.persistentModelID } }

    /// Catégorie correspondant au texte saisi (même chemin, sans tenir compte de la casse ni des accents).
    private var matched: Category? {
        let key = CategoryPath.normalizedKey(text)
        guard !key.isEmpty else { return nil }
        return categories.first { CategoryPath.normalizedKey($0.path) == key }
    }

    var body: some View {
        HStack(spacing: 4) {
            if text.trimmingCharacters(in: .whitespaces).hasPrefix("[") {
                CategoryIconView(symbol: "arrow.left.arrow.right", colorHex: nil)
            } else if let c = matched {
                CategoryIconView(category: c)
            } else {
                CategoryIconView(symbol: CategoryIcons.neutral, colorHex: nil).opacity(0.35)
            }
            ThemedField(placeholder: "Catégorie ou [Compte]", text: $text)
                .overlay(alignment: .trailing) {
                    Menu("") {
                        ForEach(sortedCategories) { c in
                            Button { text = c.path } label: { Label(c.path, systemImage: c.displaySymbol) }
                        }
                        if !otherAccounts.isEmpty { Divider() }
                        ForEach(otherAccounts) { a in
                            Button { text = "[\(a.name)]" } label: { Label("[\(a.name)]", systemImage: a.displaySymbol) }
                        }
                    }
                    .menuStyle(.borderlessButton).menuIndicator(.visible).frame(width: 18).padding(.trailing, 3)
                }
        }
    }
}
```

Dans `MacMoney/Views/Register/SplitEditorSheet.swift`, dans le `Picker` des catégories, remplacer
`ForEach(sortedCategories) { c in Text(c.path).tag(Optional(c)) }` par :

```swift
                                    ForEach(sortedCategories) { c in Label(c.path, systemImage: c.displaySymbol).tag(Optional(c)) }
```

- [ ] **Step 5 : vérifier le succès**

Run : `scripts/test.sh -only-testing:MacMoneyTests/RegisterCategoryIconTests` puis `scripts/test.sh` → `TESTS OK`.

- [ ] **Step 6 : commit**

```bash
git add MacMoney/Views/Categories/CategoryIconView.swift MacMoney/Logic/RegisterModel.swift MacMoney/Views/Register/RegisterTable.swift MacMoney/Views/Register/EntryFields.swift MacMoney/Views/Register/SplitEditorSheet.swift MacMoneyTests/RegisterModelTests.swift MacMoneyTests/ScreenSmokeTests.swift
git commit -m "Catégories : icônes dans le registre, le champ catégorie et les ventilations

Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>"
```

---

### Task 7 : Écran Catégories

**Files :**
- Create : `MacMoney/Views/Categories/CategoriesView.swift`, `CategoryEditorSheet.swift`, `CategoryDeleteSheet.swift`
- Modify : `MacMoney/Views/MainWindow.swift` (`Destination`, écran courant)
- Test : `MacMoneyTests/ScreenSmokeTests.swift` (ajout)

- [ ] **Step 1 : écrire le test**

Dans `MacMoneyTests/ScreenSmokeTests.swift` :

```swift
    func testCategoryScreensRender() throws {
        let ctx = container.mainContext
        let maison = MacMoney.Category(name: "Maison"); ctx.insert(maison)
        let energie = MacMoney.Category(name: "Énergie", parent: maison); ctx.insert(energie)
        energie.colorHex = "D4AC0D"
        try ctx.save()
        XCTAssertTrue(Destination.categories.isAvailable)
        XCTAssertTrue(Destination.navigation.contains(.categories))
        renderInEveryTheme({ CategoriesView() })
        renderInEveryTheme({ CategoryEditorSheet(category: nil, parent: maison) }, size: CGSize(width: 520, height: 560))
        renderInEveryTheme({ CategoryEditorSheet(category: energie, parent: nil) }, size: CGSize(width: 520, height: 560))
        renderInEveryTheme({ CategoryDeleteSheet(category: maison) }, size: CGSize(width: 480, height: 260))
    }
```

- [ ] **Step 2 : vérifier l'échec**

Run : `scripts/test.sh -only-testing:MacMoneyTests/ScreenSmokeTests` → échec de compilation (`categories`).

- [ ] **Step 3 : la destination**

Dans `MacMoney/Views/MainWindow.swift`, `enum Destination` :
- `case home, account(String), importer, fixedCharges, scheduled, budget, reports, categories` ;
- `title` : `case .categories: "Catégories"` ; `symbol` : `case .categories: "tag.fill"` ;
- `isAvailable` : `case .home, .account, .importer, .categories: true` ;
- `static let navigation: [Destination] = [.home, .fixedCharges, .scheduled, .budget, .reports, .categories]`.

Dans le `switch destination` de l'écran courant, avant `default:` :

```swift
        case .categories:
            CategoriesView()
```

- [ ] **Step 4 : la feuille d'édition**

`MacMoney/Views/Categories/CategoryEditorSheet.swift` :

```swift
import SwiftData
import SwiftUI

/// Nouvelle catégorie (category == nil, rangée sous `parent`) ou modification : nom, icône, couleur.
struct CategoryEditorSheet: View {
    var category: Category?
    var parent: Category?
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Environment(\.theme) private var theme
    @State private var name = ""
    @State private var symbolName: String?
    @State private var colorHex: UInt32?
    @State private var search = ""
    @State private var error: String?

    /// Icône qu'aurait la catégorie sans choix : déduite du nom saisi, sinon celle du parent.
    private var automaticSymbol: String {
        CategoryIcons.symbol(forName: name) ?? (category?.parent ?? parent)?.displaySymbol ?? CategoryIcons.neutral
    }

    var body: some View {
        let p = theme.palette
        VStack(alignment: .leading, spacing: 10) {
            ThemedTitle(text: category == nil ? "Nouvelle catégorie" : "Modifier la catégorie")
            if let where_ = (category?.parent ?? parent)?.path {
                Text("Dans : \(where_)").foregroundStyle(p.registerSecondaryText.color)
            }
            Grid(alignment: .leading, horizontalSpacing: 10, verticalSpacing: 8) {
                GridRow { Text("Nom"); ThemedField(placeholder: "Alimentation", text: $name) }
                GridRow {
                    Text("Couleur")
                    HStack(spacing: 5) {
                        swatch(nil)
                        ForEach(AccountPalette.defaults, id: \.self) { swatch($0) }
                    }
                }
                GridRow {
                    Text("Icône")
                    HStack(spacing: 8) {
                        CategoryIconView(symbol: symbolName ?? automaticSymbol, colorHex: colorHex, size: 18)
                        Button("Automatique") { symbolName = nil }
                            .buttonStyle(ThemedButtonStyle(prominent: symbolName == nil))
                        ThemedField(placeholder: "Rechercher une icône (voiture, santé…)", text: $search)
                    }
                }
            }
            ScrollView {
                LazyVGrid(columns: Array(repeating: GridItem(.fixed(30), spacing: 4), count: 14), spacing: 4) {
                    ForEach(SymbolCatalog.search(search), id: \.self) { s in
                        Button { symbolName = s } label: {
                            Image(systemName: s).frame(width: 28, height: 26)
                                .background(RoundedRectangle(cornerRadius: 5)
                                    .fill(symbolName == s ? theme.accent.color.opacity(0.35) : .clear))
                        }
                        .buttonStyle(.plain)
                        .help(s)
                    }
                }
                .padding(4)
            }
            .frame(height: 220)
            .background(p.paperAlt.color)

            if let error { Text(error).foregroundStyle(p.debit.color) }
            HStack {
                Spacer()
                Button("Annuler") { dismiss() }.keyboardShortcut(.cancelAction).buttonStyle(ThemedButtonStyle())
                Button(category == nil ? "Créer" : "Enregistrer", action: save).keyboardShortcut(.defaultAction)
                    .buttonStyle(ThemedButtonStyle(prominent: true))
            }
        }
        .font(theme.bodyFont)
        .foregroundStyle(p.registerText.color)
        .padding(16).frame(width: 520)
        .themedSurface(.inspector)
        .onAppear {
            guard let c = category else { return }
            name = c.name
            symbolName = c.symbolName
            colorHex = c.colorHex.flatMap(Hex.parse)
        }
    }

    private func swatch(_ value: UInt32?) -> some View {
        Button { colorHex = value } label: {
            Circle()
                .fill(value.map { Color(hex: $0) } ?? theme.palette.registerSecondaryText.color.opacity(0.25))
                .overlay(Circle().strokeBorder(theme.accent.color, lineWidth: colorHex == value ? 2 : 0))
                .frame(width: 16, height: 16)
        }
        .buttonStyle(.plain)
        .help(value == nil ? "Couleur du parent ou du thème" : Hex.format(value!))
    }

    private func save() {
        do {
            let c: Category
            if let category {
                try CategoryStore.rename(category, to: name, context: context)
                c = category
            } else {
                c = try CategoryStore.create(name: name, parent: parent, context: context)
            }
            c.symbolName = symbolName
            c.colorHex = colorHex.map(Hex.format)
            try context.save()
            dismiss()
        } catch {
            context.rollback()
            self.error = error.localizedDescription
        }
    }
}
```

- [ ] **Step 5 : la feuille de suppression**

`MacMoney/Views/Categories/CategoryDeleteSheet.swift` :

```swift
import SwiftData
import SwiftUI

/// Suppression d'une catégorie : nombre d'opérations concernées, catégorie de remplacement.
struct CategoryDeleteSheet: View {
    var category: Category
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Environment(\.theme) private var theme
    @Query(sort: \Category.name) private var categories: [Category]
    @State private var replacement: Category?
    @State private var count = 0
    @State private var error: String?

    private var choices: [Category] {
        categories.filter { $0.persistentModelID != category.persistentModelID }.sorted { $0.path < $1.path }
    }

    var body: some View {
        let p = theme.palette
        VStack(alignment: .leading, spacing: 10) {
            ThemedTitle(text: "Supprimer « \(category.name) » ?")
            Text(count == 0 ? "Aucune opération n'utilise cette catégorie."
                 : "\(count) opération\(count > 1 ? "s utilisent" : " utilise") cette catégorie.")
            if count > 0 {
                Picker("Les reporter sur", selection: $replacement) {
                    Text("— Aucune catégorie —").tag(Category?.none)
                    ForEach(choices) { c in Label(c.path, systemImage: c.displaySymbol).tag(Optional(c)) }
                }
            }
            if !category.children.isEmpty {
                Text("Ses sous-catégories remontent d'un niveau.").foregroundStyle(p.registerSecondaryText.color)
            }
            Text("Une sauvegarde est faite avant la suppression.").foregroundStyle(p.registerSecondaryText.color)
            if let error { Text(error).foregroundStyle(p.debit.color) }
            HStack {
                Spacer()
                Button("Annuler") { dismiss() }.keyboardShortcut(.cancelAction).buttonStyle(ThemedButtonStyle())
                Button("Supprimer", role: .destructive, action: delete).buttonStyle(ThemedButtonStyle(prominent: true))
            }
        }
        .font(theme.bodyFont)
        .foregroundStyle(p.registerText.color)
        .padding(16).frame(width: 480)
        .themedSurface(.inspector)
        .onAppear { count = CategoryStore.usageCount(category, context: context) }
    }

    private func delete() {
        // Sauvegarde d'abord : sans elle, pas de suppression.
        if let store = context.container.configurations.first?.url, FileManager.default.fileExists(atPath: store.path) {
            do { try Backup.run(storeURL: store, reason: "avant-suppression-categorie") }
            catch { self.error = "Catégorie non supprimée : \(error.localizedDescription)"; return }
        }
        do {
            try CategoryStore.delete(category, replacement: replacement, context: context)
            // L'annulation viserait une catégorie disparue.
            context.undoManager?.removeAllActions()
            dismiss()
        } catch {
            self.error = error.localizedDescription
        }
    }
}
```

- [ ] **Step 6 : l'écran**

`MacMoney/Views/Categories/CategoriesView.swift` :

```swift
import SwiftData
import SwiftUI

/// Écran Catégories : arbre avec icônes, glisser-déposer pour ranger, menus pour créer, modifier, supprimer.
struct CategoriesView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.theme) private var theme
    @Query private var categories: [Category]
    @State private var collapsed: Set<PersistentIdentifier> = []
    @State private var counts: [PersistentIdentifier: Int] = [:]
    @State private var selection: PersistentIdentifier?
    @State private var editing: EditRequest?
    @State private var deleting: Category?
    @State private var error: String?

    struct EditRequest: Identifiable {
        var category: Category?
        var parent: Category?
        let id = UUID()
    }

    var body: some View {
        let p = theme.palette
        VStack(spacing: 0) {
            HStack {
                ThemedTitle(text: "Catégories")
                Spacer()
                Button("Nouvelle catégorie…") { editing = EditRequest(category: nil, parent: nil) }
                    .buttonStyle(ThemedButtonStyle(prominent: true))
            }
            .padding(12)
            rootDropZone
            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(CategoryTree.rows(categories, collapsed: collapsed)) { row in rowView(row) }
                }
            }
            ThemedStatusBar(cells: ["\(categories.count) catégories",
                                    "Glisser une catégorie sur une autre pour l'y ranger"])
        }
        .foregroundStyle(p.registerText.color)
        .background(PaperBackground())
        .onAppear { counts = CategoryStore.usageCounts(context: context) }
        .sheet(item: $editing, onDismiss: refresh) { r in CategoryEditorSheet(category: r.category, parent: r.parent) }
        .sheet(item: $deleting, onDismiss: refresh) { CategoryDeleteSheet(category: $0) }
        .alert("Erreur", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
            Button("OK") {}
        } message: { Text(error ?? "") }
    }

    /// Zone de dépôt « premier niveau ».
    private var rootDropZone: some View {
        Text("Déposer ici pour ranger au premier niveau")
            .font(theme.font(11))
            .foregroundStyle(theme.palette.registerSecondaryText.color)
            .frame(maxWidth: .infinity).padding(.vertical, 4)
            .background(theme.palette.paperAlt.color)
            .dropDestination(for: String.self) { tokens, _ in drop(tokens, into: nil) }
    }

    private func rowView(_ row: CategoryTree.Row) -> some View {
        let c = row.category
        let isSelected = selection == row.id
        return HStack(spacing: 6) {
            Group {
                if row.hasChildren {
                    Button { toggle(row.id) } label: {
                        Image(systemName: collapsed.contains(row.id) ? "chevron.right" : "chevron.down")
                            .font(.system(size: 10, weight: .bold)).frame(width: 14)
                    }
                    .buttonStyle(.plain)
                } else {
                    Color.clear.frame(width: 14)
                }
            }
            CategoryIconView(category: c, size: 13)
            Text(c.name).lineLimit(1)
            if c.kind == .income {
                Text("revenu").font(theme.font(10)).foregroundStyle(theme.palette.credit.color)
            }
            Spacer()
            Text("\(counts[row.id] ?? 0)").monospacedDigit().foregroundStyle(theme.palette.registerSecondaryText.color)
                .help("Opérations dans cette catégorie")
        }
        .font(theme.bodyFont)
        .padding(.leading, 12 + CGFloat(row.depth) * 18).padding(.trailing, 12)
        .padding(.vertical, 3 + theme.rowPadding)
        .background(isSelected ? theme.accent.color.opacity(0.25) : Color.clear)
        .contentShape(Rectangle())
        .onTapGesture(count: 2) { editing = EditRequest(category: c, parent: nil) }
        .onTapGesture { selection = row.id }
        .draggable(CategoryStore.token(c) ?? "")
        .dropDestination(for: String.self) { tokens, _ in drop(tokens, into: c) }
        .contextMenu {
            Button("Modifier…") { editing = EditRequest(category: c, parent: nil) }
            Button("Nouvelle sous-catégorie…") { editing = EditRequest(category: nil, parent: c) }
            if c.parent != nil { Button("Ranger au premier niveau") { move(c, to: nil) } }
            Divider()
            Button("Supprimer…", role: .destructive) { deleting = c }
        }
    }

    private func toggle(_ id: PersistentIdentifier) {
        if collapsed.contains(id) { collapsed.remove(id) } else { collapsed.insert(id) }
    }

    private func drop(_ tokens: [String], into parent: Category?) -> Bool {
        guard let token = tokens.first, let c = CategoryStore.category(token: token, context: context) else { return false }
        move(c, to: parent)
        return true
    }

    private func move(_ c: Category, to parent: Category?) {
        do { try CategoryStore.move(c, to: parent, context: context) } catch { self.error = error.localizedDescription }
        refresh()
    }

    private func refresh() { counts = CategoryStore.usageCounts(context: context) }
}
```

- [ ] **Step 7 : vérifier le succès**

Run : `scripts/test.sh -only-testing:MacMoneyTests/ScreenSmokeTests` → `TESTS OK`, puis `scripts/test.sh` → `TESTS OK`.

- [ ] **Step 8 : commit**

```bash
git add MacMoney/Views/Categories MacMoney/Views/MainWindow.swift MacMoneyTests/ScreenSmokeTests.swift
git commit -m "Catégories : écran Catégories (arbre, glisser-déposer, icône, couleur, suppression avec remplacement)

Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>"
```

---

### Task 8 : Documentation, version, essai

**Files :**
- Modify : `project.yml`, `CHANGELOG.md`, `README.md`, `docs/GUIDE-UTILISATEUR.md`, `docs/ARCHITECTURE.md`

- [ ] **Step 1 : version et documentation**

- `project.yml` : `MARKETING_VERSION: "2.2"`, `CURRENT_PROJECT_VERSION: "3"`.
- `CHANGELOG.md`, en tête sous `# Journal des versions` :

```markdown
## 2.2 — décembre 2026 — Catégories et icônes

- chaque catégorie a une icône, déduite de son nom (environ 150 mots-clés français) ou choisie parmi
  environ deux cents symboles, et une couleur facultative ; une sous-catégorie sans icône reprend celle
  de son parent ;
- icônes dans la colonne Catégorie du registre, à côté du champ catégorie et dans ses suggestions, et
  dans la feuille des ventilations ;
- nouvel écran **Catégories** : arbre repliable, nombre d'opérations, création, modification,
  rangement par glisser-déposer, suppression avec catégorie de remplacement (sauvegarde avant).
```

- `README.md` : après la phrase sur les comptes de crédit, ajouter « Catégories avec icônes (déduites du nom ou choisies) et couleurs, écran Catégories. »
- `docs/GUIDE-UTILISATEUR.md` : section `## Catégories`, avant `## Réglages (⌘,)` :

```markdown
## Catégories

Écran **Catégories** (barre latérale, sous Rapports) :

- l'arbre des catégories, repliable, avec pour chacune son icône et le nombre d'opérations qui
  l'utilisent ;
- **Nouvelle catégorie…** (bouton) ou, au clic droit sur une catégorie, **Nouvelle sous-catégorie…** ;
- **Modifier…** (double-clic ou clic droit) : nom, couleur, icône. « Automatique » laisse Mac Money
  choisir l'icône d'après le nom (« Carburant » → pompe à essence, « Électricité » → éclair…) ; sinon
  cherchez une icône par mot (« voiture », « santé »…) et cliquez-la. Une sous-catégorie sans icône ni
  couleur reprend celles de son parent ;
- **ranger** : glissez une catégorie sur une autre pour en faire une sous-catégorie, ou sur la bande
  « Déposer ici… » (ou clic droit « Ranger au premier niveau ») ;
- **Supprimer…** : indique combien d'opérations l'utilisent et propose de les reporter sur une autre
  catégorie (sinon elles restent sans catégorie) ; ses sous-catégories remontent d'un niveau. Une
  sauvegarde « avant-suppression-categorie » est faite d'abord.

Les icônes apparaissent aussi dans la colonne Catégorie du registre, à côté du champ catégorie de la
fiche et dans sa liste, et dans « Ventiler… ».
```

- `docs/ARCHITECTURE.md`, arborescence : sous `Logic/` ajouter
  `CategoryIcons.swift  mots-clés -> symbole`, `SymbolCatalog.swift  symboles proposés, recherche`,
  `CategoryTree.swift  arbre aplati` ; sous `Services/` ajouter `CategoryStore.swift  créer, renommer, déplacer, supprimer avec remplacement` ;
  sous `Views/` ajouter `Categories/  écran Catégories, feuilles d'édition et de suppression, CategoryIconView` et `Loans/  conditions du prêt, onglet Amortissement` s'il n'y figure pas. Dans « Sauvegardes », ajouter la suppression d'une catégorie aux opérations précédées d'une sauvegarde.

- [ ] **Step 2 : essai visuel sur données fictives**

Créer un test temporaire **non commité** `MacMoneyTests/ZZEssaiRenduTests.swift` (extension de `ScreenSmokeTests`) qui insère des catégories fictives (« Alimentation », « Maison › Électricité », « Maison › Gaz », « Transports › Carburant », « ULM », « Xyzzy », une catégorie de revenu « Salaire ») et quelques opérations, puis écrit en PNG dans `<scratchpad>/rendus/` les rendus de `CategoriesView`, `CategoryEditorSheet` (catégorie existante), `CategoryDeleteSheet` et `AccountDetailView`, en thème Livre coloré clair et sombre (`ThemedComponentsTests.render(...)` puis `representation(using: .png, properties: [:])`). Lancer `scripts/test.sh -only-testing:MacMoneyTests/ScreenSmokeTests/testZZRendus`, regarder les images (icônes justes, lisibles, couleurs), corriger si besoin, puis **supprimer le fichier de test**.

- [ ] **Step 3 : tests complets et commit**

Run : `scripts/test.sh` → `TESTS OK` ; `git status --short` ne doit pas montrer `ZZEssaiRenduTests.swift`.

```bash
git add project.yml CHANGELOG.md README.md docs/GUIDE-UTILISATEUR.md docs/ARCHITECTURE.md
git commit -m "Catégories : documentation, version 2.2

Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>"
```

- [ ] **Step 4 : installation — seulement avec l'accord de l'utilisateur.**
