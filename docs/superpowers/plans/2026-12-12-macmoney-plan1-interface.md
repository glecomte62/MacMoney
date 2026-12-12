# Mac Money 2026 — Plan 1 : nouvelle interface — Plan d'implémentation

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal :** remplacer l'interface Windows 95 de Comptes 95 par une fenêtre façon iCompta (comptes à gauche, registre, fiche en bas), habillée par trois thèmes (Livre coloré, Aqua, macOS) et personnalisable, sous le nom Mac Money 2026, en gardant tout le socle existant.

**Architecture :** le socle (`Models/`, `Logic/`, `Services/`, `Import/`) ne change presque pas : on ajoute trois champs à `Account`, une migration du dossier de données, et l'on extrait des vues la logique encore testable (`RegisterModel`, `AccountOrdering`, `SidebarModel`). Les couleurs vivent dans `Theme/` (palettes en hexadécimal testées pour le contraste, injectées par l'environnement SwiftUI), les réglages dans `Preferences/AppPreferences` (`@Observable` adossé à `UserDefaults`). Les vues nouvelles sont construites à côté des anciennes, puis branchées d'un coup à la tâche 15, qui supprime les vues Windows 95.

**Tech Stack :** Swift 5, SwiftUI (`NavigationSplitView`, `Table` + `TableColumnCustomization`, `.toolbar(id:)`, `Settings`), SwiftData, XCTest, XcodeGen, macOS 27.

**Spec :** `docs/superpowers/specs/2026-12-12-macmoney-design.md`.

**Règles constantes :**
- Données de test toujours fictives (noms contenant « fictif »), jamais de données réelles dans le dépôt ni dans les sorties.
- Après chaque tâche : `scripts/test.sh` doit finir par `TESTS OK`, puis commit.
- Messages de commit en français, terminés par la ligne `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>`.
- Pas de push, pas de création de dépôt GitHub sans accord de l'utilisateur.
- Branche : `plan1-socle` (on continue dessus).

---

## Structure des fichiers

Après le plan (dossier du code inchangé : `Documents/XCODE/COMPTES95`) :

```
project.yml                         nom MacMoney, bundle fr.glecomte.MacMoney, version 2.0
scripts/{build,install,make-dmg,test}.sh, LISEZ-MOI.txt   chemins MacMoney
MacMoney/
  MacMoneyApp.swift                 app, RootView (ouverture, migration, sauvegarde du jour), scène Réglages
  AppSettings.swift                 dossier de données (nouveau défaut + ancien réglage)
  Models/Models.swift               + Account.key, colorHex, symbolName
  Logic/                            Ledger, Money, … (inchangés)
    AccountOrdering.swift           NOUVEAU : ordre affiché et déplacement des comptes
    SidebarModel.swift              NOUVEAU : sections de la barre latérale, soldes
    RegisterModel.swift             NOUVEAU : lignes du registre, résumé, libellé de catégorie, filtre
    RegisterEntry.swift             + statut, moyen, mémo de ventilation, construction depuis une opération
  Services/
    DataLocation.swift              MacMoney.store
    DataMigration.swift             NOUVEAU : Comptes95.store → MacMoney.store
    AccountStore.swift              + assignMissingKeys
    Backup.swift                    copyDatabase devient interne
  Import/                           inchangé
  Theme/
    Hex.swift                       NOUVEAU : couleurs hexadécimales
    Contrast.swift                  NOUVEAU : rapport de contraste WCAG
    ThemePalette.swift              NOUVEAU : ThemeID, ThemePalette, ThemeStyle
    Themes.swift                    NOUVEAU : les six palettes (3 thèmes × clair/sombre)
    ResolvedTheme.swift             NOUVEAU : thème actif + environnement SwiftUI
    ThemedComponents.swift          NOUVEAU : boutons, champs, surfaces, papier, barre d'état
  Preferences/
    AppPreferences.swift            NOUVEAU : réglages persistés
  Views/
    MainWindow.swift                NOUVEAU : NavigationSplitView, barre d'outils, routage
    RegisterCommands.swift          NOUVEAU : ordres de la barre d'outils vers le registre
    Sidebar/SidebarView.swift       NOUVEAU
    Register/RegisterTable.swift    NOUVEAU
    Register/AccountDetailView.swift NOUVEAU : registre + fiche + barre d'état
    Register/TransactionInspector.swift NOUVEAU : fiche du bas
    Register/EntryFields.swift      NOUVEAU : PayeeField, CategoryField
    Register/SplitEditorSheet.swift NOUVEAU (remplace TransactionEditor)
    Register/ReconcileSheet.swift   réécrit (thème)
    Home/HomeView.swift             NOUVEAU (remplace Views/HomeView.swift)
    Accounts/AccountEditorSheet.swift NOUVEAU (remplace AccountsView)
    Import/ImportView.swift         réécrit (thème)
    Settings/AppearanceSettingsView.swift NOUVEAU
MacMoneyTests/                      tests renommés + nouveaux tests
```

Supprimés à la tâche 15 : `Views/Win95/`, `Views/MainView.swift`, `Views/HomeView.swift`, `Views/Accounts/AccountsView.swift`, `Views/Register/{RegisterView,RegisterRow,EntryLine,TransactionEditor}.swift`, `MacMoneyTests/Win95SmokeTests.swift`.

---

### Task 1 : Renommage en MacMoney

**Files :**
- Rename : `Comptes95/` → `MacMoney/`, `Comptes95Tests/` → `MacMoneyTests/`, `MacMoney/Comptes95App.swift` → `MacMoney/MacMoneyApp.swift`
- Modify : `project.yml`, `scripts/build.sh`, `scripts/install.sh`, `scripts/make-dmg.sh`, `scripts/test.sh`, `scripts/LISEZ-MOI.txt`, tous les `MacMoneyTests/*.swift` (`@testable import`), `MacMoney/MacMoneyApp.swift`, `MacMoneyTests/SmokeTests.swift`

- [ ] **Step 1 : déplacer les dossiers avec git**

```bash
cd "$HOME/Library/Mobile Documents/com~apple~CloudDocs/Documents/XCODE/COMPTES95"
git mv Comptes95 MacMoney
git mv Comptes95Tests MacMoneyTests
git mv MacMoney/Comptes95App.swift MacMoney/MacMoneyApp.swift
```

- [ ] **Step 2 : réécrire `project.yml`**

```yaml
name: MacMoney
options:
  bundleIdPrefix: fr.glecomte
  deploymentTarget:
    macOS: "27.0"
  createIntermediateGroups: true
settings:
  base:
    SWIFT_VERSION: "5.0"
    MARKETING_VERSION: "2.0"
    CURRENT_PROJECT_VERSION: "1"
    CODE_SIGN_STYLE: Manual
    CODE_SIGN_IDENTITY: "-"
    DEVELOPMENT_TEAM: ""
targets:
  MacMoney:
    type: application
    platform: macOS
    sources:
      - MacMoney
    settings:
      base:
        PRODUCT_BUNDLE_IDENTIFIER: fr.glecomte.MacMoney
        PRODUCT_NAME: MacMoney
        GENERATE_INFOPLIST_FILE: YES
        INFOPLIST_KEY_CFBundleDisplayName: "Mac Money 2026"
        INFOPLIST_KEY_LSApplicationCategoryType: public.app-category.finance
        INFOPLIST_KEY_NSHumanReadableCopyright: "© 2026 Guillaume LECOMTE"
        CFBundleDevelopmentRegion: fr
        DEVELOPMENT_LANGUAGE: fr
        ENABLE_APP_SANDBOX: NO
        ENABLE_HARDENED_RUNTIME: NO
        ASSETCATALOG_COMPILER_GLOBAL_ACCENT_COLOR_NAME: AccentColor
        ASSETCATALOG_COMPILER_APPICON_NAME: AppIcon
  MacMoneyTests:
    type: bundle.unit-test
    platform: macOS
    sources:
      - MacMoneyTests
    dependencies:
      - target: MacMoney
    settings:
      base:
        GENERATE_INFOPLIST_FILE: YES
        PRODUCT_BUNDLE_IDENTIFIER: fr.glecomte.MacMoneyTests
        TEST_HOST: "$(BUILT_PRODUCTS_DIR)/MacMoney.app/Contents/MacOS/MacMoney"
        BUNDLE_LOADER: "$(TEST_HOST)"
schemes:
  MacMoney:
    build:
      targets:
        MacMoney: all
        MacMoneyTests: [test]
    test:
      targets:
        - MacMoneyTests
```

- [ ] **Step 3 : scripts et LISEZ-MOI**

```bash
sed -i '' 's/Comptes95/MacMoney/g' scripts/build.sh scripts/install.sh scripts/make-dmg.sh scripts/test.sh
sed -i '' 's/"Comptes 95 \$VERSION"/"Mac Money 2026 $VERSION"/' scripts/make-dmg.sh
```

Contenu complet de `scripts/LISEZ-MOI.txt` :

```
Mac Money 2026 — comptes personnels
Créé par Guillaume LECOMTE

Installation : glisser MacMoney dans le dossier Applications.
Premier lancement : clic droit sur l'app > Ouvrir (app non signée).
Les données sont dans Documents/COMPTES/MacMoney (iCloud Drive).
Au premier lancement, la base de Comptes 95 (Documents/COMPTES/Comptes95) est copiée ;
l'ancien dossier n'est jamais supprimé.
```

Vérifier : `grep -n MacMoney scripts/*.sh` montre `MacMoney.xcodeproj`, `-scheme MacMoney`, `MacMoney-cli`, `MacMoney.app`.

- [ ] **Step 4 : imports des tests et nom de l'app**

```bash
sed -i '' 's/@testable import Comptes95/@testable import MacMoney/' MacMoneyTests/*.swift
sed -i '' 's/struct Comptes95App: App/struct MacMoneyApp: App/; s/Window("Comptes 95", id: "main")/Window("Mac Money 2026", id: "main")/' MacMoney/MacMoneyApp.swift
sed -i '' 's/Comptes95App.isRunningTests/MacMoneyApp.isRunningTests/' MacMoneyTests/SmokeTests.swift
```

Vérifier : `grep -rn "Comptes95App\|import Comptes95" MacMoney MacMoneyTests` ne renvoie rien.

- [ ] **Step 5 : lancer les tests**

Run : `scripts/test.sh`
Expected : `TESTS OK` (tous les tests existants passent sous le nouveau nom).

- [ ] **Step 6 : commit**

```bash
git add -A project.yml scripts MacMoney MacMoneyTests
git commit -m "Renommage en Mac Money 2026 (cible MacMoney, version 2.0)

Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>"
```

---

### Task 2 : Nouveau nom de base et migration depuis Comptes 95

**Files :**
- Modify : `MacMoney/Services/DataLocation.swift`, `MacMoney/Services/Backup.swift:740`, `MacMoney/AppSettings.swift`, `MacMoney/MacMoneyApp.swift`
- Create : `MacMoney/Services/DataMigration.swift`
- Test : `MacMoneyTests/DataMigrationTests.swift`

- [ ] **Step 1 : écrire les tests qui échouent**

`MacMoneyTests/DataMigrationTests.swift` :

```swift
import SQLite3
import XCTest
@testable import MacMoney

final class DataMigrationTests: XCTestCase {
    var dir: URL!

    override func setUpWithError() throws {
        dir = FileManager.default.temporaryDirectory.appendingPathComponent("mm-mig-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws { try? FileManager.default.removeItem(at: dir) }

    func makeLegacyStore(in folder: URL) throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        var db: OpaquePointer?
        XCTAssertEqual(sqlite3_open(folder.appendingPathComponent(DataMigration.legacyStoreFileName).path, &db), SQLITE_OK)
        XCTAssertEqual(sqlite3_exec(db, "CREATE TABLE t(v TEXT); INSERT INTO t VALUES('fictif');", nil, nil, nil), SQLITE_OK)
        sqlite3_close(db)
    }

    func readRow(_ url: URL) -> String? {
        var db: OpaquePointer?
        guard sqlite3_open_v2(url.path, &db, SQLITE_OPEN_READONLY, nil) == SQLITE_OK else { return nil }
        defer { sqlite3_close(db) }
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, "SELECT v FROM t", -1, &stmt, nil) == SQLITE_OK else { return nil }
        defer { sqlite3_finalize(stmt) }
        guard sqlite3_step(stmt) == SQLITE_ROW, let c = sqlite3_column_text(stmt, 0) else { return nil }
        return String(cString: c)
    }

    func testCopiesLegacyStoreAndKeepsOldFolder() throws {
        let legacy = dir.appendingPathComponent("Comptes95")
        let new = dir.appendingPathComponent("MacMoney")
        try makeLegacyStore(in: legacy)

        let outcome = try DataMigration.migrateIfNeeded(legacyFolder: legacy, newFolder: new)

        XCTAssertEqual(outcome, .migrated)
        XCTAssertEqual(readRow(DataLocation.storeURL(in: new)), "fictif")
        XCTAssertTrue(FileManager.default.fileExists(atPath: legacy.appendingPathComponent(DataMigration.legacyStoreFileName).path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: legacy.appendingPathComponent(DataMigration.noteFileName).path))
        let backups = try FileManager.default.contentsOfDirectory(atPath: legacy.appendingPathComponent(Backup.folderName).path)
        XCTAssertTrue(backups.contains { $0.hasSuffix("-avant-migration") })
        XCTAssertFalse(FileManager.default.fileExists(atPath: new.appendingPathComponent("MacMoney.store.tmp").path))
    }

    func testSecondRunDoesNothing() throws {
        let legacy = dir.appendingPathComponent("Comptes95")
        let new = dir.appendingPathComponent("MacMoney")
        try makeLegacyStore(in: legacy)
        _ = try DataMigration.migrateIfNeeded(legacyFolder: legacy, newFolder: new)
        XCTAssertEqual(try DataMigration.migrateIfNeeded(legacyFolder: legacy, newFolder: new), .alreadyMigrated)
    }

    func testNothingToDoWithoutLegacyStore() throws {
        let outcome = try DataMigration.migrateIfNeeded(legacyFolder: dir.appendingPathComponent("absent"),
                                                        newFolder: dir.appendingPathComponent("MacMoney"))
        XCTAssertEqual(outcome, .nothingToDo)
    }

    func testSameFolderRenamesByCopy() throws {
        let folder = dir.appendingPathComponent("Perso")
        try makeLegacyStore(in: folder)
        XCTAssertEqual(try DataMigration.migrateIfNeeded(legacyFolder: folder, newFolder: folder), .migrated)
        XCTAssertEqual(readRow(DataLocation.storeURL(in: folder)), "fictif")
        XCTAssertEqual(readRow(folder.appendingPathComponent(DataMigration.legacyStoreFileName)), "fictif")
    }

    func testStoreFileName() {
        XCTAssertEqual(DataLocation.storeFileName, "MacMoney.store")
    }
}
```

- [ ] **Step 2 : vérifier l'échec**

Run : `scripts/test.sh -only-testing:MacMoneyTests/DataMigrationTests`
Expected : échec de compilation, `cannot find 'DataMigration' in scope`.

- [ ] **Step 3 : implémenter**

Dans `MacMoney/Services/DataLocation.swift`, remplacer la ligne du nom :

```swift
    static let storeFileName = "MacMoney.store"
```

Dans `MacMoney/Services/Backup.swift`, rendre la copie interne (retirer `private`) :

```swift
    /// Copie cohérente via l'API de sauvegarde en ligne de SQLite (tient compte du journal WAL).
    static func copyDatabase(from source: URL, to destination: URL) throws {
```

Créer `MacMoney/Services/DataMigration.swift` :

```swift
import Foundation

/// Reprise de la base de Comptes 95 : copie cohérente vers `MacMoney.store`. L'ancienne base n'est jamais supprimée.
enum DataMigration {
    static let legacyStoreFileName = "Comptes95.store"
    static let noteFileName = "LISEZ-MOI-donnees-deplacees.txt"

    enum Outcome: Equatable { case nothingToDo, alreadyMigrated, migrated }

    static func migrateIfNeeded(legacyFolder: URL, newFolder: URL) throws -> Outcome {
        let fm = FileManager.default
        let newStore = DataLocation.storeURL(in: newFolder)
        if fm.fileExists(atPath: newStore.path) { return .alreadyMigrated }
        let legacyStore = legacyFolder.appendingPathComponent(legacyStoreFileName)
        guard fm.fileExists(atPath: legacyStore.path) else { return .nothingToDo }

        try Backup.run(storeURL: legacyStore, reason: "avant-migration")
        try fm.createDirectory(at: newFolder, withIntermediateDirectories: true)
        // Copie dans un fichier temporaire puis renommage : une copie interrompue ne passe jamais pour une base valide.
        let temp = newFolder.appendingPathComponent(DataLocation.storeFileName + ".tmp")
        try? fm.removeItem(at: temp)
        do {
            try Backup.copyDatabase(from: legacyStore, to: temp)
            try fm.moveItem(at: temp, to: newStore)
        } catch {
            try? fm.removeItem(at: temp)
            throw error
        }
        let note = """
        Les données de Comptes 95 ont été copiées vers :
        \(newStore.path)
        Mac Money 2026 utilise désormais cette copie. Ce dossier n'est plus utilisé ; \
        vous pouvez le supprimer à la main une fois Mac Money vérifié.
        """
        try? note.write(to: legacyFolder.appendingPathComponent(noteFileName), atomically: true, encoding: .utf8)
        return .migrated
    }
}
```

Réécrire `MacMoney/AppSettings.swift` :

```swift
import Foundation

enum AppSettings {
    private static let folderKey = "dataFolderPath"
    /// Domaine des préférences de Comptes 95 (ancien identifiant de l'app).
    private static let legacyDomain = "fr.glecomte.Comptes95"

    private static var comptes: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Mobile Documents/com~apple~CloudDocs/Documents/COMPTES", isDirectory: true)
    }

    static var defaultFolder: URL { comptes.appendingPathComponent("MacMoney", isDirectory: true) }

    /// Dossier choisi à la main dans Comptes 95, s'il y en avait un.
    static var legacyCustomFolder: URL? {
        UserDefaults(suiteName: legacyDomain)?.string(forKey: folderKey).map { URL(fileURLWithPath: $0, isDirectory: true) }
    }

    /// Où chercher l'ancienne base `Comptes95.store`.
    static var legacyFolder: URL { legacyCustomFolder ?? comptes.appendingPathComponent("Comptes95", isDirectory: true) }

    static var dataFolder: URL {
        get {
            UserDefaults.standard.string(forKey: folderKey).map { URL(fileURLWithPath: $0, isDirectory: true) }
                ?? legacyCustomFolder ?? defaultFolder
        }
        set { UserDefaults.standard.set(newValue.path, forKey: folderKey) }
    }
}
```

Dans `MacMoney/MacMoneyApp.swift`, fonction `open()` de `RootView`, insérer la migration avant la sauvegarde du jour :

```swift
    private func open() {
        do {
            // Reprise de la base Comptes 95 (copie ; l'ancienne reste intacte).
            _ = try DataMigration.migrateIfNeeded(legacyFolder: AppSettings.legacyFolder, newFolder: folder)
            // Sauvegarde du jour avant toute ouverture de la base ; un échec n'empêche pas l'ouverture.
            runDailyBackup()
            container = try DataLocation.openContainer(folder: folder)
            error = nil
        } catch {
            self.error = error.localizedDescription
        }
    }
```

- [ ] **Step 4 : vérifier**

Run : `scripts/test.sh`
Expected : `TESTS OK` (les 5 nouveaux tests passent ; `BackupTests` reste vert).

- [ ] **Step 5 : commit**

```bash
git add MacMoney/Services MacMoney/AppSettings.swift MacMoney/MacMoneyApp.swift MacMoneyTests/DataMigrationTests.swift
git commit -m "Base MacMoney.store et reprise de la base Comptes 95 (copie, ancienne intacte)

Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>"
```

---

### Task 3 : Clé, couleur et icône des comptes

**Files :**
- Modify : `MacMoney/Models/Models.swift` (classe `Account`), `MacMoney/Services/AccountStore.swift`, `MacMoney/MacMoneyApp.swift`
- Create : `MacMoney/Theme/Hex.swift`
- Test : `MacMoneyTests/AccountAppearanceTests.swift`

- [ ] **Step 1 : tests qui échouent**

`MacMoneyTests/AccountAppearanceTests.swift` :

```swift
import SwiftData
import SwiftUI
import XCTest
@testable import MacMoney

@MainActor
final class AccountAppearanceTests: XCTestCase {
    var ctx: ModelContext!

    override func setUp() async throws {
        let container = try ModelContainer(for: Schema(SchemaModels.all),
                                           configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        ctx = ModelContext(container)
    }

    func testNewAccountHasUniqueKey() {
        let a = Account(name: "A fictif", kind: .checking)
        let b = Account(name: "B fictif", kind: .checking)
        XCTAssertFalse(a.key.isEmpty)
        XCTAssertNotEqual(a.key, b.key)
    }

    func testAssignMissingKeys() throws {
        let a = Account(name: "A fictif", kind: .checking); ctx.insert(a)
        let b = Account(name: "B fictif", kind: .savings); ctx.insert(b)
        a.key = ""; b.key = ""
        try ctx.save()
        XCTAssertEqual(try AccountStore.assignMissingKeys(context: ctx), 2)
        XCTAssertFalse(a.key.isEmpty)
        XCTAssertNotEqual(a.key, b.key)
        XCTAssertEqual(try AccountStore.assignMissingKeys(context: ctx), 0)
    }

    func testDisplaySymbolAndColor() {
        let a = Account(name: "A fictif", kind: .savings, order: 1)
        XCTAssertEqual(a.displaySymbol, AccountKind.savings.symbol)
        XCTAssertEqual(a.displayColorHex, AccountPalette.defaults[1])
        a.symbolName = "car.fill"
        a.colorHex = "C0392B"
        XCTAssertEqual(a.displaySymbol, "car.fill")
        XCTAssertEqual(a.displayColorHex, 0xC0392B)
        a.colorHex = "pas une couleur"
        XCTAssertEqual(a.displayColorHex, AccountPalette.defaults[1])
    }

    func testHexParseAndFormat() {
        XCTAssertEqual(Hex.parse("2E86DE"), 0x2E86DE)
        XCTAssertEqual(Hex.parse("#2e86de"), 0x2E86DE)
        XCTAssertNil(Hex.parse("2E86D"))
        XCTAssertNil(Hex.parse("GG0000"))
        XCTAssertEqual(Hex.format(0x00A0FF), "00A0FF")
    }

    func testHexFromColorRoundTrip() {
        XCTAssertEqual(Hex.from(Color(hex: 0x2E86DE)), 0x2E86DE)
    }
}
```

- [ ] **Step 2 : vérifier l'échec**

Run : `scripts/test.sh -only-testing:MacMoneyTests/AccountAppearanceTests`
Expected : échec de compilation (`key`, `Hex`, `AccountPalette` inconnus).

- [ ] **Step 3 : implémenter**

Créer `MacMoney/Theme/Hex.swift` :

```swift
import AppKit
import SwiftUI

/// Couleurs « RRGGBB » (sRGB, sans transparence).
enum Hex {
    static func parse(_ text: String) -> UInt32? {
        var s = text.trimmingCharacters(in: .whitespaces)
        if s.hasPrefix("#") { s.removeFirst() }
        guard s.count == 6, s.allSatisfy(\.isHexDigit) else { return nil }
        return UInt32(s, radix: 16)
    }

    static func format(_ value: UInt32) -> String { String(format: "%06X", value & 0xFFFFFF) }

    static func from(_ color: Color) -> UInt32? {
        guard let c = NSColor(color).usingColorSpace(.sRGB) else { return nil }
        func byte(_ v: CGFloat) -> UInt32 { UInt32((min(max(v, 0), 1) * 255).rounded()) }
        return byte(c.redComponent) << 16 | byte(c.greenComponent) << 8 | byte(c.blueComponent)
    }
}

extension Color {
    init(hex: UInt32, opacity: Double = 1) {
        self.init(.sRGB, red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255, opacity: opacity)
    }
}

extension UInt32 {
    /// Couleur SwiftUI d'une valeur « 0xRRGGBB ».
    var color: Color { Color(hex: self) }
}

/// Couleurs proposées aux comptes ; un compte sans couleur choisie prend celle de son rang.
enum AccountPalette {
    static let defaults: [UInt32] = [
        0x2E86DE, 0xE67E22, 0x27AE60, 0x8E44AD, 0xC0392B, 0x16A085, 0xD4AC0D, 0x7F8C8D,
        0xE84393, 0x0984E3, 0x6C5CE7, 0x00B894,
    ]
}
```

Dans `MacMoney/Models/Models.swift`, classe `Account` : ajouter les propriétés après `var sourceID: String?` :

```swift
    /// Identifiant stable (préférences par compte, navigation). Rempli par `AccountStore.assignMissingKeys` pour les anciennes bases.
    var key: String = ""
    /// Couleur choisie « RRGGBB » ; nil = couleur automatique selon le rang.
    var colorHex: String?
    /// Symbole SF choisi ; nil = symbole du type de compte.
    var symbolName: String?
```

ajouter ces calculs après la propriété `kind` :

```swift
    var displaySymbol: String { symbolName ?? kind.symbol }

    var displayColorHex: UInt32 {
        colorHex.flatMap(Hex.parse) ?? AccountPalette.defaults[abs(order) % AccountPalette.defaults.count]
    }
```

et dans `init(name:kind:group:order:)`, ajouter en dernière ligne :

```swift
        self.key = UUID().uuidString
```

Dans `MacMoney/Services/AccountStore.swift`, ajouter dans l'enum :

```swift
    /// Donne une clé aux comptes qui n'en ont pas (bases créées avant Mac Money). Renvoie leur nombre.
    @discardableResult
    static func assignMissingKeys(context: ModelContext) throws -> Int {
        let missing = try context.fetch(FetchDescriptor<Account>(predicate: #Predicate { $0.key == "" }))
        guard !missing.isEmpty else { return 0 }
        for a in missing { a.key = UUID().uuidString }
        do { try context.save() } catch { context.rollback(); throw error }
        return missing.count
    }
```

Dans `MacMoney/MacMoneyApp.swift`, `open()` : après `container = try DataLocation.openContainer(folder: folder)`, ajouter :

```swift
            try AccountStore.assignMissingKeys(context: container!.mainContext)
```

- [ ] **Step 4 : vérifier**

Run : `scripts/test.sh`
Expected : `TESTS OK`.

- [ ] **Step 5 : commit**

```bash
git add MacMoney/Theme/Hex.swift MacMoney/Models/Models.swift MacMoney/Services/AccountStore.swift MacMoney/MacMoneyApp.swift MacMoneyTests/AccountAppearanceTests.swift
git commit -m "Comptes : clé stable, couleur et icône personnalisables

Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>"
```

---

### Task 4 : Ordre des comptes et modèle de la barre latérale

**Files :**
- Create : `MacMoney/Logic/AccountOrdering.swift`, `MacMoney/Logic/SidebarModel.swift`
- Test : `MacMoneyTests/AccountOrderingTests.swift`, `MacMoneyTests/SidebarModelTests.swift`

- [ ] **Step 1 : tests qui échouent**

`MacMoneyTests/AccountOrderingTests.swift` :

```swift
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
    }

    func testMoveToUngrouped() throws {
        let a = make("A", courants, 0), b = make("B", nil, 1)
        try AccountOrdering.move(a, before: b, into: nil, accounts: [a, b], groups: [courants, epargne], context: ctx)
        XCTAssertNil(a.group)
        XCTAssertEqual(names(AccountOrdering.displayed(accounts: [a, b], groups: [courants, epargne])), ["A", "B"])
        XCTAssertEqual([a.order, b.order], [0, 1])
    }
}
```

`MacMoneyTests/SidebarModelTests.swift` :

```swift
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
```

- [ ] **Step 2 : vérifier l'échec**

Run : `scripts/test.sh -only-testing:MacMoneyTests/AccountOrderingTests -only-testing:MacMoneyTests/SidebarModelTests`
Expected : échec de compilation (`AccountOrdering`, `SidebarModel` inconnus).

- [ ] **Step 3 : implémenter**

`MacMoney/Logic/AccountOrdering.swift` :

```swift
import Foundation
import SwiftData

/// Ordre d'affichage des comptes : groupes par ordre, puis comptes sans groupe ; dans chaque bloc, par ordre puis nom.
@MainActor
enum AccountOrdering {
    static func block(_ accounts: [Account], group: AccountGroup?) -> [Account] {
        let id = group?.persistentModelID
        return accounts.filter { $0.group?.persistentModelID == id }
            .sorted { ($0.order, $0.name) < ($1.order, $1.name) }
    }

    static func displayed(accounts: [Account], groups: [AccountGroup]) -> [Account] {
        groups.sorted { ($0.order, $0.name) < ($1.order, $1.name) }.flatMap { block(accounts, group: $0) }
            + block(accounts, group: nil)
    }

    /// Place `account` dans `group`, juste avant `target` (ou en fin de groupe si nil ou hors du groupe),
    /// puis renumérote tous les comptes dans l'ordre affiché.
    static func move(_ account: Account, before target: Account?, into group: AccountGroup?,
                     accounts: [Account], groups: [AccountGroup], context: ModelContext) throws {
        do {
            account.group = group
            let others = accounts.filter { $0.persistentModelID != account.persistentModelID }
            var targetBlock = block(others, group: group)
            if let target, let i = targetBlock.firstIndex(where: { $0.persistentModelID == target.persistentModelID }) {
                targetBlock.insert(account, at: i)
            } else {
                targetBlock.append(account)
            }
            let sortedGroups = groups.sorted { ($0.order, $0.name) < ($1.order, $1.name) }
            var ordered: [Account] = []
            for g in sortedGroups as [AccountGroup?] + [nil] {
                ordered += g?.persistentModelID == group?.persistentModelID ? targetBlock : block(others, group: g)
            }
            for (i, a) in ordered.enumerated() { a.order = i }
            try context.save()
        } catch {
            context.rollback()
            throw error
        }
    }
}
```

`MacMoney/Logic/SidebarModel.swift` :

```swift
import Foundation

@MainActor
enum SidebarModel {
    static let ungroupedID = "sans-groupe"
    static let ungroupedTitle = "Sans groupe"

    struct Section: Identifiable {
        var id: String
        var title: String
        var group: AccountGroup?
        var accounts: [Account]
    }

    /// Une section par groupe (même vide, pour pouvoir y déposer un compte), puis « Sans groupe » s'il n'est pas vide.
    static func sections(accounts: [Account], groups: [AccountGroup], showHidden: Bool) -> [Section] {
        let visible = showHidden ? accounts : accounts.filter { !$0.hidden }
        var result = groups.sorted { ($0.order, $0.name) < ($1.order, $1.name) }.map { g in
            Section(id: "groupe-\(g.persistentModelID.hashValue)", title: g.name, group: g,
                    accounts: AccountOrdering.block(visible, group: g))
        }
        let free = AccountOrdering.block(visible, group: nil)
        if !free.isEmpty { result.append(Section(id: ungroupedID, title: ungroupedTitle, group: nil, accounts: free)) }
        return result
    }

    /// Solde à la date du jour (opérations futures exclues).
    static func balance(_ account: Account, today: Date = Date()) -> Int {
        Ledger.summary(opening: account.openingBalanceCents, entries: account.transactions.map(\.ledgerEntry), today: today).today
    }
}
```

- [ ] **Step 4 : vérifier**

Run : `scripts/test.sh`
Expected : `TESTS OK`.

- [ ] **Step 5 : commit**

```bash
git add MacMoney/Logic/AccountOrdering.swift MacMoney/Logic/SidebarModel.swift MacMoneyTests/AccountOrderingTests.swift MacMoneyTests/SidebarModelTests.swift
git commit -m "Ordre des comptes et sections de la barre latérale

Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>"
```

---

### Task 5 : Modèle du registre

Extrait de `RegisterView` le calcul des lignes, du résumé et du libellé de catégorie ; ajoute la date de valeur, le rang et le filtre de recherche.

**Files :**
- Create : `MacMoney/Logic/RegisterModel.swift`
- Modify : `MacMoney/Views/Register/RegisterRow.swift` (retirer `RegisterRowData`), `MacMoney/Views/Register/RegisterView.swift` (`categoryLabel` délègue), `MacMoneyTests/TransactionStoreTests.swift`, `MacMoneyTests/IComptaImporterTests.swift`
- Test : `MacMoneyTests/RegisterModelTests.swift`

- [ ] **Step 1 : tests qui échouent**

`MacMoneyTests/RegisterModelTests.swift` :

```swift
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
}
```

- [ ] **Step 2 : vérifier l'échec**

Run : `scripts/test.sh -only-testing:MacMoneyTests/RegisterModelTests`
Expected : échec de compilation (`RegisterModel` inconnu, `order`/`valueDate` absents).

- [ ] **Step 3 : implémenter**

Créer `MacMoney/Logic/RegisterModel.swift` :

```swift
import Foundation
import Observation
import SwiftData

struct RegisterRowData: Identifiable, Equatable {
    var id: UUID
    var date: Date
    var number: String
    var payee: String
    var category: String
    var memo: String
    var amountCents: Int
    var status: TransactionStatus
    var balanceCents: Int
    var isPlanned: Bool
    var valueDate: Date? = nil
    /// Rang dans l'ordre du livre (date, ordre du jour) : tri par défaut du registre.
    var order: Int = 0
}

@MainActor @Observable
final class RegisterModel {
    private(set) var rows: [RegisterRowData] = []
    private(set) var byID: [UUID: Transaction] = [:]
    private(set) var summary = Ledger.Summary(final: 0, today: 0, cleared: 0, unclearedCount: 0)
    /// Incrémenté à chaque rechargement : la fiche du bas s'en sert pour relire une opération modifiée ailleurs.
    private(set) var revision = 0

    func reload(account: Account, context: ModelContext, today: Date = Date()) {
        let txs = account.transactions
        let entries = txs.map(\.ledgerEntry)
        let balances = Ledger.runningBalances(opening: account.openingBalanceCents, entries: entries)
        let lookup = Dictionary(txs.map { ($0.uid, $0) }, uniquingKeysWith: { a, _ in a })
        // Un seul chargement, limité aux groupes de virement de ce compte, pour trouver l'autre côté.
        let groupIDs = Set(txs.compactMap(\.transferGroupID))
        var peers: [UUID: [Transaction]] = [:]
        if !groupIDs.isEmpty {
            let ids = Array(groupIDs)
            let d = FetchDescriptor<Transaction>(predicate: #Predicate { t in
                t.transferGroupID != nil && ids.contains(t.transferGroupID!)
            })
            for t in (try? context.fetch(d)) ?? [] {
                if let g = t.transferGroupID { peers[g, default: []].append(t) }
            }
        }
        rows = Ledger.sorted(entries).enumerated().compactMap { i, e in
            guard let t = lookup[e.id] else { return nil }
            return RegisterRowData(id: t.uid, date: t.date, number: t.number.isEmpty ? t.method : t.number,
                                   payee: t.payee, category: Self.categoryLabel(t, peers: peers), memo: t.memo,
                                   amountCents: t.amountCents, status: t.status,
                                   balanceCents: balances[t.uid] ?? 0, isPlanned: t.isPlanned,
                                   valueDate: t.valueDate, order: i)
        }
        byID = lookup
        summary = Ledger.summary(opening: account.openingBalanceCents, entries: entries, today: today)
        revision += 1
    }

    /// « [Compte] » pour un virement (opération liée, ou ventilation unique dont l'autre côté est connu),
    /// « — Ventilée (n) — » pour plusieurs ventilations, sinon la catégorie.
    static func categoryLabel(_ t: Transaction, peers: [UUID: [Transaction]]) -> String {
        if let g = t.transferGroupID, let peer = peers[g]?.first(where: { $0.uid != t.uid }) {
            return "[\(peer.account?.name ?? "?")]"
        }
        let splits = t.orderedSplits
        if splits.count > 1 { return "— Ventilée (\(splits.count)) —" }
        if let other = splits.first?.transferAccount { return "[\(other.name)]" }
        return splits.first?.category?.path ?? ""
    }

    /// Recherche sans tenir compte des majuscules ni des accents, dans le bénéficiaire, la catégorie,
    /// le mémo, le numéro et le montant affiché.
    nonisolated static func filter(_ rows: [RegisterRowData], query: String) -> [RegisterRowData] {
        let q = query.trimmingCharacters(in: .whitespaces)
        guard !q.isEmpty else { return rows }
        let options: String.CompareOptions = [.caseInsensitive, .diacriticInsensitive]
        return rows.filter { r in
            [r.payee, r.category, r.memo, r.number, Money.format(abs(r.amountCents))]
                .contains { $0.range(of: q, options: options) != nil }
        }
    }
}
```

Dans `MacMoney/Views/Register/RegisterRow.swift`, supprimer entièrement la déclaration `struct RegisterRowData: Identifiable, Equatable { … }` (elle vit désormais dans `RegisterModel.swift`, avec des valeurs par défaut pour les deux nouveaux champs, donc `RegisterView` compile sans changement).

Dans `MacMoney/Views/Register/RegisterView.swift`, remplacer le corps de `categoryLabel` par une délégation :

```swift
    static func categoryLabel(_ t: Transaction, peers: [UUID: [Transaction]]) -> String {
        RegisterModel.categoryLabel(t, peers: peers)
    }
```

Les tests appellent désormais le modèle :

```bash
sed -i '' 's/RegisterView.categoryLabel/RegisterModel.categoryLabel/g' MacMoneyTests/TransactionStoreTests.swift MacMoneyTests/IComptaImporterTests.swift
```

- [ ] **Step 4 : vérifier**

Run : `scripts/test.sh`
Expected : `TESTS OK`.

- [ ] **Step 5 : commit**

```bash
git add MacMoney/Logic/RegisterModel.swift MacMoney/Views/Register MacMoneyTests
git commit -m "Modèle du registre : lignes, résumé, libellés et recherche hors des vues

Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>"
```

---

### Task 6 : Saisie d'une opération existante (RegisterEntry)

La fiche du bas modifie une opération simple avec les mêmes champs que la saisie : il faut construire un `RegisterEntry` depuis une opération et garder statut, moyen de paiement et mémo de ventilation.

**Files :**
- Modify : `MacMoney/Logic/RegisterEntry.swift`
- Test : `MacMoneyTests/RegisterEntryTests.swift` (ajouts en fin de classe)

- [ ] **Step 1 : tests qui échouent**

Lire d'abord `MacMoneyTests/RegisterEntryTests.swift` pour reprendre le nom de son contexte (`ctx`) et de ses comptes ; ajouter à la fin de la classe (en adaptant la création du contexte si la classe utilise une fonction `makeContext()`) :

```swift
    func testEntryFromSimpleTransactionRoundTrips() throws {
        let container = try ModelContainer(for: Schema(SchemaModels.all),
                                           configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        let c = ModelContext(container)
        let a = Account(name: "Courant fictif", kind: .checking); c.insert(a)
        let food = Category(name: "Alimentation"); c.insert(food)
        let t = Transaction(account: a, date: Day.make(2026, 12, 4), payee: "Épicerie fictive"); c.insert(t)
        t.setSplits([(-1_250, food, "pain")])
        t.number = "12"; t.method = "Bancontact"; t.memo = "samedi"; t.status = .cleared
        try c.save()

        let e = try XCTUnwrap(RegisterEntry.from(t, context: c))
        XCTAssertEqual(e.debit, "12,50")
        XCTAssertEqual(e.credit, "")
        XCTAssertEqual(e.category, "Alimentation")
        XCTAssertEqual(e.status, .cleared)
        XCTAssertEqual(e.splitMemo, "pain")

        let d = try e.draft(account: a, context: c)
        XCTAssertEqual(d.amountCents, -1_250)
        XCTAssertEqual(d.status, .cleared)
        XCTAssertEqual(d.method, "Bancontact")
        XCTAssertEqual(d.memo, "samedi")
        XCTAssertEqual(d.splits.first?.memo, "pain")
        XCTAssertEqual(d.splits.first?.category?.name, "Alimentation")
    }

    func testEntryFromLinkedTransferShowsAccount() throws {
        let container = try ModelContainer(for: Schema(SchemaModels.all),
                                           configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        let c = ModelContext(container)
        let a = Account(name: "Courant fictif", kind: .checking); c.insert(a)
        let b = Account(name: "Épargne fictive", kind: .savings); c.insert(b)
        let draft = TransactionDraft(date: Day.make(2026, 12, 4), payee: "Virement", number: "", method: "", memo: "",
                                     status: .none, splits: [.init(amountCents: 5_000, category: nil, memo: "")],
                                     transferAccount: b)
        let t = try TransactionStore.create(draft, in: a, context: c)
        let e = try XCTUnwrap(RegisterEntry.from(t, context: c))
        XCTAssertEqual(e.category, "[Épargne fictive]")
        XCTAssertEqual(e.credit, "50,00")
    }

    func testEntryFromSplitTransactionIsNil() throws {
        let container = try ModelContainer(for: Schema(SchemaModels.all),
                                           configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        let c = ModelContext(container)
        let a = Account(name: "Courant fictif", kind: .checking); c.insert(a)
        let t = Transaction(account: a, date: Day.make(2026, 12, 4), payee: "Ventilée fictive"); c.insert(t)
        t.setSplits([(-100, nil, ""), (-200, nil, "")])
        XCTAssertNil(RegisterEntry.from(t, context: c))
    }
```

Si `RegisterEntryTests.swift` n'importe pas `SwiftData`, ajouter `import SwiftData` en tête.

- [ ] **Step 2 : vérifier l'échec**

Run : `scripts/test.sh -only-testing:MacMoneyTests/RegisterEntryTests`
Expected : échec de compilation (`from`, `status`, `splitMemo` inconnus).

- [ ] **Step 3 : implémenter**

Dans `MacMoney/Logic/RegisterEntry.swift` :

1. Ajouter trois propriétés après `var credit: String` (avec valeurs par défaut : l'initialiseur existant reste valable) :

```swift
    var status: TransactionStatus = .none
    var method: String = ""
    /// Mémo de l'unique ventilation (conservé à la modification).
    var splitMemo: String = ""
```

2. Dans `draft(account:context:)`, remplacer le `return TransactionDraft(...)` final par :

```swift
        return TransactionDraft(date: date, payee: payee.trimmingCharacters(in: .whitespaces), number: number,
                                method: method, memo: memo, status: status,
                                splits: [.init(amountCents: amount, category: category, memo: splitMemo)],
                                transferAccount: transfer, pendingCategoryPath: pending)
```

3. Ajouter la construction depuis une opération :

```swift
    /// Saisie équivalente à une opération simple ; nil si elle est ventilée ou si c'est un virement non lié
    /// (ces cas se modifient dans la feuille des ventilations).
    @MainActor
    static func from(_ t: Transaction, context: ModelContext) -> RegisterEntry? {
        let splits = t.orderedSplits
        guard splits.count == 1, let split = splits.first else { return nil }
        let peer = try? TransactionStore.peer(of: t, context: context)
        let category: String
        if let other = peer?.account {
            category = "[\(other.name)]"
        } else if split.transferAccount != nil {
            return nil
        } else {
            category = split.category?.path ?? ""
        }
        let amount = t.amountCents
        return RegisterEntry(date: t.date, number: t.number, payee: t.payee, category: category, memo: t.memo,
                             debit: amount < 0 ? Money.format(-amount) : "",
                             credit: amount > 0 ? Money.format(amount) : "",
                             status: t.status, method: t.method, splitMemo: split.memo)
    }
```

- [ ] **Step 4 : vérifier**

Run : `scripts/test.sh`
Expected : `TESTS OK` (anciens tests de `RegisterEntry` compris : le statut par défaut reste `.none`).

- [ ] **Step 5 : commit**

```bash
git add MacMoney/Logic/RegisterEntry.swift MacMoneyTests/RegisterEntryTests.swift
git commit -m "Saisie : construction depuis une opération, statut et mémos conservés

Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>"
```

---

### Task 7 : Palettes des trois thèmes

**Files :**
- Create : `MacMoney/Theme/Contrast.swift`, `MacMoney/Theme/ThemePalette.swift`, `MacMoney/Theme/Themes.swift`
- Test : `MacMoneyTests/ThemeTests.swift`

- [ ] **Step 1 : tests qui échouent**

`MacMoneyTests/ThemeTests.swift` :

```swift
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
                check(p.sidebarSelectionText, p.sidebarSelection, 4.5, "sélection barre latérale")
                check(p.buttonText, p.buttonBottom, 4.5, "bouton")
                check(p.prominentText, p.prominentBottom, 4.5, "bouton principal")
                check(p.statusText, p.statusBackground, 4.5, "barre d'état")
                check(p.debit, p.paper, 3, "débit / papier")
                check(p.debit, p.paperAlt, 3, "débit / ligne alternée")
                check(p.credit, p.paper, 3, "crédit / papier")
                check(p.credit, p.paperAlt, 3, "crédit / ligne alternée")
            }
        }
    }

    func testThemesAreDistinct() {
        let papers = Set(ThemeID.allCases.map { $0.palette(dark: false).paper })
        XCTAssertEqual(papers.count, 3)
        XCTAssertNotEqual(ThemeID.ledger.palette(dark: false).paper, ThemeID.ledger.palette(dark: true).paper)
        XCTAssertTrue(ThemeID.ledger.style.paperMargin)
        XCTAssertFalse(ThemeID.modern.style.relief)
    }
}
```

- [ ] **Step 2 : vérifier l'échec**

Run : `scripts/test.sh -only-testing:MacMoneyTests/ThemeTests`
Expected : échec de compilation (`Contrast`, `ThemeID` inconnus).

- [ ] **Step 3 : implémenter**

`MacMoney/Theme/Contrast.swift` :

```swift
import Foundation

/// Rapport de contraste WCAG 2 entre deux couleurs « 0xRRGGBB ».
enum Contrast {
    static func luminance(_ hex: UInt32) -> Double {
        func channel(_ shift: UInt32) -> Double {
            let c = Double((hex >> shift) & 0xFF) / 255
            return c <= 0.03928 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * channel(16) + 0.7152 * channel(8) + 0.0722 * channel(0)
    }

    static func ratio(_ a: UInt32, _ b: UInt32) -> Double {
        let la = luminance(a), lb = luminance(b)
        return (max(la, lb) + 0.05) / (min(la, lb) + 0.05)
    }
}
```

`MacMoney/Theme/ThemePalette.swift` :

```swift
import SwiftUI

enum ThemeID: String, CaseIterable, Identifiable, Codable {
    case ledger, aqua, modern
    var id: String { rawValue }
    var label: String {
        switch self {
        case .ledger: "Livre coloré"
        case .aqua: "Aqua"
        case .modern: "macOS"
        }
    }
}

/// Toutes les couleurs d'un thème pour un mode (clair ou sombre), en « 0xRRGGBB ».
struct ThemePalette: Equatable {
    var windowBackground: UInt32
    var toolbarTop: UInt32
    var toolbarBottom: UInt32
    /// Barre d'outils foncée : icônes et textes clairs.
    var toolbarIsDark: Bool
    var sidebarTop: UInt32
    var sidebarBottom: UInt32
    var sidebarText: UInt32
    var sidebarSecondaryText: UInt32
    var sidebarSelection: UInt32
    var sidebarSelectionText: UInt32
    /// Liseré du compte sélectionné.
    var sidebarMark: UInt32
    var paper: UInt32
    var paperAlt: UInt32
    var paperLine: UInt32
    var paperMargin: UInt32
    var registerText: UInt32
    var registerSecondaryText: UInt32
    var inspectorTop: UInt32
    var inspectorBottom: UInt32
    var fieldBackground: UInt32
    var fieldBorder: UInt32
    var statusBackground: UInt32
    var statusText: UInt32
    var buttonTop: UInt32
    var buttonBottom: UInt32
    var buttonText: UInt32
    var buttonBorder: UInt32
    var prominentTop: UInt32
    var prominentBottom: UInt32
    var prominentText: UInt32
    var debit: UInt32
    var credit: UInt32
    var accent: UInt32
}

/// Formes et matières d'un thème (communes aux modes clair et sombre).
struct ThemeStyle: Equatable {
    var cornerRadius: CGFloat
    /// Dégradés, ombres portées et biseaux.
    var relief: Bool
    /// Champs creusés (ombre intérieure).
    var sunkenFields: Bool
    /// Marge rouge du registre « papier ».
    var paperMargin: Bool
    var titleDesign: Font.Design
}
```

`MacMoney/Theme/Themes.swift` (valeurs vérifiées : tous les contrôles de `ThemeTests` passent) :

```swift
import SwiftUI

extension ThemeID {
    func palette(dark: Bool) -> ThemePalette {
        switch (self, dark) {
        case (.ledger, false): .ledgerLight
        case (.ledger, true): .ledgerDark
        case (.aqua, false): .aquaLight
        case (.aqua, true): .aquaDark
        case (.modern, false): .modernLight
        case (.modern, true): .modernDark
        }
    }

    var style: ThemeStyle {
        switch self {
        case .ledger: ThemeStyle(cornerRadius: 4, relief: true, sunkenFields: true, paperMargin: true, titleDesign: .serif)
        case .aqua: ThemeStyle(cornerRadius: 11, relief: true, sunkenFields: true, paperMargin: false, titleDesign: .default)
        case .modern: ThemeStyle(cornerRadius: 6, relief: false, sunkenFields: false, paperMargin: false, titleDesign: .default)
        }
    }
}

extension ThemePalette {
    /// Livre coloré : cuir brun, colonne bleu nuit, papier crème à marge rouge.
    static let ledgerLight = ThemePalette(
        windowBackground: 0xF3EBD8, toolbarTop: 0x7C5434, toolbarBottom: 0x5B3A20, toolbarIsDark: true,
        sidebarTop: 0x2F4D6B, sidebarBottom: 0x243C55, sidebarText: 0xEAF2FB, sidebarSecondaryText: 0xA9BDD3,
        sidebarSelection: 0x3E6488, sidebarSelectionText: 0xEAF2FB, sidebarMark: 0xFFCC33,
        paper: 0xFFFDF6, paperAlt: 0xF7F0DE, paperLine: 0xE8DFC8, paperMargin: 0xE38B8B,
        registerText: 0x2B2B2B, registerSecondaryText: 0x6B5D48,
        inspectorTop: 0xEFE4CC, inspectorBottom: 0xE4D5B4, fieldBackground: 0xFFFDF6, fieldBorder: 0xA88A62,
        statusBackground: 0x5B3A20, statusText: 0xF9E7C4,
        buttonTop: 0xF9E7C4, buttonBottom: 0xE2C38E, buttonText: 0x3B2614, buttonBorder: 0x6B4A2B,
        prominentTop: 0x4C9F45, prominentBottom: 0x2E7D2A, prominentText: 0xFFFFFF,
        debit: 0xB02A1F, credit: 0x1F7A32, accent: 0x2E7D2A)

    /// « Papier de nuit ».
    static let ledgerDark = ThemePalette(
        windowBackground: 0x1E1812, toolbarTop: 0x4A3220, toolbarBottom: 0x2E1E12, toolbarIsDark: true,
        sidebarTop: 0x16263A, sidebarBottom: 0x0F1B2A, sidebarText: 0xE3ECF6, sidebarSecondaryText: 0x8FA5BE,
        sidebarSelection: 0x29405C, sidebarSelectionText: 0xE3ECF6, sidebarMark: 0xF2B705,
        paper: 0x2A2219, paperAlt: 0x312819, paperLine: 0x40352A, paperMargin: 0x8E3B3B,
        registerText: 0xEDE3D0, registerSecondaryText: 0xB4A58C,
        inspectorTop: 0x3A2F22, inspectorBottom: 0x30271C, fieldBackground: 0x221B14, fieldBorder: 0x6E5A40,
        statusBackground: 0x2E1E12, statusText: 0xE9D8B4,
        buttonTop: 0x6B5236, buttonBottom: 0x4E3A24, buttonText: 0xF6E8CC, buttonBorder: 0x2A1B0E,
        prominentTop: 0x3E8E38, prominentBottom: 0x2A6A26, prominentText: 0xFFFFFF,
        debit: 0xFF7B6E, credit: 0x6FD38A, accent: 0x4CAF50)

    /// Aqua : dégradés gris, boutons bombés, sélection bleue.
    static let aquaLight = ThemePalette(
        windowBackground: 0xECECEC, toolbarTop: 0xF6F6F6, toolbarBottom: 0xCFCFCF, toolbarIsDark: false,
        sidebarTop: 0xDFE7F1, sidebarBottom: 0xCBD7E6, sidebarText: 0x1D2733, sidebarSecondaryText: 0x5A6B80,
        sidebarSelection: 0x2F74D6, sidebarSelectionText: 0xFFFFFF, sidebarMark: 0x2F74D6,
        paper: 0xFFFFFF, paperAlt: 0xEDF3FC, paperLine: 0xE1E8F2, paperMargin: 0xE1E8F2,
        registerText: 0x222222, registerSecondaryText: 0x666666,
        inspectorTop: 0xF2F2F2, inspectorBottom: 0xDEDEDE, fieldBackground: 0xFFFFFF, fieldBorder: 0x999999,
        statusBackground: 0xE4E4E4, statusText: 0x333333,
        buttonTop: 0xFFFFFF, buttonBottom: 0xD9D9D9, buttonText: 0x1A1A1A, buttonBorder: 0x888888,
        prominentTop: 0x8FC1FF, prominentBottom: 0x1E5FBF, prominentText: 0xFFFFFF,
        debit: 0xC0392B, credit: 0x1E8A3C, accent: 0x2F74D6)

    static let aquaDark = ThemePalette(
        windowBackground: 0x2B2B2B, toolbarTop: 0x4A4A4A, toolbarBottom: 0x2E2E2E, toolbarIsDark: true,
        sidebarTop: 0x2A3340, sidebarBottom: 0x222A35, sidebarText: 0xE6ECF3, sidebarSecondaryText: 0x96A3B3,
        sidebarSelection: 0x2F74D6, sidebarSelectionText: 0xFFFFFF, sidebarMark: 0x5EA0F5,
        paper: 0x1F1F1F, paperAlt: 0x26303C, paperLine: 0x333333, paperMargin: 0x333333,
        registerText: 0xE8E8E8, registerSecondaryText: 0xA0A0A0,
        inspectorTop: 0x3A3A3A, inspectorBottom: 0x2F2F2F, fieldBackground: 0x1A1A1A, fieldBorder: 0x5A5A5A,
        statusBackground: 0x333333, statusText: 0xDDDDDD,
        buttonTop: 0x5A5A5A, buttonBottom: 0x3E3E3E, buttonText: 0xF0F0F0, buttonBorder: 0x1E1E1E,
        prominentTop: 0x5EA0F5, prominentBottom: 0x1E5FBF, prominentText: 0xFFFFFF,
        debit: 0xFF6B5E, credit: 0x5FD07A, accent: 0x5EA0F5)

    /// macOS actuel : plat, la couleur vient de l'accent.
    static let modernLight = ThemePalette(
        windowBackground: 0xFFFFFF, toolbarTop: 0xFAFAFA, toolbarBottom: 0xFAFAFA, toolbarIsDark: false,
        sidebarTop: 0xF2F2F5, sidebarBottom: 0xF2F2F5, sidebarText: 0x1D1D1F, sidebarSecondaryText: 0x6E6E73,
        sidebarSelection: 0xDCE9FF, sidebarSelectionText: 0x0A5BD8, sidebarMark: 0x0A84FF,
        paper: 0xFFFFFF, paperAlt: 0xF5F5F7, paperLine: 0xEFEFEF, paperMargin: 0xEFEFEF,
        registerText: 0x1D1D1F, registerSecondaryText: 0x6E6E73,
        inspectorTop: 0xFAFAFA, inspectorBottom: 0xFAFAFA, fieldBackground: 0xFFFFFF, fieldBorder: 0xD8D8D8,
        statusBackground: 0xF5F5F7, statusText: 0x3A3A3C,
        buttonTop: 0xFFFFFF, buttonBottom: 0xFFFFFF, buttonText: 0x1D1D1F, buttonBorder: 0xD8D8D8,
        prominentTop: 0x0066D6, prominentBottom: 0x0066D6, prominentText: 0xFFFFFF,
        debit: 0xD63B30, credit: 0x1F8A3A, accent: 0x0A84FF)

    static let modernDark = ThemePalette(
        windowBackground: 0x1E1E1E, toolbarTop: 0x2A2A2A, toolbarBottom: 0x2A2A2A, toolbarIsDark: true,
        sidebarTop: 0x252527, sidebarBottom: 0x252527, sidebarText: 0xF2F2F7, sidebarSecondaryText: 0x98989D,
        sidebarSelection: 0x0A3A70, sidebarSelectionText: 0xFFFFFF, sidebarMark: 0x0A84FF,
        paper: 0x1E1E1E, paperAlt: 0x262628, paperLine: 0x2F2F31, paperMargin: 0x2F2F31,
        registerText: 0xF2F2F7, registerSecondaryText: 0x98989D,
        inspectorTop: 0x2A2A2A, inspectorBottom: 0x2A2A2A, fieldBackground: 0x1A1A1A, fieldBorder: 0x3A3A3C,
        statusBackground: 0x262628, statusText: 0xD1D1D6,
        buttonTop: 0x3A3A3C, buttonBottom: 0x3A3A3C, buttonText: 0xF2F2F7, buttonBorder: 0x4A4A4C,
        prominentTop: 0x0060C8, prominentBottom: 0x0060C8, prominentText: 0xFFFFFF,
        debit: 0xFF6961, credit: 0x30D158, accent: 0x0A84FF)
}
```

- [ ] **Step 4 : vérifier**

Run : `scripts/test.sh`
Expected : `TESTS OK`.

- [ ] **Step 5 : commit**

```bash
git add MacMoney/Theme MacMoneyTests/ThemeTests.swift
git commit -m "Thèmes Livre coloré, Aqua et macOS (clair et sombre), contraste vérifié

Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>"
```

---

### Task 8 : Préférences

**Files :**
- Create : `MacMoney/Preferences/AppPreferences.swift`
- Test : `MacMoneyTests/AppPreferencesTests.swift`

- [ ] **Step 1 : tests qui échouent**

`MacMoneyTests/AppPreferencesTests.swift` :

```swift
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

    func testResolvedThemeUsesAccentOverride() {
        let p = AppPreferences(defaults: defaults)
        p.theme = .modern
        p.setAccentHex(0x123456, for: .modern)
        let t = p.resolvedTheme(dark: false)
        XCTAssertEqual(t.id, .modern)
        XCTAssertEqual(t.accent, 0x123456)
        XCTAssertEqual(p.resolvedTheme(dark: true).palette, ThemeID.modern.palette(dark: true))
    }
}
```

- [ ] **Step 2 : vérifier l'échec**

Run : `scripts/test.sh -only-testing:MacMoneyTests/AppPreferencesTests`
Expected : échec de compilation (`AppPreferences` inconnu).

- [ ] **Step 3 : implémenter**

Créer d'abord `MacMoney/Theme/ResolvedTheme.swift` (utilisé par `resolvedTheme(dark:)`) :

```swift
import SwiftUI

enum Density: String, CaseIterable, Identifiable {
    case compact, normal, comfortable
    var id: String { rawValue }
    var label: String {
        switch self {
        case .compact: "Compacte"
        case .normal: "Normale"
        case .comfortable: "Aérée"
        }
    }
    /// Marge verticale des lignes du registre et de la barre latérale.
    var rowPadding: CGFloat {
        switch self {
        case .compact: 1
        case .normal: 3
        case .comfortable: 6
        }
    }
}

/// Thème actif tel que les vues le lisent : palette du mode courant, formes, et réglages d'affichage.
struct ResolvedTheme: Equatable {
    var id: ThemeID
    var palette: ThemePalette
    var style: ThemeStyle
    var accent: UInt32
    var textScale: Double = 1
    var density: Density = .normal
    var alternatingRows: Bool = true

    static func make(_ id: ThemeID, dark: Bool, accent: UInt32? = nil, textScale: Double = 1,
                     density: Density = .normal, alternatingRows: Bool = true) -> ResolvedTheme {
        let palette = id.palette(dark: dark)
        return ResolvedTheme(id: id, palette: palette, style: id.style, accent: accent ?? palette.accent,
                             textScale: textScale, density: density, alternatingRows: alternatingRows)
    }

    static let fallback = make(.ledger, dark: false)

    func font(_ size: CGFloat, weight: Font.Weight = .regular, title: Bool = false) -> Font {
        .system(size: size * textScale, weight: weight, design: title ? style.titleDesign : .default)
    }

    var bodyFont: Font { font(12) }
    var rowPadding: CGFloat { density.rowPadding }
}

extension EnvironmentValues {
    @Entry var theme: ResolvedTheme = .fallback
}
```

Puis `MacMoney/Preferences/AppPreferences.swift` :

```swift
import Foundation
import Observation
import SwiftUI

enum Appearance: String, CaseIterable, Identifiable {
    case system, light, dark
    var id: String { rawValue }
    var label: String {
        switch self {
        case .system: "Comme le système"
        case .light: "Clair"
        case .dark: "Sombre"
        }
    }
    var colorScheme: ColorScheme? {
        switch self {
        case .system: nil
        case .light: .light
        case .dark: .dark
        }
    }
}

/// Réglages de personnalisation, enregistrés dans les préférences de l'app (jamais dans la base).
/// Une valeur illisible est remplacée par la valeur par défaut.
@MainActor @Observable
final class AppPreferences {
    static let textScaleRange = 0.85...1.4
    static let inspectorHeightRange = 120.0...600.0
    static let defaultInspectorHeight = 190.0

    private enum Key {
        static let theme = "theme", appearance = "appearance", density = "density", textScale = "textScale"
        static let alternatingRows = "alternatingRows", showSidebarBalances = "showSidebarBalances"
        static let showHiddenAccounts = "showHiddenAccounts", collapsedGroups = "collapsedGroups"
        static let inspectorVisible = "inspectorVisible", inspectorHeight = "inspectorHeight"
        static func accent(_ t: ThemeID) -> String { "accent.\(t.rawValue)" }
        static func columns(_ account: String) -> String { "columns.\(account)" }
    }

    @ObservationIgnored private let defaults: UserDefaults

    var theme: ThemeID { didSet { defaults.set(theme.rawValue, forKey: Key.theme) } }
    var appearance: Appearance { didSet { defaults.set(appearance.rawValue, forKey: Key.appearance) } }
    var density: Density { didSet { defaults.set(density.rawValue, forKey: Key.density) } }
    /// Bornée à la lecture ; les écrans ne proposent que des valeurs dans `textScaleRange`.
    var textScale: Double { didSet { defaults.set(textScale, forKey: Key.textScale) } }
    var alternatingRows: Bool { didSet { defaults.set(alternatingRows, forKey: Key.alternatingRows) } }
    var showSidebarBalances: Bool { didSet { defaults.set(showSidebarBalances, forKey: Key.showSidebarBalances) } }
    var showHiddenAccounts: Bool { didSet { defaults.set(showHiddenAccounts, forKey: Key.showHiddenAccounts) } }
    /// Titres des groupes repliés dans la barre latérale.
    var collapsedGroups: Set<String> { didSet { defaults.set(Array(collapsedGroups).sorted(), forKey: Key.collapsedGroups) } }
    var inspectorVisible: Bool { didSet { defaults.set(inspectorVisible, forKey: Key.inspectorVisible) } }
    /// Bornée à la lecture ; la poignée de la fiche passe par `clampedInspectorHeight`.
    var inspectorHeight: Double { didSet { defaults.set(inspectorHeight, forKey: Key.inspectorHeight) } }

    static func clampedInspectorHeight(_ value: Double) -> Double {
        min(max(value, inspectorHeightRange.lowerBound), inspectorHeightRange.upperBound)
    }
    /// Accent choisi par thème, « RRGGBB ».
    private var accents: [ThemeID: UInt32]

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        func double(_ key: String, _ fallback: Double) -> Double { defaults.object(forKey: key) == nil ? fallback : defaults.double(forKey: key) }
        func bool(_ key: String, _ fallback: Bool) -> Bool { defaults.object(forKey: key) == nil ? fallback : defaults.bool(forKey: key) }
        theme = defaults.string(forKey: Key.theme).flatMap(ThemeID.init(rawValue:)) ?? .ledger
        appearance = defaults.string(forKey: Key.appearance).flatMap(Appearance.init(rawValue:)) ?? .system
        density = defaults.string(forKey: Key.density).flatMap(Density.init(rawValue:)) ?? .normal
        textScale = min(max(double(Key.textScale, 1), Self.textScaleRange.lowerBound), Self.textScaleRange.upperBound)
        alternatingRows = bool(Key.alternatingRows, true)
        showSidebarBalances = bool(Key.showSidebarBalances, true)
        showHiddenAccounts = bool(Key.showHiddenAccounts, false)
        collapsedGroups = Set(defaults.stringArray(forKey: Key.collapsedGroups) ?? [])
        inspectorVisible = bool(Key.inspectorVisible, true)
        inspectorHeight = Self.clampedInspectorHeight(double(Key.inspectorHeight, Self.defaultInspectorHeight))
        var a: [ThemeID: UInt32] = [:]
        for t in ThemeID.allCases { if let v = defaults.string(forKey: Key.accent(t)).flatMap(Hex.parse) { a[t] = v } }
        accents = a
    }

    func accentHex(for theme: ThemeID) -> UInt32? { accents[theme] }

    func setAccentHex(_ value: UInt32?, for theme: ThemeID) {
        accents[theme] = value
        if let value { defaults.set(Hex.format(value), forKey: Key.accent(theme)) } else { defaults.removeObject(forKey: Key.accent(theme)) }
    }

    func columnCustomization(forAccount key: String) -> TableColumnCustomization<RegisterRowData> {
        guard let data = defaults.data(forKey: Key.columns(key)),
              let value = try? JSONDecoder().decode(TableColumnCustomization<RegisterRowData>.self, from: data) else {
            return TableColumnCustomization()
        }
        return value
    }

    func setColumnCustomization(_ value: TableColumnCustomization<RegisterRowData>, forAccount key: String) {
        if let data = try? JSONEncoder().encode(value) { defaults.set(data, forKey: Key.columns(key)) }
    }

    func resolvedTheme(dark: Bool) -> ResolvedTheme {
        .make(theme, dark: dark, accent: accents[theme], textScale: textScale, density: density, alternatingRows: alternatingRows)
    }
}
```

- [ ] **Step 4 : vérifier**

Run : `scripts/test.sh`
Expected : `TESTS OK`.

- [ ] **Step 5 : commit**

```bash
git add MacMoney/Preferences MacMoney/Theme/ResolvedTheme.swift MacMoneyTests/AppPreferencesTests.swift
git commit -m "Préférences : thème, apparence, accent, densité, colonnes par compte

Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>"
```

---

### Task 9 : Composants habillés par le thème

**Files :**
- Create : `MacMoney/Theme/ThemedComponents.swift`
- Test : `MacMoneyTests/ThemedComponentsTests.swift`

- [ ] **Step 1 : test de rendu qui échoue**

`MacMoneyTests/ThemedComponentsTests.swift` :

```swift
import SwiftUI
import XCTest
@testable import MacMoney

@MainActor
final class ThemedComponentsTests: XCTestCase {
    static func render(_ view: some View, size: CGSize = CGSize(width: 700, height: 320)) -> NSBitmapImageRep? {
        let host = NSHostingView(rootView: view.frame(width: size.width, height: size.height))
        host.frame = NSRect(origin: .zero, size: size)
        host.layoutSubtreeIfNeeded()
        guard let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds) else { return nil }
        host.cacheDisplay(in: host.bounds, to: rep)
        return rep
    }

    static var allThemes: [ResolvedTheme] {
        ThemeID.allCases.flatMap { id in [false, true].map { ResolvedTheme.make(id, dark: $0) } }
    }

    func testComponentsRenderInEveryTheme() {
        for theme in Self.allThemes {
            let view = VStack(spacing: 0) {
                HStack {
                    Button("Annuler") {}.buttonStyle(ThemedButtonStyle())
                    Button("Enregistrer") {}.buttonStyle(ThemedButtonStyle(prominent: true))
                    ThemedField(placeholder: "Bénéficiaire", text: .constant("Fictif"))
                }
                .padding(8).frame(maxWidth: .infinity).themedSurface(.inspector)
                Text("Registre").frame(maxWidth: .infinity, maxHeight: .infinity).background(PaperBackground())
                ThemedStatusBar(cells: ["Pointé : 1,00 €", "Solde : 2,00 €"])
            }
            .environment(\.theme, theme)
            XCTAssertNotNil(Self.render(view), "\(theme.id) \(theme.palette == theme.id.palette(dark: true) ? "sombre" : "clair")")
        }
    }

    func testPaperColorIsDrawn() throws {
        let theme = ResolvedTheme.make(.ledger, dark: false)
        let rep = try XCTUnwrap(Self.render(PaperBackground().environment(\.theme, theme), size: CGSize(width: 80, height: 40)))
        let c = try XCTUnwrap(rep.colorAt(x: 60, y: 20)?.usingColorSpace(.sRGB))
        XCTAssertEqual(c.redComponent, 0xFF / 255.0, accuracy: 0.03)
        XCTAssertEqual(c.blueComponent, 0xF6 / 255.0, accuracy: 0.03)
    }
}
```

- [ ] **Step 2 : vérifier l'échec**

Run : `scripts/test.sh -only-testing:MacMoneyTests/ThemedComponentsTests`
Expected : échec de compilation (`ThemedButtonStyle`, `ThemedField`, `PaperBackground`, `ThemedStatusBar` inconnus).

- [ ] **Step 3 : implémenter**

`MacMoney/Theme/ThemedComponents.swift` :

```swift
import SwiftUI

extension ResolvedTheme {
    func gradient(_ top: UInt32, _ bottom: UInt32) -> LinearGradient {
        LinearGradient(colors: [top.color, (style.relief ? bottom : top).color], startPoint: .top, endPoint: .bottom)
    }
    var toolbarGradient: LinearGradient { gradient(palette.toolbarTop, palette.toolbarBottom) }
    var sidebarGradient: LinearGradient { gradient(palette.sidebarTop, palette.sidebarBottom) }
}

/// Bouton du thème : bombé (dégradé, bordure, ombre) ou plat selon `style.relief`.
struct ThemedButtonStyle: ButtonStyle {
    var prominent = false
    @Environment(\.theme) private var theme
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        let p = theme.palette
        let shape = RoundedRectangle(cornerRadius: theme.style.cornerRadius, style: .continuous)
        configuration.label
            .font(theme.font(12, weight: prominent ? .semibold : .regular))
            .foregroundStyle((prominent ? p.prominentText : p.buttonText).color)
            .padding(.horizontal, 12).padding(.vertical, 4)
            .background(shape.fill(prominent ? theme.gradient(p.prominentTop, p.prominentBottom)
                                             : theme.gradient(p.buttonTop, p.buttonBottom)))
            .overlay(shape.strokeBorder((prominent ? p.prominentBottom : p.buttonBorder).color, lineWidth: 1))
            .overlay(shape.fill(Color.black.opacity(configuration.isPressed ? 0.15 : 0)))
            .shadow(color: .black.opacity(theme.style.relief && !configuration.isPressed ? 0.3 : 0), radius: 1, y: 1)
            .opacity(isEnabled ? 1 : 0.45)
    }
}

/// Champ de saisie du thème (creusé ou plat).
struct ThemedField: View {
    var placeholder: String
    @Binding var text: String
    var alignment: TextAlignment = .leading
    @Environment(\.theme) private var theme

    var body: some View {
        TextField(placeholder, text: $text)
            .textFieldStyle(.plain)
            .font(theme.bodyFont)
            .foregroundStyle(theme.palette.registerText.color)
            .multilineTextAlignment(alignment)
            .padding(.horizontal, 5).padding(.vertical, 3)
            .themedFieldBackground()
    }
}

extension View {
    /// Fond, bordure et ombre intérieure d'un champ du thème.
    func themedFieldBackground() -> some View { modifier(FieldBackground()) }

    func themedSurface(_ surface: Surface) -> some View { modifier(SurfaceBackground(surface: surface)) }
}

private struct FieldBackground: ViewModifier {
    @Environment(\.theme) private var theme

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: min(theme.style.cornerRadius, 5), style: .continuous)
        content
            .background(shape.fill(theme.palette.fieldBackground.color))
            .overlay(shape.strokeBorder(theme.palette.fieldBorder.color, lineWidth: 1))
            .overlay(alignment: .top) {
                if theme.style.sunkenFields {
                    LinearGradient(colors: [.black.opacity(0.18), .clear], startPoint: .top, endPoint: .bottom)
                        .frame(height: 3).clipShape(shape).allowsHitTesting(false)
                }
            }
    }
}

enum Surface { case inspector, window }

private struct SurfaceBackground: ViewModifier {
    var surface: Surface
    @Environment(\.theme) private var theme

    func body(content: Content) -> some View {
        let p = theme.palette
        switch surface {
        case .inspector:
            content
                .background(theme.gradient(p.inspectorTop, p.inspectorBottom))
                .overlay(alignment: .top) { Rectangle().fill(p.fieldBorder.color).frame(height: theme.style.relief ? 2 : 1) }
        case .window:
            content.background(p.windowBackground.color)
        }
    }
}

/// Fond du registre : papier, et marge rouge (double trait) pour le thème Livre coloré.
struct PaperBackground: View {
    @Environment(\.theme) private var theme

    var body: some View {
        theme.palette.paper.color
            .overlay(alignment: .leading) {
                if theme.style.paperMargin {
                    HStack(spacing: 2) {
                        Rectangle().fill(theme.palette.paperMargin.color).frame(width: 1)
                        Rectangle().fill(theme.palette.paperMargin.color).frame(width: 1)
                    }
                    .padding(.leading, 3)
                }
            }
    }
}

struct ThemedStatusBar: View {
    var cells: [String]
    var trailing: AnyView? = nil
    @Environment(\.theme) private var theme

    var body: some View {
        HStack(spacing: 16) {
            ForEach(Array(cells.enumerated()), id: \.offset) { _, text in
                Text(text).monospacedDigit().lineLimit(1)
            }
            Spacer()
            if let trailing { trailing }
        }
        .font(theme.font(11))
        .foregroundStyle(theme.palette.statusText.color)
        .padding(.horizontal, 10).padding(.vertical, 4)
        .background(theme.palette.statusBackground.color)
    }
}

/// Titre d'écran dans le style du thème (empattements pour le Livre coloré).
struct ThemedTitle: View {
    var text: String
    @Environment(\.theme) private var theme

    var body: some View {
        Text(text).font(theme.font(17, weight: .semibold, title: true)).foregroundStyle(theme.palette.registerText.color)
    }
}
```

- [ ] **Step 4 : vérifier**

Run : `scripts/test.sh`
Expected : `TESTS OK`.

- [ ] **Step 5 : commit**

```bash
git add MacMoney/Theme/ThemedComponents.swift MacMoneyTests/ThemedComponentsTests.swift
git commit -m "Composants habillés par le thème : boutons, champs, surfaces, papier, barre d'état

Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>"
```

---

### Task 10 : Barre latérale

**Files :**
- Create : `MacMoney/Views/Sidebar/SidebarView.swift`, `MacMoney/Views/MainWindow.swift` (uniquement l'enum `Destination` pour l'instant)
- Test : `MacMoneyTests/ScreenSmokeTests.swift`

- [ ] **Step 1 : test de rendu qui échoue**

`MacMoneyTests/ScreenSmokeTests.swift` :

```swift
import SwiftData
import SwiftUI
import XCTest
@testable import MacMoney

@MainActor
final class ScreenSmokeTests: XCTestCase {
    var container: ModelContainer!
    var prefs: AppPreferences!
    var suite: String!

    override func setUp() async throws {
        container = try ModelContainer(for: Schema(SchemaModels.all),
                                       configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        suite = "mm-smoke-\(UUID().uuidString)"
        prefs = AppPreferences(defaults: UserDefaults(suiteName: suite)!)
        let ctx = container.mainContext
        let g = AccountGroup(name: "Courants fictifs", order: 0); ctx.insert(g)
        let a = Account(name: "Courant fictif", kind: .checking, group: g, order: 0); ctx.insert(a)
        let s = Account(name: "Épargne fictive", kind: .savings, group: nil, order: 1); ctx.insert(s)
        let food = Category(name: "Alimentation"); ctx.insert(food)
        let t = Transaction(account: a, date: Day.make(2026, 12, 2), payee: "Boulangerie fictive"); ctx.insert(t)
        t.setSplits([(-640, food, "")])
        try ctx.save()
    }

    override func tearDown() async throws { UserDefaults().removePersistentDomain(forName: suite) }

    var firstAccount: Account { try! container.mainContext.fetch(FetchDescriptor<Account>(sortBy: [SortDescriptor(\.order)])).first! }

    func renderInEveryTheme(_ make: () -> some View, size: CGSize = CGSize(width: 1000, height: 640)) {
        for theme in ThemedComponentsTests.allThemes {
            let view = make()
                .environment(prefs)
                .environment(\.theme, theme)
                .modelContainer(container)
            XCTAssertNotNil(ThemedComponentsTests.render(view, size: size), "\(theme.id)")
        }
    }

    func testSidebarRenders() {
        renderInEveryTheme({ SidebarView(destination: .constant(.home), onEditAccount: { _ in }, onNewAccount: {}) },
                           size: CGSize(width: 260, height: 600))
    }
}
```

- [ ] **Step 2 : vérifier l'échec**

Run : `scripts/test.sh -only-testing:MacMoneyTests/ScreenSmokeTests`
Expected : échec de compilation (`SidebarView`, `Destination` inconnus).

- [ ] **Step 3 : implémenter**

Créer `MacMoney/Views/MainWindow.swift` avec, pour l'instant, seulement :

```swift
import SwiftData
import SwiftUI

/// Ce qu'affiche la partie droite de la fenêtre.
enum Destination: Hashable {
    case home, account(String), importer, fixedCharges, scheduled, budget, reports

    var title: String {
        switch self {
        case .home: "Accueil"
        case .account: "Compte"
        case .importer: "Importer"
        case .fixedCharges: "Charges fixes"
        case .scheduled: "Échéances"
        case .budget: "Budget"
        case .reports: "Rapports"
        }
    }

    var symbol: String {
        switch self {
        case .home: "house.fill"
        case .account: "building.columns.fill"
        case .importer: "tray.and.arrow.down.fill"
        case .fixedCharges: "pin.fill"
        case .scheduled: "calendar"
        case .budget: "chart.bar.fill"
        case .reports: "chart.pie.fill"
        }
    }

    /// Écrans construits dans ce plan ; les autres arrivent avec les plans suivants.
    var isAvailable: Bool {
        switch self {
        case .home, .account, .importer: true
        default: false
        }
    }

    static let navigation: [Destination] = [.home, .fixedCharges, .scheduled, .budget, .reports]
}
```

Créer `MacMoney/Views/Sidebar/SidebarView.swift` :

```swift
import SwiftData
import SwiftUI

struct SidebarView: View {
    @Binding var destination: Destination
    var onEditAccount: (Account) -> Void
    var onNewAccount: () -> Void
    @Environment(\.modelContext) private var context
    @Environment(\.theme) private var theme
    @Environment(AppPreferences.self) private var prefs
    @Query(sort: [SortDescriptor(\Account.order), SortDescriptor(\Account.name)]) private var accounts: [Account]
    @Query(sort: \AccountGroup.order) private var groups: [AccountGroup]
    @State private var renaming: AccountGroup?
    @State private var newName = ""
    @State private var error: String?

    var body: some View {
        let p = theme.palette
        ScrollView {
            VStack(alignment: .leading, spacing: 2) {
                ForEach(Destination.navigation, id: \.self) { d in navRow(d) }
                Divider().overlay(p.sidebarSecondaryText.color.opacity(0.4)).padding(.vertical, 6)
                ForEach(SidebarModel.sections(accounts: accounts, groups: groups, showHidden: prefs.showHiddenAccounts)) { section in
                    sectionView(section)
                }
                if let error { Text(error).font(theme.font(11)).foregroundStyle(p.debit.color).padding(6) }
            }
            .padding(8)
        }
        .background(theme.sidebarGradient)
        .contextMenu {
            Button("Nouveau compte…", action: onNewAccount)
            Button("Nouveau groupe") { addGroup() }
        }
        .alert("Renommer le groupe", isPresented: Binding(get: { renaming != nil }, set: { if !$0 { renaming = nil } })) {
            TextField("Nom", text: $newName)
            Button("Annuler", role: .cancel) { renaming = nil }
            Button("Renommer") { rename() }
        }
    }

    private func navRow(_ d: Destination) -> some View {
        let p = theme.palette
        let selected = destination == d
        return Button { destination = d } label: {
            HStack(spacing: 8) {
                Image(systemName: d.symbol).frame(width: 18)
                Text(d.title)
                Spacer()
            }
            .font(theme.font(13, weight: selected ? .semibold : .regular))
            .foregroundStyle((selected ? p.sidebarSelectionText : p.sidebarText).color)
            .padding(.vertical, 3 + theme.rowPadding).padding(.horizontal, 8)
            .background(selectionBackground(selected))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!d.isAvailable)
        .opacity(d.isAvailable ? 1 : 0.45)
        .help(d.isAvailable ? d.title : "\(d.title) : arrive dans une prochaine étape")
    }

    @ViewBuilder private func sectionView(_ section: SidebarModel.Section) -> some View {
        let p = theme.palette
        let collapsed = prefs.collapsedGroups.contains(section.title)
        Button {
            if collapsed { prefs.collapsedGroups.remove(section.title) } else { prefs.collapsedGroups.insert(section.title) }
        } label: {
            HStack(spacing: 4) {
                Image(systemName: collapsed ? "chevron.right" : "chevron.down").font(.system(size: 9, weight: .bold))
                Text(section.title.uppercased()).font(theme.font(10, weight: .semibold))
                Spacer()
            }
            .foregroundStyle(p.sidebarSecondaryText.color)
            .padding(.top, 8).padding(.horizontal, 4)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .dropDestination(for: String.self) { keys, _ in drop(keys, before: nil, into: section.group) }
        .contextMenu {
            if let g = section.group {
                Button("Renommer…") { newName = g.name; renaming = g }
                Button("Supprimer le groupe", role: .destructive) { deleteGroup(g) }
            }
            Button("Nouveau groupe") { addGroup() }
        }
        if !collapsed {
            ForEach(section.accounts) { a in accountRow(a, group: section.group) }
        }
    }

    private func accountRow(_ a: Account, group: AccountGroup?) -> some View {
        let p = theme.palette
        let selected = destination == .account(a.key)
        let balance = SidebarModel.balance(a)
        return Button { destination = .account(a.key) } label: {
            HStack(spacing: 7) {
                Circle().fill(a.displayColorHex.color).frame(width: 9, height: 9)
                Image(systemName: a.displaySymbol).frame(width: 16)
                Text(a.name).lineLimit(1).italic(a.hidden)
                Spacer(minLength: 4)
                if prefs.showSidebarBalances {
                    Text(Money.format(balance)).monospacedDigit()
                        .foregroundStyle(balance < 0 ? p.debit.color : (selected ? p.sidebarSelectionText : p.sidebarSecondaryText).color)
                }
            }
            .font(theme.font(12, weight: selected ? .semibold : .regular))
            .foregroundStyle((selected ? p.sidebarSelectionText : p.sidebarText).color)
            .padding(.vertical, 2 + theme.rowPadding).padding(.horizontal, 8)
            .background(selectionBackground(selected))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .draggable(a.key)
        .dropDestination(for: String.self) { keys, _ in drop(keys, before: a, into: group) }
        .contextMenu {
            Button("Modifier…") { onEditAccount(a) }
            Button(a.hidden ? "Afficher" : "Cacher") { a.hidden.toggle(); save() }
            Divider()
            Button("Nouveau compte…", action: onNewAccount)
        }
    }

    /// Fond de la ligne sélectionnée, avec le liseré du thème à gauche.
    @ViewBuilder private func selectionBackground(_ selected: Bool) -> some View {
        if selected {
            RoundedRectangle(cornerRadius: min(theme.style.cornerRadius, 6), style: .continuous)
                .fill(theme.palette.sidebarSelection.color)
                .overlay(alignment: .leading) {
                    Rectangle().fill(theme.palette.sidebarMark.color).frame(width: 4)
                }
                .clipShape(RoundedRectangle(cornerRadius: min(theme.style.cornerRadius, 6), style: .continuous))
        }
    }

    private func drop(_ keys: [String], before target: Account?, into group: AccountGroup?) -> Bool {
        guard let key = keys.first, let moving = accounts.first(where: { $0.key == key }) else { return false }
        if target?.key == key { return false }
        do {
            try AccountOrdering.move(moving, before: target, into: group, accounts: accounts, groups: groups, context: context)
            error = nil
            return true
        } catch {
            self.error = error.localizedDescription
            return false
        }
    }

    private func addGroup() {
        context.insert(AccountGroup(name: "Nouveau groupe", order: (groups.map(\.order).max() ?? -1) + 1))
        save()
    }

    private func rename() {
        let name = newName.trimmingCharacters(in: .whitespaces)
        if let g = renaming, !name.isEmpty {
            if prefs.collapsedGroups.remove(g.name) != nil { prefs.collapsedGroups.insert(name) }
            g.name = name
            save()
        }
        renaming = nil
    }

    /// Les comptes du groupe deviennent « sans groupe » (règle de suppression nullify).
    private func deleteGroup(_ g: AccountGroup) {
        context.delete(g)
        save()
    }

    private func save() {
        do { try context.save(); error = nil } catch { context.rollback(); self.error = error.localizedDescription }
    }
}
```

- [ ] **Step 4 : vérifier**

Run : `scripts/test.sh`
Expected : `TESTS OK`.

- [ ] **Step 5 : commit**

```bash
git add MacMoney/Views/MainWindow.swift MacMoney/Views/Sidebar MacMoneyTests/ScreenSmokeTests.swift
git commit -m "Barre latérale : navigation, groupes repliables, comptes colorés, glisser-déposer

Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>"
```

---

### Task 11 : Tableau du registre et champs de saisie

**Files :**
- Create : `MacMoney/Views/Register/RegisterTable.swift`, `MacMoney/Views/Register/EntryFields.swift`
- Test : `MacMoneyTests/ScreenSmokeTests.swift` (ajout)

- [ ] **Step 1 : test de rendu qui échoue**

Ajouter à `ScreenSmokeTests` :

```swift
    func testRegisterTableAndFieldsRender() {
        let model = RegisterModel()
        model.reload(account: firstAccount, context: container.mainContext)
        let rows = model.rows
        let account = firstAccount
        renderInEveryTheme({
            VStack {
                RegisterTable(rows: rows, selection: .constant(nil), sortOrder: .constant([KeyPathComparator(\RegisterRowData.order)]),
                              customization: .constant(TableColumnCustomization()), onToggleCleared: { _ in }, onDelete: { _ in })
                HStack {
                    PayeeField(text: .constant("Boul"), onChoose: { _ in })
                    CategoryField(text: .constant("Alimentation"), excluding: account)
                }
            }
        })
    }
```

- [ ] **Step 2 : vérifier l'échec**

Run : `scripts/test.sh -only-testing:MacMoneyTests/ScreenSmokeTests`
Expected : échec de compilation (`RegisterTable`, `PayeeField`, `CategoryField` inconnus).

- [ ] **Step 3 : implémenter**

`MacMoney/Views/Register/RegisterTable.swift` :

```swift
import SwiftUI

/// Registre : colonnes affichables, déplaçables et redimensionnables (clic droit sur l'en-tête),
/// réglages mémorisés par compte via `customization`.
struct RegisterTable: View {
    var rows: [RegisterRowData]
    @Binding var selection: UUID?
    @Binding var sortOrder: [KeyPathComparator<RegisterRowData>]
    @Binding var customization: TableColumnCustomization<RegisterRowData>
    var onToggleCleared: (UUID) -> Void
    var onDelete: (UUID) -> Void
    @Environment(\.theme) private var theme

    var body: some View {
        Table(rows, selection: $selection, sortOrder: $sortOrder, columnCustomization: $customization) {
            Group {
                TableColumn("Date", value: \.date) { text(Day.format($0.date), $0) }
                    .width(min: 56, ideal: 66, max: 90).customizationID("date")
                TableColumn("Valeur") { text($0.valueDate.map(Day.format) ?? "", $0) }
                    .width(min: 56, ideal: 66, max: 90).customizationID("valueDate").defaultVisibility(.hidden)
                TableColumn("N°", value: \.number) { text($0.number, $0) }
                    .width(min: 30, ideal: 60, max: 120).customizationID("number")
                TableColumn("Bénéficiaire", value: \.payee) { text($0.payee, $0) }
                    .width(min: 120, ideal: 220).customizationID("payee")
                TableColumn("Catégorie", value: \.category) { text($0.category, $0, color: theme.palette.registerSecondaryText) }
                    .width(min: 100, ideal: 190).customizationID("category")
            }
            Group {
                TableColumn("Mémo", value: \.memo) { text($0.memo, $0, color: theme.palette.registerSecondaryText) }
                    .width(min: 60, ideal: 160).customizationID("memo")
                TableColumn("Débit", value: \.amountCents) { r in
                    amount(r.amountCents < 0 ? Money.format(-r.amountCents) : "", theme.palette.debit, r)
                }
                .width(min: 60, ideal: 84, max: 120).customizationID("debit")
                TableColumn("Crédit", value: \.amountCents) { r in
                    amount(r.amountCents > 0 ? Money.format(r.amountCents) : "", theme.palette.credit, r)
                }
                .width(min: 60, ideal: 84, max: 120).customizationID("credit")
                TableColumn("Montant", value: \.amountCents) { r in
                    amount(Money.format(r.amountCents), r.amountCents < 0 ? theme.palette.debit : theme.palette.credit, r)
                }
                .width(min: 60, ideal: 90, max: 130).customizationID("amount").defaultVisibility(.hidden)
                TableColumn("✓") { r in
                    Button { onToggleCleared(r.id) } label: {
                        Text(r.status == .none ? "·" : r.status.mark)
                            .font(theme.font(12, weight: .bold))
                            .foregroundStyle((r.status == .none ? theme.palette.registerSecondaryText : theme.palette.credit).color)
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.plain)
                    .help(r.status == .reconciled ? "Rapprochée" : (r.status == .cleared ? "Pointée : cliquer pour dépointer" : "Cliquer pour pointer"))
                }
                .width(26).customizationID("status")
                TableColumn("Solde", value: \.balanceCents) { r in
                    amount(Money.format(r.balanceCents), r.balanceCents < 0 ? theme.palette.debit : theme.palette.registerText, r)
                }
                .width(min: 70, ideal: 96, max: 130).customizationID("balance")
            }
        }
        .font(theme.bodyFont)
        .alternatingRowBackgrounds(theme.alternatingRows ? .enabled : .disabled)
        .scrollContentBackground(.hidden)
        .background(PaperBackground())
        .contextMenu(forSelectionType: UUID.self) { ids in
            if let id = ids.first {
                Button("Pointer / dépointer") { onToggleCleared(id) }
                Divider()
                Button("Supprimer…", role: .destructive) { onDelete(id) }
            }
        }
    }

    private func text(_ s: String, _ r: RegisterRowData, color: UInt32? = nil) -> some View {
        Text(s).lineLimit(1)
            .foregroundStyle((color ?? theme.palette.registerText).color.opacity(r.isPlanned ? 0.55 : 1))
            .padding(.vertical, theme.rowPadding)
    }

    private func amount(_ s: String, _ color: UInt32, _ r: RegisterRowData) -> some View {
        Text(s).monospacedDigit().lineLimit(1)
            .foregroundStyle(color.color.opacity(r.isPlanned ? 0.55 : 1))
            .frame(maxWidth: .infinity, alignment: .trailing)
            .padding(.vertical, theme.rowPadding)
    }
}
```

`MacMoney/Views/Register/EntryFields.swift` (complétion reprise de l'ancienne ligne de saisie) :

```swift
import SwiftData
import SwiftUI

/// Champ bénéficiaire avec complétion ; la liste s'ouvre au-dessus du champ et ne prend jamais le focus.
struct PayeeField: View {
    @Binding var text: String
    /// Appelé quand une suggestion est choisie (pour reprendre la dernière catégorie du bénéficiaire).
    var onChoose: (Payee) -> Void
    @Query(sort: \Payee.name) private var payees: [Payee]
    @Environment(\.theme) private var theme
    @State private var showSuggestions = false
    @State private var highlighted = 0
    @FocusState private var focused: Bool

    private var suggestions: [String] {
        PayeeCompleter.suggestions(text, in: payees.map { ($0.name, $0.useCount) }).filter { $0 != text }
    }

    var body: some View {
        ThemedField(placeholder: "Bénéficiaire", text: $text)
            .focused($focused)
            .onChange(of: text) {
                highlighted = 0
                showSuggestions = focused && !suggestions.isEmpty
            }
            .onChange(of: focused) { if !focused { showSuggestions = false } }
            .onKeyPress(.downArrow) { move(1) }
            .onKeyPress(.upArrow) { move(-1) }
            .onKeyPress(.return) { accept() }
            .onKeyPress(.tab) { accept() }
            .onKeyPress(.escape) {
                guard showSuggestions else { return .ignored }
                showSuggestions = false
                return .handled
            }
            .overlay(alignment: .top) { list }
    }

    @ViewBuilder private var list: some View {
        if showSuggestions {
            let items = Array(suggestions.prefix(8))
            VStack(alignment: .leading, spacing: 0) {
                ForEach(Array(items.enumerated()), id: \.offset) { i, name in
                    Text(name).font(theme.bodyFont)
                        .padding(.horizontal, 6).padding(.vertical, 3)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(i == highlighted ? theme.accent.color : theme.palette.fieldBackground.color)
                        .foregroundStyle(i == highlighted ? Color.white : theme.palette.registerText.color)
                        .contentShape(Rectangle())
                        .onTapGesture { choose(name) }
                }
            }
            .overlay(Rectangle().strokeBorder(theme.palette.fieldBorder.color))
            .shadow(radius: 4)
            .fixedSize(horizontal: false, vertical: true)
            .alignmentGuide(.top) { $0[.bottom] }
            .zIndex(10)
        }
    }

    private func move(_ delta: Int) -> KeyPress.Result {
        guard showSuggestions else { return .ignored }
        let count = min(suggestions.count, 8)
        guard count > 0 else { return .ignored }
        highlighted = (highlighted + delta + count) % count
        return .handled
    }

    private func accept() -> KeyPress.Result {
        let items = Array(suggestions.prefix(8))
        guard showSuggestions, highlighted < items.count else { return .ignored }
        choose(items[highlighted])
        return .handled
    }

    private func choose(_ name: String) {
        text = name
        showSuggestions = false
        if let p = payees.first(where: { $0.name == name }) { onChoose(p) }
    }
}

/// Catégorie (« Parent › Enfant ») ou virement (« [Compte] »), saisie libre ou menu.
struct CategoryField: View {
    @Binding var text: String
    var excluding: Account
    @Query(sort: \Category.name) private var categories: [Category]
    @Query(sort: \Account.name) private var accounts: [Account]

    private var choices: [String] {
        categories.map(\.path).sorted()
            + accounts.filter { $0.persistentModelID != excluding.persistentModelID }.map { "[\($0.name)]" }
    }

    var body: some View {
        ThemedField(placeholder: "Catégorie ou [Compte]", text: $text)
            .overlay(alignment: .trailing) {
                Menu("") { ForEach(choices, id: \.self) { c in Button(c) { text = c } } }
                    .menuStyle(.borderlessButton).menuIndicator(.visible).frame(width: 18).padding(.trailing, 3)
            }
    }
}
```

- [ ] **Step 4 : vérifier**

Run : `scripts/test.sh`
Expected : `TESTS OK`.

- [ ] **Step 5 : commit**

```bash
git add MacMoney/Views/Register/RegisterTable.swift MacMoney/Views/Register/EntryFields.swift MacMoneyTests/ScreenSmokeTests.swift
git commit -m "Registre en tableau personnalisable, champs bénéficiaire et catégorie

Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>"
```

---

### Task 12 : Fiche du bas, ventilations et rapprochement

**Files :**
- Create : `MacMoney/Views/Register/TransactionInspector.swift`, `MacMoney/Views/Register/SplitEditorSheet.swift`
- Modify : `MacMoney/Views/Register/ReconcileSheet.swift` (réécrit), `MacMoney/Views/Register/RegisterView.swift` (utilise `SplitEditorSheet` au lieu de `TransactionEditor`)
- Delete : `MacMoney/Views/Register/TransactionEditor.swift`
- Test : `MacMoneyTests/ScreenSmokeTests.swift` (ajout)

- [ ] **Step 1 : test de rendu qui échoue**

Ajouter à `ScreenSmokeTests` :

```swift
    func testInspectorAndSheetsRender() {
        let account = firstAccount
        let t = account.transactions.first!
        renderInEveryTheme({ TransactionInspector(account: account, transaction: nil, revision: 0, onSaved: { _ in }, onEditSplits: { _ in }) },
                           size: CGSize(width: 1000, height: 200))
        renderInEveryTheme({ TransactionInspector(account: account, transaction: t, revision: 0, onSaved: { _ in }, onEditSplits: { _ in }) },
                           size: CGSize(width: 1000, height: 200))
        renderInEveryTheme({ SplitEditorSheet(transaction: t) }, size: CGSize(width: 640, height: 420))
        renderInEveryTheme({ ReconcileSheet(account: account, clearedCents: 0) }, size: CGSize(width: 440, height: 240))
    }
```

- [ ] **Step 2 : vérifier l'échec**

Run : `scripts/test.sh -only-testing:MacMoneyTests/ScreenSmokeTests`
Expected : échec de compilation (`TransactionInspector`, `SplitEditorSheet` inconnus).

- [ ] **Step 3 : implémenter**

`MacMoney/Views/Register/TransactionInspector.swift` :

```swift
import SwiftData
import SwiftUI

/// Fiche du bas : modifie l'opération sélectionnée ou, sans sélection, saisit une nouvelle opération.
/// Enregistrement par Entrée / « Enregistrer », et automatiquement quand on passe à une autre opération.
struct TransactionInspector: View {
    var account: Account
    var transaction: Transaction?
    /// Révision du registre : une opération modifiée ailleurs (pointage) est relue si la fiche n'a pas de changement en cours.
    var revision: Int
    var onSaved: (UUID) -> Void
    var onEditSplits: (Transaction) -> Void
    @Environment(\.modelContext) private var context
    @Environment(\.theme) private var theme
    @State private var entry = RegisterEntry.empty()
    @State private var original: RegisterEntry?
    @State private var loaded: Transaction?
    @State private var complex = false
    @State private var wasReconciled = false
    @State private var unlocked = false
    @State private var error: String?
    @FocusState private var focus: Field?

    enum Field: Hashable { case debit }

    private var locked: Bool { wasReconciled && !unlocked }
    private var dirty: Bool { loaded != nil && original != nil && original != entry }

    var body: some View {
        let p = theme.palette
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(title).font(theme.font(14, weight: .semibold, title: true)).foregroundStyle(p.registerText.color)
                if dirty { Text("modifiée").font(theme.font(11)).foregroundStyle(p.registerSecondaryText.color) }
                Spacer()
                if wasReconciled {
                    Toggle("Modifier quand même", isOn: $unlocked).font(theme.font(11))
                        .help("Cette opération est rapprochée : la modifier peut fausser le rapprochement.")
                }
            }
            if complex, let t = loaded { splitSummary(t) } else { form }
            if let error { Text(error).font(theme.font(11)).foregroundStyle(p.debit.color) }
        }
        .padding(10)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .themedSurface(.inspector)
        .onAppear { load(transaction) }
        .onChange(of: transaction?.uid) { _, _ in
            if dirty, let previous = loaded { persist(into: previous) }
            load(transaction)
        }
        .onChange(of: revision) { if !dirty { load(transaction) } }
    }

    private var title: String {
        guard let t = loaded else { return "Nouvelle opération" }
        return "Opération du \(Day.format(t.date))"
    }

    private var form: some View {
        let p = theme.palette
        return Grid(alignment: .leading, horizontalSpacing: 8, verticalSpacing: 6) {
            GridRow {
                label("Date")
                DatePicker("", selection: $entry.date, displayedComponents: .date).labelsHidden().datePickerStyle(.field)
                label("Valeur")
                Text(loaded?.valueDate.map(Day.format) ?? "—").foregroundStyle(p.registerSecondaryText.color)
                label("N°")
                ThemedField(placeholder: "", text: $entry.number).frame(width: 90)
                label("Statut")
                Picker("", selection: $entry.status) {
                    Text("Non pointée").tag(TransactionStatus.none)
                    Text("Pointée").tag(TransactionStatus.cleared)
                    if wasReconciled { Text("Rapprochée").tag(TransactionStatus.reconciled) }
                }
                .labelsHidden().fixedSize()
            }
            GridRow {
                label("Bénéficiaire")
                PayeeField(text: $entry.payee) { payee in
                    if entry.category.isEmpty, let c = payee.lastCategory { entry.category = c.path }
                    focus = .debit
                }
                .gridCellColumns(3)
                label("Catégorie")
                CategoryField(text: $entry.category, excluding: account).gridCellColumns(3)
            }
            GridRow {
                label("Débit")
                ThemedField(placeholder: "0,00", text: $entry.debit, alignment: .trailing).frame(width: 110)
                    .focused($focus, equals: .debit)
                label("Crédit")
                ThemedField(placeholder: "0,00", text: $entry.credit, alignment: .trailing).frame(width: 110)
                label("Mémo")
                ThemedField(placeholder: "", text: $entry.memo).gridCellColumns(3)
            }
            GridRow {
                Color.clear.gridCellUnsizedAxes([.horizontal, .vertical])
                HStack {
                    if let t = loaded {
                        Button("Ventiler…") { onEditSplits(t) }.buttonStyle(ThemedButtonStyle())
                    }
                    Spacer()
                    if dirty { Button("Annuler les modifications") { load(loaded) }.buttonStyle(ThemedButtonStyle()) }
                    Button("Enregistrer", action: save)
                        .buttonStyle(ThemedButtonStyle(prominent: true))
                        .keyboardShortcut(.defaultAction)
                }
                .gridCellColumns(7)
            }
        }
        .font(theme.bodyFont)
        .disabled(locked)
    }

    private func label(_ s: String) -> some View {
        Text(s).font(theme.font(11)).foregroundStyle(theme.palette.registerSecondaryText.color)
    }

    private func splitSummary(_ t: Transaction) -> some View {
        let p = theme.palette
        return VStack(alignment: .leading, spacing: 4) {
            Text("\(t.payee) — opération ventilée").foregroundStyle(p.registerText.color)
            ForEach(t.orderedSplits, id: \.persistentModelID) { s in
                HStack {
                    Text(s.category?.path ?? s.transferAccount.map { "[\($0.name)]" } ?? "— Sans catégorie —")
                    Text(s.memo).foregroundStyle(p.registerSecondaryText.color)
                    Spacer()
                    Text(Money.format(s.amountCents)).monospacedDigit()
                        .foregroundStyle((s.amountCents < 0 ? p.debit : p.credit).color)
                }
                .frame(maxWidth: 520)
            }
            Button("Modifier les ventilations…") { onEditSplits(t) }.buttonStyle(ThemedButtonStyle())
        }
        .font(theme.bodyFont)
    }

    private func load(_ t: Transaction?) {
        error = nil
        unlocked = false
        loaded = t
        guard let t else {
            entry = RegisterEntry.empty(date: entry.date)
            original = nil
            complex = false
            wasReconciled = false
            return
        }
        wasReconciled = t.status == .reconciled
        if let e = RegisterEntry.from(t, context: context) {
            entry = e
            original = e
            complex = false
        } else {
            original = nil
            complex = true
        }
    }

    /// Enregistre les changements en cours dans `t` (opération que l'on quitte). Erreur affichée, changements perdus.
    private func persist(into t: Transaction) {
        do {
            let draft = try entry.draft(account: account, context: context)
            try TransactionStore.update(t, with: draft, context: context, allowReconciledPeer: unlocked)
            onSaved(t.uid)
        } catch {
            self.error = "Modifications non enregistrées : \(error.localizedDescription)"
        }
    }

    private func save() {
        do {
            let draft = try entry.draft(account: account, context: context)
            if let t = loaded {
                try TransactionStore.update(t, with: draft, context: context, allowReconciledPeer: unlocked)
                original = entry
                error = nil
                onSaved(t.uid)
            } else {
                let t = try TransactionStore.create(draft, in: account, context: context)
                entry = RegisterEntry.empty(date: entry.date)
                error = nil
                onSaved(t.uid)
            }
        } catch {
            self.error = error.localizedDescription
        }
    }
}
```

`MacMoney/Views/Register/SplitEditorSheet.swift` (logique reprise de l'ancien `TransactionEditor`, habillage du thème) :

```swift
import SwiftData
import SwiftUI

struct SplitEditorSheet: View {
    var transaction: Transaction
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Environment(\.theme) private var theme
    @Query(sort: \Category.name) private var categories: [Category]
    @State private var draft: TransactionDraft?
    @State private var amountTexts: [UUID: String] = [:]
    @State private var unlocked = false
    @State private var wasReconciled = false
    @State private var peerBlocked = false
    @State private var confirmDelete = false
    @State private var error: String?

    var body: some View {
        let p = theme.palette
        VStack(alignment: .leading, spacing: 10) {
            ThemedTitle(text: "Ventilations de l'opération")
            if let binding = Binding($draft) {
                if wasReconciled || peerBlocked {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(wasReconciled
                             ? "Cette opération est rapprochée : la modifier peut fausser le rapprochement."
                             : "L'autre côté de ce virement est rapproché : le modifier peut fausser son rapprochement.")
                            .foregroundStyle(p.debit.color)
                        Toggle("Modifier quand même", isOn: $unlocked)
                    }
                }
                Text("\(binding.wrappedValue.payee) — \(Day.format(binding.wrappedValue.date))").foregroundStyle(p.registerSecondaryText.color)
                if let other = binding.wrappedValue.transferAccount {
                    Text("Virement avec « \(other.name) » — montant (négatif = sortie) :")
                    ThemedField(placeholder: "Montant", text: amountBinding(binding.wrappedValue.splits[0].id), alignment: .trailing)
                        .frame(width: 140).disabled(locked)
                } else {
                    Text("Montant négatif = dépense").font(theme.font(11)).foregroundStyle(p.registerSecondaryText.color)
                    VStack(spacing: 4) {
                        ForEach(binding.splits) { $part in
                            HStack {
                                Picker("", selection: Binding(
                                    get: { part.category },
                                    set: { part.category = $0; if $0 != nil { part.transferAccount = nil } })) {
                                    Text("— Aucune —").tag(Category?.none)
                                    ForEach(sortedCategories) { c in Text(c.path).tag(Optional(c)) }
                                }
                                .labelsHidden().frame(width: 240)
                                ThemedField(placeholder: "Mémo", text: $part.memo)
                                ThemedField(placeholder: "Montant", text: amountBinding(part.id), alignment: .trailing).frame(width: 100)
                                Button("−") { removeSplit(part.id) }.buttonStyle(ThemedButtonStyle())
                                    .disabled(binding.wrappedValue.splits.count == 1)
                            }
                        }
                    }
                    .padding(8).background(PaperBackground()).disabled(locked)
                    HStack {
                        Button("Ajouter une ligne") { addSplit() }.buttonStyle(ThemedButtonStyle()).disabled(locked)
                        Spacer()
                        Text("Total : \(Money.format(totalCents, currency: true))").font(theme.font(12, weight: .semibold))
                    }
                }
            }
            if let error { Text(error).foregroundStyle(p.debit.color) }
            HStack {
                Button("Supprimer l'opération", role: .destructive) { confirmDelete = true }
                    .buttonStyle(ThemedButtonStyle()).disabled(locked)
                Spacer()
                Button("Annuler") { dismiss() }.buttonStyle(ThemedButtonStyle()).keyboardShortcut(.cancelAction)
                Button("OK", action: save).buttonStyle(ThemedButtonStyle(prominent: true)).keyboardShortcut(.defaultAction)
            }
        }
        .font(theme.bodyFont)
        .foregroundStyle(p.registerText.color)
        .padding(16)
        .frame(width: 640)
        .themedSurface(.inspector)
        .confirmationDialog("Supprimer cette opération ?", isPresented: $confirmDelete) {
            Button("Supprimer", role: .destructive) {
                do { try TransactionStore.delete(transaction, context: context, allowReconciledPeer: unlocked); dismiss() }
                catch { handle(error) }
            }
            Button("Annuler", role: .cancel) {}
        } message: { Text("Cette action est définitive.") }
        .onAppear {
            let d = TransactionStore.draft(from: transaction, context: context)
            draft = d
            amountTexts = Dictionary(uniqueKeysWithValues: d.splits.map { ($0.id, Money.format($0.amountCents)) })
            wasReconciled = d.status == .reconciled
        }
    }

    private var locked: Bool { wasReconciled && !unlocked }
    private var sortedCategories: [Category] { categories.sorted { $0.path < $1.path } }
    private var totalCents: Int { (draft?.splits ?? []).compactMap { Money.parse(amountTexts[$0.id] ?? "") }.reduce(0, +) }

    private func amountBinding(_ id: UUID) -> Binding<String> {
        Binding(get: { amountTexts[id] ?? "" }, set: { amountTexts[id] = $0 })
    }

    private func addSplit() {
        let part = TransactionDraft.Part(amountCents: 0, category: nil, memo: "")
        draft?.splits.append(part)
        amountTexts[part.id] = ""
    }

    private func removeSplit(_ id: UUID) {
        guard var d = draft, d.splits.count > 1 else { return }
        d.splits.removeAll { $0.id == id }
        amountTexts[id] = nil
        draft = d
    }

    private func save() {
        guard var d = draft else { return }
        var parts: [TransactionDraft.Part] = []
        for (i, part) in d.splits.enumerated() {
            guard let cents = Money.parse(amountTexts[part.id] ?? "") else { error = "Montant illisible à la ligne \(i + 1)."; return }
            if cents == 0 { error = "Montant nul à la ligne \(i + 1)."; return }
            parts.append(.init(amountCents: cents, category: part.category, memo: part.memo,
                               transferAccount: part.category == nil ? part.transferAccount : nil))
        }
        d.splits = parts
        do { try TransactionStore.update(transaction, with: d, context: context, allowReconciledPeer: unlocked); dismiss() }
        catch { handle(error) }
    }

    private func handle(_ error: Error) {
        if let e = error as? TransactionStore.StoreError, e == .peerReconciled { peerBlocked = true }
        self.error = error.localizedDescription
    }
}
```

Réécrire entièrement `MacMoney/Views/Register/ReconcileSheet.swift` :

```swift
import SwiftData
import SwiftUI

struct ReconcileSheet: View {
    var account: Account
    var clearedCents: Int
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Environment(\.theme) private var theme
    @State private var statementText = ""
    @State private var error: String?

    private var statement: Int? { Money.parse(statementText) }

    var body: some View {
        let p = theme.palette
        VStack(alignment: .leading, spacing: 10) {
            ThemedTitle(text: "Rapprocher « \(account.name) »")
            Text("Pointez dans le registre les opérations qui figurent sur le relevé, puis saisissez son solde de fin.")
            HStack {
                Text("Solde du relevé :")
                ThemedField(placeholder: "0,00", text: $statementText, alignment: .trailing).frame(width: 140)
            }
            Text("Solde pointé : \(Money.format(clearedCents, currency: true))")
            if let s = statement {
                let diff = Reconciliation.difference(clearedCents: clearedCents, statementCents: s)
                Text(diff == 0 ? "Différence : 0,00 € — le compte est rapproché."
                               : "Différence : \(Money.format(diff, currency: true))")
                    .font(theme.font(12, weight: .semibold))
                    .foregroundStyle((diff == 0 ? p.credit : p.debit).color)
            }
            if let error { Text(error).foregroundStyle(p.debit.color) }
            HStack {
                Spacer()
                Button("Annuler") { dismiss() }.buttonStyle(ThemedButtonStyle()).keyboardShortcut(.cancelAction)
                Button("Terminer") {
                    do { try Reconciliation.finish(account: account, context: context); dismiss() }
                    catch { self.error = error.localizedDescription }
                }
                .buttonStyle(ThemedButtonStyle(prominent: true))
                .disabled(statement.map { Reconciliation.difference(clearedCents: clearedCents, statementCents: $0) != 0 } ?? true)
                .keyboardShortcut(.defaultAction)
            }
        }
        .font(theme.bodyFont)
        .foregroundStyle(p.registerText.color)
        .padding(16).frame(width: 440)
        .themedSurface(.inspector)
    }
}
```

L'ancien `RegisterView` utilisait `TransactionEditor` ; le faire pointer vers la nouvelle feuille, puis supprimer l'ancien fichier :

```bash
sed -i '' 's/TransactionEditor(transaction: t)/SplitEditorSheet(transaction: t)/' MacMoney/Views/Register/RegisterView.swift
git rm MacMoney/Views/Register/TransactionEditor.swift
```

(L'ancien registre Windows 95 affiche donc temporairement des feuilles habillées par le thème par défaut ; il disparaît à la tâche 15.)

- [ ] **Step 4 : vérifier**

Run : `scripts/test.sh`
Expected : `TESTS OK`.

- [ ] **Step 5 : commit**

```bash
git add -A MacMoney/Views/Register MacMoneyTests/ScreenSmokeTests.swift
git commit -m "Fiche de l'opération en bas, feuille des ventilations et rapprochement habillés

Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>"
```

---

### Task 13 : Vue d'un compte (registre + fiche + barre d'état)

**Files :**
- Create : `MacMoney/Views/RegisterCommands.swift`, `MacMoney/Views/Register/AccountDetailView.swift`
- Test : `MacMoneyTests/ScreenSmokeTests.swift` (ajout)

- [ ] **Step 1 : test de rendu qui échoue**

Ajouter à `ScreenSmokeTests` :

```swift
    func testAccountDetailRenders() {
        let account = firstAccount
        let commands = RegisterCommands()
        renderInEveryTheme({ AccountDetailView(account: account, commands: commands) })
        prefs.inspectorVisible = false
        renderInEveryTheme({ AccountDetailView(account: account, commands: commands) })
    }
```

- [ ] **Step 2 : vérifier l'échec**

Run : `scripts/test.sh -only-testing:MacMoneyTests/ScreenSmokeTests`
Expected : échec de compilation (`RegisterCommands`, `AccountDetailView` inconnus).

- [ ] **Step 3 : implémenter**

`MacMoney/Views/RegisterCommands.swift` :

```swift
import Observation

/// Ordres envoyés par la barre d'outils au registre affiché (chaque compteur incrémenté = un ordre).
@MainActor @Observable
final class RegisterCommands {
    var newTransaction = 0
    var toggleCleared = 0
    var reconcile = 0
}
```

`MacMoney/Views/Register/AccountDetailView.swift` :

```swift
import SwiftData
import SwiftUI

struct AccountDetailView: View {
    var account: Account
    var commands: RegisterCommands
    @Environment(\.modelContext) private var context
    @Environment(\.theme) private var theme
    @Environment(AppPreferences.self) private var prefs
    @State private var model = RegisterModel()
    @State private var selection: UUID?
    @State private var sortOrder = [KeyPathComparator(\RegisterRowData.order)]
    @State private var search = ""
    @State private var customization = TableColumnCustomization<RegisterRowData>()
    @State private var editingSplits: Transaction?
    @State private var reconciling = false
    @State private var pendingDelete: UUID?
    @State private var reconciledAlert = false
    @State private var errorMessage: String?
    @State private var dragStart: Double?

    private var visibleRows: [RegisterRowData] {
        RegisterModel.filter(model.rows, query: search).sorted(using: sortOrder)
    }

    var body: some View {
        let s = model.summary
        VStack(spacing: 0) {
            RegisterTable(rows: visibleRows, selection: $selection, sortOrder: $sortOrder, customization: $customization,
                          onToggleCleared: toggle, onDelete: askDelete)
            if prefs.inspectorVisible {
                resizeHandle
                TransactionInspector(account: account, transaction: selection.flatMap { model.byID[$0] },
                                     revision: model.revision,
                                     onSaved: { _ in reload() },
                                     onEditSplits: { editingSplits = $0 })
                    .frame(height: prefs.inspectorHeight)
            }
            ThemedStatusBar(cells: [
                "Pointé : \(Money.format(s.cleared, currency: true))",
                "\(s.unclearedCount) à pointer",
                "Aujourd'hui : \(Money.format(s.today, currency: true))",
                "Solde final : \(Money.format(s.final, currency: true))",
            ], trailing: AnyView(HStack {
                Button(prefs.inspectorVisible ? "Masquer la fiche" : "Afficher la fiche") { prefs.inspectorVisible.toggle() }
                    .buttonStyle(ThemedButtonStyle())
                Button("Rapprocher…") { reconciling = true }.buttonStyle(ThemedButtonStyle())
            }))
        }
        .navigationTitle(account.name)
        .searchable(text: $search, placement: .toolbar, prompt: "Rechercher dans le compte")
        .onAppear {
            customization = prefs.columnCustomization(forAccount: account.key)
            reload()
        }
        .onChange(of: customization) { prefs.setColumnCustomization(customization, forAccount: account.key) }
        .onChange(of: account.transactions.count) { reload() }
        .onChange(of: commands.newTransaction) { selection = nil; prefs.inspectorVisible = true }
        .onChange(of: commands.toggleCleared) { if let id = selection { toggle(id) } }
        .onChange(of: commands.reconcile) { reconciling = true }
        .sheet(item: $editingSplits, onDismiss: reload) { SplitEditorSheet(transaction: $0) }
        .sheet(isPresented: $reconciling, onDismiss: reload) { ReconcileSheet(account: account, clearedCents: model.summary.cleared) }
        .confirmationDialog("Supprimer cette opération ?",
                            isPresented: Binding(get: { pendingDelete != nil }, set: { if !$0 { pendingDelete = nil } })) {
            Button("Supprimer", role: .destructive) { if let id = pendingDelete { delete(id) }; pendingDelete = nil }
            Button("Annuler", role: .cancel) { pendingDelete = nil }
        } message: { Text("Cette action est définitive.") }
        .alert("Opération rapprochée", isPresented: $reconciledAlert) {
            Button("OK") {}
        } message: { Text("Cette opération est rapprochée : cochez « Modifier quand même » dans la fiche, puis « Ventiler… » pour la supprimer.") }
        .alert("Erreur", isPresented: Binding(get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } })) {
            Button("OK") {}
        } message: { Text(errorMessage ?? "") }
    }

    /// Poignée de redimensionnement de la fiche ; la hauteur est mémorisée dans les préférences.
    private var resizeHandle: some View {
        Rectangle()
            .fill(theme.palette.fieldBorder.color.opacity(0.6))
            .frame(height: 5)
            .contentShape(Rectangle())
            .onHover { inside in if inside { NSCursor.resizeUpDown.push() } else { NSCursor.pop() } }
            .gesture(DragGesture(coordinateSpace: .global)
                .onChanged { v in
                    let start = dragStart ?? prefs.inspectorHeight
                    dragStart = start
                    prefs.inspectorHeight = AppPreferences.clampedInspectorHeight(start - v.translation.height)
                }
                .onEnded { _ in dragStart = nil })
    }

    private func reload() { model.reload(account: account, context: context) }

    private func toggle(_ id: UUID) {
        guard let t = model.byID[id] else { return }
        TransactionStore.toggleCleared(t)
        do { try context.save() } catch { context.rollback(); errorMessage = error.localizedDescription }
        reload()
    }

    private func askDelete(_ id: UUID) {
        guard let t = model.byID[id] else { return }
        if t.status == .reconciled { reconciledAlert = true } else { pendingDelete = id }
    }

    private func delete(_ id: UUID) {
        guard let t = model.byID[id] else { return }
        do {
            try TransactionStore.delete(t, context: context)
            if selection == id { selection = nil }
            reload()
        } catch { errorMessage = error.localizedDescription }
    }
}
```

- [ ] **Step 4 : vérifier**

Run : `scripts/test.sh`
Expected : `TESTS OK`.

- [ ] **Step 5 : commit**

```bash
git add MacMoney/Views/RegisterCommands.swift MacMoney/Views/Register/AccountDetailView.swift MacMoneyTests/ScreenSmokeTests.swift
git commit -m "Vue d'un compte : registre, fiche redimensionnable, barre d'état, recherche

Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>"
```

---

### Task 14 : Accueil, fiche d'un compte et import

**Files :**
- Create : `MacMoney/Views/Home/HomeView.swift`, `MacMoney/Views/Accounts/AccountEditorSheet.swift`
- Modify : `MacMoney/Views/Import/ImportView.swift` (réécrit)
- Delete : `MacMoney/Views/HomeView.swift`, `MacMoney/Views/Accounts/AccountsView.swift`
- Test : `MacMoneyTests/ScreenSmokeTests.swift` (ajout)

Les anciens `HomeView` et `AccountEditor` sont remplacés : comme `MainView` (Windows 95) les utilise encore, cette tâche modifie aussi `MainView` pour qu'il compile jusqu'à sa suppression à la tâche 15.

- [ ] **Step 1 : test de rendu qui échoue**

Ajouter à `ScreenSmokeTests` :

```swift
    func testHomeEditorAndImportRender() {
        let account = firstAccount
        renderInEveryTheme({ HomeView(onOpenAccount: { _ in }) })
        renderInEveryTheme({ AccountEditorSheet(account: account) }, size: CGSize(width: 520, height: 560))
        renderInEveryTheme({ AccountEditorSheet(account: nil) }, size: CGSize(width: 520, height: 560))
        renderInEveryTheme({ ImportView(storeURL: URL(fileURLWithPath: "/dev/null")) })
    }
```

- [ ] **Step 2 : vérifier l'échec**

Run : `scripts/test.sh -only-testing:MacMoneyTests/ScreenSmokeTests`
Expected : échec de compilation (`AccountEditorSheet` inconnu, `HomeView(onOpenAccount:)` attend un `PersistentIdentifier`).

- [ ] **Step 3 : implémenter**

Supprimer les anciens fichiers :

```bash
git rm MacMoney/Views/HomeView.swift MacMoney/Views/Accounts/AccountsView.swift
```

Créer `MacMoney/Views/Home/HomeView.swift` :

```swift
import SwiftData
import SwiftUI

struct HomeView: View {
    /// Clé du compte à ouvrir.
    var onOpenAccount: (String) -> Void
    @Environment(\.theme) private var theme
    @Query(sort: [SortDescriptor(\Account.order), SortDescriptor(\Account.name)]) private var accounts: [Account]

    var body: some View {
        let p = theme.palette
        let visible = accounts.filter { !$0.hidden }
        let balances = Dictionary(visible.map { ($0.key, SidebarModel.balance($0)) }, uniquingKeysWith: { x, _ in x })
        let total = visible.filter(\.includedInTotal).reduce(0) { $0 + (balances[$1.key] ?? 0) }
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                ThemedTitle(text: "Soldes au \(Day.format(Date()))")
                VStack(spacing: 0) {
                    ForEach(Array(visible.enumerated()), id: \.element.key) { i, a in
                        let b = balances[a.key] ?? 0
                        Button { onOpenAccount(a.key) } label: {
                            HStack(spacing: 8) {
                                Circle().fill(a.displayColorHex.color).frame(width: 10, height: 10)
                                Image(systemName: a.displaySymbol).frame(width: 18)
                                Text(a.name)
                                Spacer()
                                Text(Money.format(b, currency: true)).monospacedDigit()
                                    .foregroundStyle((b < 0 ? p.debit : p.registerText).color)
                            }
                            .padding(.horizontal, 10).padding(.vertical, 4 + theme.rowPadding)
                            .background((theme.alternatingRows && i % 2 == 1 ? p.paperAlt : p.paper).color)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                    HStack {
                        Text("Total").font(theme.font(13, weight: .semibold))
                        Spacer()
                        Text(Money.format(total, currency: true)).font(theme.font(13, weight: .semibold)).monospacedDigit()
                            .foregroundStyle((total < 0 ? p.debit : p.registerText).color)
                    }
                    .padding(10)
                    .background(p.paper.color)
                    .overlay(alignment: .top) { Rectangle().fill(p.paperLine.color).frame(height: 1) }
                }
                .font(theme.font(13))
                .foregroundStyle(p.registerText.color)
                .background(PaperBackground())
                .clipShape(RoundedRectangle(cornerRadius: theme.style.cornerRadius, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: theme.style.cornerRadius, style: .continuous).strokeBorder(p.fieldBorder.color))
                .shadow(color: .black.opacity(theme.style.relief ? 0.2 : 0), radius: 3, y: 2)
                .frame(maxWidth: 560)
                Text("Cliquez sur un compte pour ouvrir son registre.")
                    .font(theme.font(11)).foregroundStyle(p.registerSecondaryText.color)
            }
            .padding(20)
            .frame(maxWidth: .infinity, alignment: .topLeading)
        }
        .themedSurface(.window)
        .navigationTitle("Accueil")
    }
}
```

Créer `MacMoney/Views/Accounts/AccountEditorSheet.swift` :

```swift
import SwiftData
import SwiftUI

struct AccountEditorSheet: View {
    var account: Account?
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Environment(\.theme) private var theme
    @Query(sort: \AccountGroup.order) private var groups: [AccountGroup]
    @State private var name = ""
    @State private var kind = AccountKind.checking
    @State private var group: AccountGroup?
    @State private var hidden = false
    @State private var includedInTotal = true
    @State private var opening = "0,00"
    @State private var number = ""
    @State private var warning = ""
    @State private var colorHex: UInt32?
    @State private var symbolName: String?
    @State private var confirmDelete = false
    @State private var error: String?

    static let symbols = [
        "building.columns.fill", "banknote.fill", "creditcard.fill", "house.fill", "dollarsign.circle.fill",
        "chart.line.uptrend.xyaxis", "folder.fill", "car.fill", "airplane", "cart.fill", "gift.fill",
        "heart.fill", "graduationcap.fill", "briefcase.fill", "eurosign.circle.fill", "wallet.bifold.fill",
    ]

    private var deleteMessage: String {
        var text = "Supprimer le compte et toutes ses opérations ?"
        if let account {
            let n = AccountStore.linkedTransferCount(account, context: context)
            if n > 0 { text += " \(n) virement(s) vers d'autres comptes deviendront des opérations simples." }
        }
        return text
    }

    var body: some View {
        let p = theme.palette
        VStack(alignment: .leading, spacing: 10) {
            ThemedTitle(text: account == nil ? "Nouveau compte" : "Modifier le compte")
            Grid(alignment: .leading, horizontalSpacing: 10, verticalSpacing: 8) {
                GridRow { Text("Nom"); ThemedField(placeholder: "", text: $name) }
                GridRow {
                    Text("Type")
                    Picker("", selection: $kind) { ForEach(AccountKind.allCases) { Text($0.label).tag($0) } }.labelsHidden()
                }
                GridRow {
                    Text("Groupe")
                    Picker("", selection: $group) {
                        Text("— Aucun —").tag(AccountGroup?.none)
                        ForEach(groups) { Text($0.name).tag(Optional($0)) }
                    }.labelsHidden()
                }
                GridRow {
                    Text("Couleur")
                    HStack(spacing: 5) {
                        swatch(nil)
                        ForEach(AccountPalette.defaults, id: \.self) { swatch($0) }
                    }
                }
                GridRow {
                    Text("Icône")
                    LazyVGrid(columns: Array(repeating: GridItem(.fixed(26), spacing: 4), count: 8), alignment: .leading, spacing: 4) {
                        ForEach(Self.symbols, id: \.self) { s in
                            Button { symbolName = s == kind.symbol ? nil : s } label: {
                                Image(systemName: s).frame(width: 24, height: 22)
                                    .background(RoundedRectangle(cornerRadius: 4)
                                        .fill((symbolName ?? kind.symbol) == s ? theme.accent.color.opacity(0.3) : .clear))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                GridRow { Text("Solde initial"); ThemedField(placeholder: "0,00", text: $opening, alignment: .trailing).frame(width: 140) }
                GridRow { Text("Seuil d'alerte"); ThemedField(placeholder: "aucun", text: $warning, alignment: .trailing).frame(width: 140) }
                GridRow { Text("Numéro (IBAN)"); ThemedField(placeholder: "", text: $number) }
                GridRow { Text(""); Toggle("Caché", isOn: $hidden) }
                GridRow { Text(""); Toggle("Inclus dans le total", isOn: $includedInTotal) }
            }
            if let error { Text(error).foregroundStyle(p.debit.color) }
            HStack {
                if account != nil {
                    Button("Supprimer…", role: .destructive) { confirmDelete = true }.buttonStyle(ThemedButtonStyle())
                        .confirmationDialog(deleteMessage, isPresented: $confirmDelete) {
                            Button("Supprimer", role: .destructive) {
                                guard let account else { return }
                                do { try AccountStore.delete(account, context: context); dismiss() }
                                catch { self.error = error.localizedDescription }
                            }
                        }
                }
                Spacer()
                Button("Annuler") { dismiss() }.buttonStyle(ThemedButtonStyle()).keyboardShortcut(.cancelAction)
                Button("OK", action: save).buttonStyle(ThemedButtonStyle(prominent: true)).keyboardShortcut(.defaultAction)
                    .disabled(!valid)
            }
        }
        .font(theme.bodyFont)
        .foregroundStyle(p.registerText.color)
        .padding(16).frame(width: 520)
        .themedSurface(.inspector)
        .onAppear {
            guard let a = account else { return }
            name = a.name; kind = a.kind; group = a.group; hidden = a.hidden
            includedInTotal = a.includedInTotal; opening = Money.format(a.openingBalanceCents); number = a.number
            warning = a.warningBalanceCents.map { Money.format($0) } ?? ""
            colorHex = a.colorHex.flatMap(Hex.parse); symbolName = a.symbolName
        }
    }

    private var valid: Bool {
        !name.trimmingCharacters(in: .whitespaces).isEmpty && Money.parse(opening) != nil
            && (warning.trimmingCharacters(in: .whitespaces).isEmpty || Money.parse(warning) != nil)
    }

    /// Pastille de couleur ; nil = automatique.
    private func swatch(_ hex: UInt32?) -> some View {
        Button { colorHex = hex } label: {
            Circle()
                .fill(hex.map(\.color) ?? Color.gray.opacity(0.3))
                .overlay { if hex == nil { Image(systemName: "wand.and.stars").font(.system(size: 8)) } }
                .frame(width: 16, height: 16)
                .overlay(Circle().strokeBorder(theme.palette.registerText.color, lineWidth: colorHex == hex ? 2 : 0))
        }
        .buttonStyle(.plain)
        .help(hex == nil ? "Couleur automatique" : Hex.format(hex!))
    }

    private func save() {
        let a = account ?? { let n = Account(name: name, kind: kind); context.insert(n); return n }()
        a.name = name.trimmingCharacters(in: .whitespaces)
        a.kind = kind
        a.group = group
        a.hidden = hidden
        a.includedInTotal = includedInTotal
        a.openingBalanceCents = Money.parse(opening) ?? 0
        a.warningBalanceCents = warning.trimmingCharacters(in: .whitespaces).isEmpty ? nil : Money.parse(warning)
        a.number = number
        a.colorHex = colorHex.map(Hex.format)
        a.symbolName = symbolName
        do { try context.save(); dismiss() }
        catch { context.rollback(); self.error = error.localizedDescription }
    }
}
```

Réécrire entièrement `MacMoney/Views/Import/ImportView.swift` (même logique, habillage du thème) :

```swift
import SwiftData
import SwiftUI

struct ImportView: View {
    var storeURL: URL
    /// Appelé après un import réussi pour que le reste de l'application se rafraîchisse.
    var onDataReplaced: () -> Void = {}
    @Environment(\.modelContext) private var context
    @Environment(\.theme) private var theme
    @Query private var accounts: [Account]
    @State private var source = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent("Library/Mobile Documents/com~apple~CloudDocs/Documents/COMPTES/2023.cdb")
    @State private var report: IComptaImporter.Report?
    @State private var error: String?
    @State private var running = false
    @State private var progress = ""
    @State private var confirmReplace = false

    var body: some View {
        let p = theme.palette
        VStack(alignment: .leading, spacing: 12) {
            ThemedTitle(text: "Reprendre les données d'iCompta")
            Text("Le fichier est copié puis lu ; l'original n'est jamais modifié. Une sauvegarde de la base est faite avant l'import.")
            HStack {
                Text("Fichier :")
                Text(source.path).lineLimit(1).truncationMode(.middle)
                    .padding(.horizontal, 5).padding(.vertical, 3).themedFieldBackground()
                Button("Choisir…", action: choose).buttonStyle(ThemedButtonStyle()).disabled(running)
            }
            HStack {
                Button(running ? "Import en cours…" : "Importer") { start(replace: false) }
                    .buttonStyle(ThemedButtonStyle(prominent: true)).disabled(running || !accounts.isEmpty)
                if !accounts.isEmpty {
                    Button("Tout remplacer…") { confirmReplace = true }.buttonStyle(ThemedButtonStyle()).disabled(running)
                    Text("La base contient déjà \(accounts.count) compte(s).").foregroundStyle(p.registerSecondaryText.color)
                }
            }
            if running { Text(progress).font(theme.font(12, weight: .semibold)) }
            if let error { Text(error).foregroundStyle(p.debit.color) }
            if let report { ReportTable(report: report) }
            Spacer()
        }
        .font(theme.bodyFont)
        .foregroundStyle(p.registerText.color)
        .padding(20)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .themedSurface(.window)
        .navigationTitle("Importer")
        .confirmationDialog("Effacer toutes les données de Mac Money et réimporter iCompta ?", isPresented: $confirmReplace) {
            Button("Tout remplacer", role: .destructive) { start(replace: true) }
        }
    }

    private func choose() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.init(filenameExtension: "cdb") ?? .data]
        panel.directoryURL = source.deletingLastPathComponent()
        if panel.runModal() == .OK, let url = panel.url { source = url }
    }

    private func start(replace: Bool) {
        guard !running else { return }
        running = true
        error = nil
        report = nil
        progress = "Sauvegarde de la base…"
        Task {
            defer { running = false; progress = "" }
            do {
                try context.save()
                _ = try Backup.run(storeURL: storeURL, reason: "avant-import-icompta")
                progress = "Import en cours (lecture, conversion et contrôle)… cela peut prendre quelques secondes."
                // Laisse l'interface afficher le message avant le travail synchrone.
                try? await Task.sleep(for: .milliseconds(150))
                report = try IComptaImporter.run(source: source, context: context, replaceExisting: replace)
                try AccountStore.assignMissingKeys(context: context)
                onDataReplaced()
            } catch IComptaImporter.ImportError.inconsistent(let r) {
                report = r
                error = IComptaImporter.ImportError.inconsistent(r).localizedDescription
            } catch {
                self.error = error.localizedDescription
            }
        }
    }
}

private struct ReportTable: View {
    var report: IComptaImporter.Report
    @Environment(\.theme) private var theme

    var body: some View {
        let p = theme.palette
        VStack(alignment: .leading, spacing: 4) {
            Text(report.isConsistent ? "Contrôle réussi — comparez les soldes avec ceux d'iCompta."
                                     : "Écarts trouvés — rien n'a été importé.")
                .font(theme.font(12, weight: .semibold)).foregroundStyle((report.isConsistent ? p.credit : p.debit).color)
            if report.droppedRows > 0 {
                Text("\(report.droppedRows) opération(s) non importée(s) (compte inconnu ou date illisible).").foregroundStyle(p.debit.color)
            }
            if report.unparseableAmounts > 0 {
                Text("\(report.unparseableAmounts) montant(s) illisible(s).").foregroundStyle(p.debit.color)
            }
            if report.unknownCategoryRefs > 0 {
                Text("Avertissement : \(report.unknownCategoryRefs) ventilation(s) avec une catégorie inconnue (importées sans catégorie).")
            }
            if report.unlinkedTransfers > 0 {
                Text("Avertissement : \(report.unlinkedTransfers) virement(s) vers une opération absente ou annulée (importés comme opérations simples).")
            }
            if report.adjustedSplits > 0 {
                Text("Avertissement : \(report.adjustedSplits) opération(s) dont les ventilations ont été ramenées au montant de l'opération.")
            }
            if report.sameAccountTransfers > 0 {
                Text("Avertissement : \(report.sameAccountTransfers) virement(s) dont les deux côtés sont dans le même compte (importés comme opérations simples).")
            }
            if report.splitTransfers > 0 {
                Text("Avertissement : \(report.splitTransfers) virement(s) impliquant une opération ventilée ou en chaîne (non liés).")
            }
            Text("Ventilations : \(report.importedSplitCount) importée(s) / \(report.sourceSplitCount) dans le fichier.")
            Text("\(report.categories) catégories, \(report.payees) bénéficiaires, \(report.skippedCanceled) opération(s) annulée(s) ignorée(s).")
            ScrollView {
                VStack(spacing: 0) {
                    HStack {
                        Text("Compte").frame(maxWidth: .infinity, alignment: .leading)
                        Text("Opérations").frame(width: 120, alignment: .trailing)
                        Text("Solde du jour").frame(width: 130, alignment: .trailing)
                        Text("État").frame(width: 60)
                    }
                    .font(theme.font(12, weight: .semibold)).padding(6)
                    ForEach(Array(report.lines.enumerated()), id: \.element.id) { i, l in
                        HStack {
                            Text(l.accountName).frame(maxWidth: .infinity, alignment: .leading)
                            Text("\(l.importedCount) / \(l.sourceCount)").frame(width: 120, alignment: .trailing)
                            Text(Money.format(l.balanceTodayCents, currency: true)).frame(width: 130, alignment: .trailing)
                            Text(l.isConsistent ? "OK" : "ÉCART").foregroundStyle((l.isConsistent ? p.credit : p.debit).color).frame(width: 60)
                        }
                        .monospacedDigit().padding(.horizontal, 6).padding(.vertical, 3)
                        .background((i % 2 == 0 ? p.paperAlt : p.paper).color)
                    }
                }
            }
            .background(PaperBackground())
            .frame(maxHeight: 420)
        }
    }
}
```

Dans l'ancien `MacMoney/Views/MainView.swift` (Windows 95, supprimé à la tâche suivante), adapter les deux appels pour que l'ensemble compile :

```bash
sed -i '' 's/case .home: HomeView(onOpenAccount: { selectedAccount = $0; screen = Screen.register.rawValue }).id(dataVersion)/case .home: HomeView(onOpenAccount: { _ in screen = Screen.register.rawValue }).id(dataVersion)/' MacMoney/Views/MainView.swift
sed -i '' 's/case .accounts: AccountsView().id(dataVersion)/case .accounts: Color.clear/' MacMoney/Views/MainView.swift
```

Vérifier : `grep -n "HomeView\|AccountsView" MacMoney/Views/MainView.swift` montre les deux lignes modifiées.

- [ ] **Step 4 : vérifier**

Run : `scripts/test.sh`
Expected : `TESTS OK`.

- [ ] **Step 5 : commit**

```bash
git add -A MacMoney/Views MacMoneyTests/ScreenSmokeTests.swift
git commit -m "Accueil, fiche d'un compte (couleur, icône, seuil) et import habillés

Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>"
```

---

### Task 15 : Fenêtre principale, réglages et retrait de Windows 95

**Files :**
- Modify : `MacMoney/Views/MainWindow.swift` (ajout de `MainWindow`), `MacMoney/MacMoneyApp.swift` (réécrit)
- Create : `MacMoney/Views/Settings/AppearanceSettingsView.swift`
- Delete : `MacMoney/Views/Win95/`, `MacMoney/Views/MainView.swift`, `MacMoney/Views/Register/RegisterView.swift`, `MacMoney/Views/Register/RegisterRow.swift`, `MacMoney/Views/Register/EntryLine.swift`, `MacMoneyTests/Win95SmokeTests.swift`
- Test : `MacMoneyTests/ScreenSmokeTests.swift` (ajout)

- [ ] **Step 1 : test de rendu qui échoue**

Ajouter à `ScreenSmokeTests` :

```swift
    func testMainWindowAndSettingsRender() {
        renderInEveryTheme({ MainWindow(storeURL: URL(fileURLWithPath: "/dev/null"), backupWarning: nil) },
                           size: CGSize(width: 1280, height: 800))
        renderInEveryTheme({ AppearanceSettingsView() }, size: CGSize(width: 520, height: 420))
    }
```

- [ ] **Step 2 : vérifier l'échec**

Run : `scripts/test.sh -only-testing:MacMoneyTests/ScreenSmokeTests`
Expected : échec de compilation (`MainWindow`, `AppearanceSettingsView` inconnus).

- [ ] **Step 3 : implémenter**

Supprimer l'interface Windows 95 :

```bash
git rm -r MacMoney/Views/Win95
git rm MacMoney/Views/MainView.swift MacMoney/Views/Register/RegisterView.swift MacMoney/Views/Register/RegisterRow.swift MacMoney/Views/Register/EntryLine.swift MacMoneyTests/Win95SmokeTests.swift
```

Ajouter à la fin de `MacMoney/Views/MainWindow.swift` :

```swift
struct MainWindow: View {
    var storeURL: URL
    var backupWarning: String?
    @Environment(\.modelContext) private var context
    @Environment(\.undoManager) private var undoManager
    @Environment(\.theme) private var theme
    @Query(sort: [SortDescriptor(\Account.order), SortDescriptor(\Account.name)]) private var accounts: [Account]
    @State private var destination: Destination = .home
    @State private var commands = RegisterCommands()
    /// Incrémenté quand les données sont remplacées (import) : recrée les écrans qui affichent des objets.
    @State private var dataVersion = 0
    @State private var editingAccount: Account?
    @State private var creatingAccount = false

    private var showsAccount: Bool { if case .account = destination { true } else { false } }

    var body: some View {
        NavigationSplitView {
            SidebarView(destination: $destination, onEditAccount: { editingAccount = $0 }, onNewAccount: { creatingAccount = true })
                .id(dataVersion)
                .navigationSplitViewColumnWidth(min: 210, ideal: 260, max: 380)
        } detail: {
            detail.id(dataVersion)
        }
        .toolbar(id: "main") {
            ToolbarItem(id: "nouvelle", placement: .primaryAction) {
                Button { commands.newTransaction += 1 } label: { Label("Nouvelle opération", systemImage: "plus.circle.fill") }
                    .keyboardShortcut("n", modifiers: .command)
                    .disabled(!showsAccount)
            }
            ToolbarItem(id: "pointer", placement: .primaryAction) {
                Button { commands.toggleCleared += 1 } label: { Label("Pointer", systemImage: "checkmark.circle") }
                    .keyboardShortcut("k", modifiers: .command)
                    .disabled(!showsAccount)
            }
            ToolbarItem(id: "rapprocher", placement: .primaryAction) {
                Button { commands.reconcile += 1 } label: { Label("Rapprocher", systemImage: "scale.3d") }
                    .disabled(!showsAccount)
            }
            ToolbarItem(id: "importer", placement: .primaryAction) {
                Button { destination = .importer } label: { Label("Importer", systemImage: "tray.and.arrow.down.fill") }
            }
            ToolbarItem(id: "banques", placement: .primaryAction) {
                Button {} label: { Label("Synchroniser les banques", systemImage: "arrow.triangle.2.circlepath") }
                    .disabled(true)
                    .help("Synchronisation bancaire : arrive à l'étape 2")
            }
            ToolbarItem(id: "compte", placement: .primaryAction, showsByDefault: false) {
                Button { creatingAccount = true } label: { Label("Nouveau compte", systemImage: "folder.badge.plus") }
            }
        }
        .toolbarBackground(theme.toolbarGradient, for: .windowToolbar)
        .toolbarBackground(.visible, for: .windowToolbar)
        .toolbarColorScheme(theme.palette.toolbarIsDark ? .dark : .light, for: .windowToolbar)
        .safeAreaInset(edge: .top, spacing: 0) {
            if let backupWarning {
                Text(backupWarning).font(theme.font(11)).foregroundStyle(theme.palette.debit.color)
                    .frame(maxWidth: .infinity, alignment: .leading).padding(6)
                    .background(theme.palette.paper.color)
            }
        }
        .sheet(item: $editingAccount) { AccountEditorSheet(account: $0) }
        .sheet(isPresented: $creatingAccount) { AccountEditorSheet(account: nil) }
        .onAppear { context.undoManager = undoManager }
    }

    @ViewBuilder private var detail: some View {
        switch destination {
        case .home:
            HomeView(onOpenAccount: { destination = .account($0) })
        case .account(let key):
            if let a = accounts.first(where: { $0.key == key }) {
                AccountDetailView(account: a, commands: commands).id(key)
            } else {
                ContentUnavailableView("Compte introuvable", systemImage: "questionmark.folder")
            }
        case .importer:
            ImportView(storeURL: storeURL, onDataReplaced: { destination = .home; dataVersion += 1 })
        default:
            ContentUnavailableView(destination.title, systemImage: destination.symbol,
                                   description: Text("Arrive dans une prochaine étape."))
        }
    }
}
```

Créer `MacMoney/Views/Settings/AppearanceSettingsView.swift` :

```swift
import SwiftUI

/// Réglages (⌘,), onglet Apparence.
struct AppearanceSettingsView: View {
    @Environment(AppPreferences.self) private var prefs

    var body: some View {
        @Bindable var prefs = prefs
        TabView {
            Form {
                Picker("Thème", selection: $prefs.theme) {
                    ForEach(ThemeID.allCases) { Text($0.label).tag($0) }
                }
                Picker("Apparence", selection: $prefs.appearance) {
                    ForEach(Appearance.allCases) { Text($0.label).tag($0) }
                }
                HStack {
                    ColorPicker("Couleur d'accent", selection: accentBinding, supportsOpacity: false)
                    Button("Par défaut") { prefs.setAccentHex(nil, for: prefs.theme) }
                        .disabled(prefs.accentHex(for: prefs.theme) == nil)
                }
                Picker("Densité", selection: $prefs.density) {
                    ForEach(Density.allCases) { Text($0.label).tag($0) }
                }
                Slider(value: $prefs.textScale, in: AppPreferences.textScaleRange, step: 0.05) {
                    Text("Taille du texte")
                } minimumValueLabel: { Text("A").font(.system(size: 10)) } maximumValueLabel: { Text("A").font(.system(size: 16)) }
                Toggle("Lignes alternées dans le registre", isOn: $prefs.alternatingRows)
                Toggle("Soldes dans la barre latérale", isOn: $prefs.showSidebarBalances)
                Toggle("Afficher les comptes cachés", isOn: $prefs.showHiddenAccounts)
                Toggle("Fiche de l'opération sous le registre", isOn: $prefs.inspectorVisible)
            }
            .formStyle(.grouped)
            .tabItem { Label("Apparence", systemImage: "paintpalette") }
        }
        .frame(width: 520, height: 420)
    }

    private var accentBinding: Binding<Color> {
        Binding(get: { (prefs.accentHex(for: prefs.theme) ?? prefs.theme.palette(dark: false).accent).color },
                set: { prefs.setAccentHex(Hex.from($0), for: prefs.theme) })
    }
}
```

Réécrire entièrement `MacMoney/MacMoneyApp.swift` :

```swift
import SwiftData
import SwiftUI

@main
struct MacMoneyApp: App {
    static var isRunningTests: Bool { ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil }
    @State private var prefs = AppPreferences()

    var body: some Scene {
        Window("Mac Money 2026", id: "main") {
            if Self.isRunningTests { Text("Tests") } else { RootView().themed(prefs) }
        }
        .defaultSize(width: 1280, height: 820)
        Settings {
            AppearanceSettingsView().themed(prefs)
        }
    }
}

extension View {
    /// Injecte les préférences et le thème actif (selon le mode clair / sombre affiché).
    func themed(_ prefs: AppPreferences) -> some View { modifier(ThemedRoot(prefs: prefs)) }
}

private struct ThemedRoot: ViewModifier {
    var prefs: AppPreferences
    @Environment(\.colorScheme) private var colorScheme

    func body(content: Content) -> some View {
        let theme = prefs.resolvedTheme(dark: colorScheme == .dark)
        content
            .environment(prefs)
            .environment(\.theme, theme)
            .tint(theme.accent.color)
            .preferredColorScheme(prefs.appearance.colorScheme)
    }
}

struct RootView: View {
    @State private var container: ModelContainer?
    @State private var error: String?
    @State private var folder = AppSettings.dataFolder
    @State private var backupWarning: String?
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.theme) private var theme

    var body: some View {
        Group {
            if let container {
                MainWindow(storeURL: DataLocation.storeURL(in: folder), backupWarning: backupWarning).modelContainer(container)
            } else if let error {
                VStack(spacing: 12) {
                    ThemedTitle(text: "Impossible d'ouvrir les données")
                    Text(error).foregroundStyle(theme.palette.registerText.color)
                    Text("L'ancienne base de Comptes 95 n'a pas été modifiée.").font(theme.font(11))
                        .foregroundStyle(theme.palette.registerSecondaryText.color)
                    HStack {
                        Button("Choisir un dossier…", action: chooseFolder).buttonStyle(ThemedButtonStyle())
                        Button("Réessayer", action: open).buttonStyle(ThemedButtonStyle(prominent: true))
                    }
                }
                .padding(30)
                .themedSurface(.inspector)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .themedSurface(.window)
            } else {
                Color.clear.themedSurface(.window)
            }
        }
        .frame(minWidth: 1000, minHeight: 640)
        .onAppear { if container == nil { open() } }
        .onChange(of: scenePhase) { _, phase in
            // La sauvegarde en ligne SQLite est sûre même base ouverte.
            if phase == .active, container != nil { runDailyBackup() }
        }
    }

    private func open() {
        do {
            // Reprise de la base Comptes 95 (copie ; l'ancienne reste intacte).
            _ = try DataMigration.migrateIfNeeded(legacyFolder: AppSettings.legacyFolder, newFolder: folder)
            // Sauvegarde du jour avant toute ouverture de la base ; un échec n'empêche pas l'ouverture.
            runDailyBackup()
            let opened = try DataLocation.openContainer(folder: folder)
            try AccountStore.assignMissingKeys(context: opened.mainContext)
            container = opened
            error = nil
        } catch {
            self.error = error.localizedDescription
        }
    }

    private func runDailyBackup() {
        do {
            _ = try Backup.dailyIfNeeded(storeURL: DataLocation.storeURL(in: folder))
            backupWarning = nil
        } catch {
            backupWarning = "Sauvegarde du jour impossible : \(error.localizedDescription)"
        }
    }

    private func chooseFolder() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.prompt = "Choisir"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        AppSettings.dataFolder = url
        folder = url
        open()
    }
}
```

Vérifier qu'il ne reste aucune trace de l'ancienne interface :

Run : `grep -rn "Win95\|RegisterContainer\|EntryLine\|TransactionEditor\|AccountsView\|MainView" MacMoney MacMoneyTests`
Expected : aucune ligne.

- [ ] **Step 4 : vérifier**

Run : `scripts/test.sh`
Expected : `TESTS OK`.

- [ ] **Step 5 : lancer l'app (sur une copie de données) et vérifier à l'œil**

Préparer un dossier de données fictif pour ne pas toucher aux vraies données :

```bash
defaults write fr.glecomte.MacMoney dataFolderPath "/private/tmp/claude-501/s/427033927295/scratchpad/mm-essai"
scripts/build.sh
open "$HOME/Library/Developer/Xcode/DerivedData/MacMoney-cli/Build/Products/Debug/MacMoney.app"
```

Vérifier, dans l'ordre :
1. La fenêtre s'ouvre en thème Livre coloré (barre d'outils brune, colonne bleu nuit).
2. Clic droit dans la barre latérale > Nouveau compte… : créer « Courant fictif » avec une couleur ; il apparaît avec sa pastille.
3. Le compte ouvert, saisir une opération dans la fiche du bas (bénéficiaire, débit, catégorie), Entrée : la ligne apparaît dans le registre, la barre d'état se met à jour.
4. Cliquer la ligne : la fiche se remplit ; modifier le montant, cliquer une autre ligne : la modification est enregistrée.
5. ⌘Z annule la dernière modification.
6. Clic sur ✓ : pointé ; « Rapprocher… » ouvre la feuille.
7. Clic droit sur l'en-tête du registre : masquer « Mémo » ; changer de compte et revenir : la colonne reste masquée.
8. ⌘, : passer en Aqua, puis macOS, puis Sombre : toute l'interface suit sans redémarrer.
9. Clic droit sur la barre d'outils > Personnaliser la barre d'outils… : la feuille de personnalisation s'ouvre.

Puis remettre le réglage :

```bash
osascript -e 'quit app "MacMoney"'
defaults delete fr.glecomte.MacMoney dataFolderPath
```

Noter tout écart et le corriger avant le commit (les corrections suivent le même cycle test → code → `scripts/test.sh`).

- [ ] **Step 6 : commit**

```bash
git add -A MacMoney MacMoneyTests
git commit -m "Fenêtre façon iCompta, barre d'outils personnalisable, réglages d'apparence ; retrait de Windows 95

Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>"
```

---

### Task 16 : Documentation, essai sur copie des vraies données et installation

**Files :**
- Modify : `README.md`, `CHANGELOG.md`

- [ ] **Step 1 : README**

Lire `README.md`, puis remplacer partout « Comptes 95 » par « Mac Money 2026 », `Comptes95` par `MacMoney` (dossiers, app, scripts), et remplacer toute description du style Windows 95 par ce paragraphe :

```markdown
Fenêtre organisée comme iCompta : comptes et groupes à gauche, registre au centre, fiche de
l'opération en bas. Trois thèmes au choix dans les réglages (⌘,) : **Livre coloré** (par défaut),
**Aqua** et **macOS**, chacun en clair et en sombre, avec couleur d'accent, densité et taille du
texte réglables. Colonnes du registre personnalisables par compte (clic droit sur l'en-tête),
barre d'outils personnalisable (clic droit sur la barre).

Au premier lancement, la base de Comptes 95 (`Documents/COMPTES/Comptes95/Comptes95.store`) est
copiée vers `Documents/COMPTES/MacMoney/MacMoney.store` ; l'ancien dossier n'est jamais supprimé.
```

Vérifier : `grep -n "Comptes 95\|Comptes95\|Windows 95" README.md` ne renvoie que la phrase sur la reprise de la base.

- [ ] **Step 2 : CHANGELOG**

Insérer en tête de `CHANGELOG.md`, juste sous `# Journal des versions` :

```markdown
## 2.0 — décembre 2026 — Mac Money 2026

Comptes 95 devient Mac Money 2026 :

- nouvelle fenêtre façon iCompta : barre latérale des comptes (groupes repliables, couleur et icône
  par compte, soldes, glisser-déposer), registre en tableau, fiche de l'opération en bas ;
- trois thèmes (Livre coloré, Aqua, macOS), en clair et en sombre, couleur d'accent, densité et
  taille du texte réglables ;
- colonnes du registre affichables, déplaçables et mémorisées par compte ; recherche dans le compte ;
- barre d'outils personnalisable ; annulation (⌘Z) ;
- reprise automatique de la base de Comptes 95 (copie, ancienne base conservée).
```

- [ ] **Step 3 : essai sur une copie des vraies données (totaux seulement)**

```bash
ESSAI=/private/tmp/claude-501/s/427033927295/scratchpad/mm-reel
rm -rf "$ESSAI"; mkdir -p "$ESSAI"
cp "$HOME/Library/Mobile Documents/com~apple~CloudDocs/Documents/COMPTES/Comptes95/Comptes95.store"* "$ESSAI/"
defaults write fr.glecomte.MacMoney dataFolderPath "$ESSAI"
open "$HOME/Library/Developer/Xcode/DerivedData/MacMoney-cli/Build/Products/Debug/MacMoney.app"
```

(`Comptes95.store` et ses fichiers `-wal`/`-shm` sont copiés ensemble ; le dossier choisi étant le même pour l'ancienne et la nouvelle base, la migration crée `MacMoney.store` à côté.)

Vérifier, sans noter aucun nom, montant ou libellé réel dans la conversation ou le dépôt :
1. `ls "$ESSAI"` montre `MacMoney.store` et `LISEZ-MOI-donnees-deplacees.txt`.
2. Le **total** de l'accueil est identique au total affiché par Comptes 95 1.0 (ou iCompta) pour la même date.
3. Le **nombre de comptes** dans la barre latérale est le même (36 attendus).
4. Le registre du plus gros compte défile sans saccade. S'il saccade, le signaler à l'utilisateur : la spec prévoit alors de passer la grille en `NSTableView` (travail à planifier séparément).

Puis nettoyer :

```bash
osascript -e 'quit app "MacMoney"'
defaults delete fr.glecomte.MacMoney dataFolderPath
rm -rf /private/tmp/claude-501/s/427033927295/scratchpad/mm-reel /private/tmp/claude-501/s/427033927295/scratchpad/mm-essai
```

- [ ] **Step 4 : tests complets**

Run : `scripts/test.sh`
Expected : `TESTS OK`.

- [ ] **Step 5 : commit**

```bash
git add README.md CHANGELOG.md
git commit -m "Documentation de Mac Money 2026 (version 2.0)

Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>"
```

- [ ] **Step 6 : installation — seulement avec l'accord de l'utilisateur**

Demander à l'utilisateur s'il veut installer la version 2.0 dans `/Applications` maintenant. Si oui :

Run : `scripts/install.sh`
Expected : `Installé : /Applications/MacMoney.app`. Au premier lancement réel, la base de `Documents/COMPTES/Comptes95` est copiée vers `Documents/COMPTES/MacMoney` (l'ancienne reste intacte). Comptes 95 1.0 (`/Applications/Comptes95.app`) n'est pas supprimé.
