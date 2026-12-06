# Comptes 95 — Plan 1 : socle et import iCompta

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** une app macOS « Comptes 95 » utilisable au quotidien : comptes, registre au style Windows 95
avec saisie, ventilations, virements, pointage et rapprochement, et reprise complète du fichier iCompta
avec rapport de contrôle.

**Architecture:** SwiftUI + SwiftData. Logique pure (montants, soldes, saisie, rapprochement, lecture et
conversion iCompta) séparée des vues et testée. Base SwiftData dans `Documents/COMPTES/Comptes95/`.
Composants Windows 95 maison (`Views/Win95/`). Montants en **centimes entiers** (`Int`), jamais en
`Double`.

**Tech Stack:** Swift 5 (mode de langage), SwiftUI, SwiftData, SQLite3 (C, lecture iCompta), XCTest,
XcodeGen, macOS 27.

Spécification : `docs/superpowers/specs/2026-12-06-comptes95-design.md`. Plans suivants (un par
étape 3 à 8 de la spécification) : charges fixes + FFMO, relevés en fichier, échéances, budget,
rapports, synchronisation bancaire.

---

## Règles permanentes

- Dépôt **privé** mais données réelles jamais committées : tests avec données **fictives** uniquement
  (`.gitignore` exclut déjà `*.cdb`, `*.xlsm`, `*.store*`).
- Ne jamais ouvrir l'original `Documents/COMPTES/2023.cdb` : l'importeur travaille toujours sur une
  copie temporaire.
- Commits en français, message + ligne vide + `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>`.
- Tests : `scripts/test.sh` doit afficher `TESTS OK` ; une classe :
  `scripts/test.sh -only-testing:Comptes95Tests/<Classe>`.
- Ne pas lancer l'app depuis un agent (pas d'interface disponible) ; la compilation suffit.

## Structure des fichiers

```
project.yml
scripts/test.sh, build.sh, install.sh, make-dmg.sh, LISEZ-MOI.txt
Comptes95/
  Comptes95App.swift            point d'entrée, RootView (ouverture de la base)
  AppSettings.swift             dossier des données
  Logic/
    Money.swift                 centimes ⇄ texte « 1 234,56 »
    Ledger.swift                soldes (courant, pointé, final, à date)
    CategoryPath.swift          « Maison › Énergie » ⇄ arbre
    PayeeCompleter.swift        complétion des bénéficiaires
    RegisterEntry.swift         saisie d'une ligne → opération
    Reconciliation.swift        rapprochement
  Models/
    Models.swift                AccountGroup, Account, Transaction, Split, Category, Payee
  Services/
    DataLocation.swift          emplacement de la base, ouverture du conteneur
    Backup.swift                sauvegardes (avant import, quotidienne, 30 gardées)
    TransactionStore.swift      création / modification / suppression (virements inclus)
  Import/
    IComptaReader.swift         lecture SQLite brute → lignes
    IComptaImporter.swift       lignes → modèles + rapport de contrôle
  Views/
    Win95/Win95.swift           palette, police, relief, bouton, panneau
    Win95/Win95Bars.swift       barre d'outils, onglets, barre d'état
    MainView.swift              fenêtre : barre d'outils + écran courant
    HomeView.swift              accueil (soldes)
    Register/RegisterView.swift registre d'un compte
    Register/RegisterRow.swift  ligne du registre
    Register/EntryLine.swift    ligne de saisie
    Register/TransactionEditor.swift  modification + ventilations
    Register/ReconcileSheet.swift     rapprochement
    Accounts/AccountsView.swift comptes et groupes
    Import/ImportView.swift     import iCompta + rapport
Comptes95Tests/
  MoneyTests, LedgerTests, CategoryPathTests, PayeeCompleterTests, RegisterEntryTests,
  ReconciliationTests, ModelsTests, BackupTests, TransactionStoreTests,
  IComptaFixture.swift (fabrique un faux .cdb), IComptaReaderTests, IComptaImporterTests,
  Win95SmokeTests
```

---

### Task 1 : squelette du projet

**Files:**
- Create: `project.yml`, `scripts/test.sh`, `scripts/build.sh`, `scripts/install.sh`,
  `scripts/make-dmg.sh`, `scripts/LISEZ-MOI.txt`, `Comptes95/Comptes95App.swift`,
  `Comptes95/Assets.xcassets/Contents.json`, `Comptes95/Assets.xcassets/AccentColor.colorset/Contents.json`,
  `Comptes95/Assets.xcassets/AppIcon.appiconset/Contents.json`, `Comptes95Tests/SmokeTests.swift`

- [ ] **Step 1 : `project.yml`**

```yaml
name: Comptes95
options:
  bundleIdPrefix: fr.glecomte
  deploymentTarget:
    macOS: "27.0"
  createIntermediateGroups: true
settings:
  base:
    SWIFT_VERSION: "5.0"
    MARKETING_VERSION: "1.0"
    CURRENT_PROJECT_VERSION: "1"
    CODE_SIGN_STYLE: Manual
    CODE_SIGN_IDENTITY: "-"
    DEVELOPMENT_TEAM: ""
targets:
  Comptes95:
    type: application
    platform: macOS
    sources:
      - Comptes95
    settings:
      base:
        PRODUCT_BUNDLE_IDENTIFIER: fr.glecomte.Comptes95
        PRODUCT_NAME: Comptes95
        GENERATE_INFOPLIST_FILE: YES
        INFOPLIST_KEY_CFBundleDisplayName: "Comptes 95"
        INFOPLIST_KEY_LSApplicationCategoryType: public.app-category.finance
        INFOPLIST_KEY_NSHumanReadableCopyright: "© 2026 Guillaume LECOMTE"
        CFBundleDevelopmentRegion: fr
        DEVELOPMENT_LANGUAGE: fr
        ENABLE_APP_SANDBOX: NO
        ENABLE_HARDENED_RUNTIME: NO
        ASSETCATALOG_COMPILER_GLOBAL_ACCENT_COLOR_NAME: AccentColor
        ASSETCATALOG_COMPILER_APPICON_NAME: AppIcon
  Comptes95Tests:
    type: bundle.unit-test
    platform: macOS
    sources:
      - Comptes95Tests
    dependencies:
      - target: Comptes95
    settings:
      base:
        GENERATE_INFOPLIST_FILE: YES
        PRODUCT_BUNDLE_IDENTIFIER: fr.glecomte.Comptes95Tests
        TEST_HOST: "$(BUILT_PRODUCTS_DIR)/Comptes95.app/Contents/MacOS/Comptes95"
        BUNDLE_LOADER: "$(TEST_HOST)"
schemes:
  Comptes95:
    build:
      targets:
        Comptes95: all
        Comptes95Tests: [test]
    test:
      targets:
        - Comptes95Tests
```

- [ ] **Step 2 : scripts** (rendre exécutables avec `chmod +x scripts/*.sh`)

`scripts/test.sh` :
```zsh
#!/bin/zsh
set -euo pipefail
cd "$(dirname "$0")/.."
xcodegen generate --quiet
xcodebuild test \
  -project Comptes95.xcodeproj \
  -scheme Comptes95 \
  -destination 'platform=macOS' \
  -derivedDataPath "$HOME/Library/Developer/Xcode/DerivedData/Comptes95-cli" \
  -quiet "$@"
echo "TESTS OK"
```

`scripts/build.sh` :
```zsh
#!/bin/zsh
set -euo pipefail
cd "$(dirname "$0")/.."
xcodegen generate --quiet
xcodebuild build \
  -project Comptes95.xcodeproj \
  -scheme Comptes95 \
  -configuration "${CONFIGURATION:-Debug}" \
  -destination 'platform=macOS' \
  -derivedDataPath "$HOME/Library/Developer/Xcode/DerivedData/Comptes95-cli" \
  -quiet
echo "BUILD OK: $HOME/Library/Developer/Xcode/DerivedData/Comptes95-cli/Build/Products/${CONFIGURATION:-Debug}/Comptes95.app"
```

`scripts/install.sh` :
```zsh
#!/bin/zsh
set -euo pipefail
cd "$(dirname "$0")/.."
osascript -e 'quit app "Comptes95"' 2>/dev/null || true
CONFIGURATION=Release scripts/build.sh
APP="$HOME/Library/Developer/Xcode/DerivedData/Comptes95-cli/Build/Products/Release/Comptes95.app"
rm -rf "/Applications/Comptes95.app"
cp -R "$APP" "/Applications/"
touch "/Applications/Comptes95.app"
/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -f "/Applications/Comptes95.app" || true
echo "Installé : /Applications/Comptes95.app"
```

`scripts/make-dmg.sh` :
```zsh
#!/bin/zsh
set -euo pipefail
cd "$(dirname "$0")/.."
CONFIGURATION=Release scripts/build.sh
APP="$HOME/Library/Developer/Xcode/DerivedData/Comptes95-cli/Build/Products/Release/Comptes95.app"
VERSION=$(/usr/libexec/PlistBuddy -c "Print CFBundleShortVersionString" "$APP/Contents/Info.plist")
STAGE=$(mktemp -d)
trap 'rm -rf "$STAGE"' EXIT
cp -R "$APP" "$STAGE/"
ln -s /Applications "$STAGE/Applications"
cp scripts/LISEZ-MOI.txt "$STAGE/LISEZ-MOI.txt"
mkdir -p dist
DMG="dist/Comptes95-$VERSION.dmg"
hdiutil create -volname "Comptes 95 $VERSION" -srcfolder "$STAGE" -ov -format UDZO "$DMG" >/dev/null
echo "Installeur : $PWD/$DMG"
```

`scripts/LISEZ-MOI.txt` :
```
Comptes 95 — comptes personnels
Créé par Guillaume LECOMTE

Installation : glisser Comptes95 dans le dossier Applications.
Premier lancement : clic droit sur l'app > Ouvrir (app non signée).
Les données sont dans Documents/COMPTES/Comptes95 (iCloud Drive).
```

- [ ] **Step 3 : catalogue d'images minimal**

`Comptes95/Assets.xcassets/Contents.json` :
```json
{ "info" : { "author" : "xcode", "version" : 1 } }
```
`Comptes95/Assets.xcassets/AccentColor.colorset/Contents.json` (bleu marine) :
```json
{ "colors" : [ { "color" : { "color-space" : "srgb", "components" : { "alpha" : "1.000", "blue" : "0.502", "green" : "0.000", "red" : "0.000" } }, "idiom" : "universal" } ], "info" : { "author" : "xcode", "version" : 1 } }
```
`Comptes95/Assets.xcassets/AppIcon.appiconset/Contents.json` :
```json
{ "images" : [ { "idiom" : "mac", "scale" : "1x", "size" : "512x512" }, { "idiom" : "mac", "scale" : "2x", "size" : "512x512" } ], "info" : { "author" : "xcode", "version" : 1 } }
```

- [ ] **Step 4 : point d'entrée provisoire** `Comptes95/Comptes95App.swift`

```swift
import SwiftUI

@main
struct Comptes95App: App {
    static var isRunningTests: Bool { ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil }

    var body: some Scene {
        WindowGroup("Comptes 95") {
            if Self.isRunningTests { Text("Tests") } else { Text("Comptes 95") }
        }
        .defaultSize(width: 1280, height: 820)
    }
}
```

- [ ] **Step 5 : test de fumée** `Comptes95Tests/SmokeTests.swift`

```swift
import XCTest
@testable import Comptes95

final class SmokeTests: XCTestCase {
    func testRunsUnderTests() {
        XCTAssertTrue(Comptes95App.isRunningTests)
    }
}
```

- [ ] **Step 6 : lancer** `scripts/test.sh` → `TESTS OK`.

- [ ] **Step 7 : commit**

```bash
git add -A
git commit -m "Squelette du projet Comptes 95"
```

---

### Task 2 : montants (`Money`)

**Files:**
- Create: `Comptes95/Logic/Money.swift`
- Test: `Comptes95Tests/MoneyTests.swift`

- [ ] **Step 1 : tests**

```swift
import XCTest
@testable import Comptes95

final class MoneyTests: XCTestCase {
    func testFormat() {
        XCTAssertEqual(Money.format(0), "0,00")
        XCTAssertEqual(Money.format(8420), "84,20")
        XCTAssertEqual(Money.format(-31250), "-312,50")
        XCTAssertEqual(Money.format(123456789), "1\u{00A0}234\u{00A0}567,89")
        XCTAssertEqual(Money.format(-5), "-0,05")
    }

    func testFormatWithCurrency() {
        XCTAssertEqual(Money.format(245000, currency: true), "2\u{00A0}450,00\u{00A0}€")
    }

    func testParseUserInput() {
        XCTAssertEqual(Money.parse("84,20"), 8420)
        XCTAssertEqual(Money.parse("84.20"), 8420)
        XCTAssertEqual(Money.parse(" 1 234,5 "), 123450)
        XCTAssertEqual(Money.parse("1\u{00A0}234,56"), 123456)
        XCTAssertEqual(Money.parse("1.234,56"), 123456)
        XCTAssertEqual(Money.parse("1,234.56"), 123456)
        XCTAssertEqual(Money.parse("-12"), -1200)
        XCTAssertEqual(Money.parse("12 €"), 1200)
        XCTAssertNil(Money.parse(""))
        XCTAssertNil(Money.parse("abc"))
        XCTAssertNil(Money.parse("1,2,3"))
    }

    func testParseDecimalString() {
        // format stocké par iCompta : point décimal, signe éventuel
        XCTAssertEqual(Money.cents(decimalString: "-9.99"), -999)
        XCTAssertEqual(Money.cents(decimalString: "12345"), 1234500)
        XCTAssertEqual(Money.cents(decimalString: "0.005"), 1)     // arrondi bancaire au plus proche
        XCTAssertEqual(Money.cents(decimalString: "-0.005"), -1)
        XCTAssertNil(Money.cents(decimalString: nil))
        XCTAssertNil(Money.cents(decimalString: ""))
        XCTAssertNil(Money.cents(decimalString: "x"))
    }
}
```

- [ ] **Step 2 : lancer** `scripts/test.sh -only-testing:Comptes95Tests/MoneyTests` → échec de compilation (Money absent).

- [ ] **Step 3 : implémentation** `Comptes95/Logic/Money.swift`

```swift
import Foundation

/// Montants en centimes entiers. Affichage belge/français : « 1 234,56 » (espace insécable).
enum Money {
    static let nbsp = "\u{00A0}"

    static func format(_ cents: Int, currency: Bool = false) -> String {
        let negative = cents < 0
        let absolute = cents.magnitude
        let units = String(absolute / 100)
        let decimals = String(format: "%02d", Int(absolute % 100))
        var grouped = ""
        for (i, ch) in units.reversed().enumerated() {
            if i > 0, i % 3 == 0 { grouped.append(contentsOf: nbsp) }
            grouped.append(ch)
        }
        let text = (negative ? "-" : "") + String(grouped.reversed()) + "," + decimals
        return currency ? text + nbsp + "€" : text
    }

    /// Saisie utilisateur : virgule ou point décimal, séparateurs de milliers espace / point / virgule.
    static func parse(_ input: String) -> Int? {
        var s = input.replacingOccurrences(of: "€", with: "")
        s = s.filter { !$0.isWhitespace }
        guard !s.isEmpty else { return nil }
        var negative = false
        if s.hasPrefix("-") { negative = true; s.removeFirst() } else if s.hasPrefix("+") { s.removeFirst() }
        guard !s.isEmpty, s.allSatisfy({ $0.isASCII && ($0.isNumber || $0 == "," || $0 == ".") }) else { return nil }
        // Le dernier séparateur suivi de 1 ou 2 chiffres est le séparateur décimal.
        var integerPart = s
        var fraction = ""
        if let idx = s.lastIndex(where: { $0 == "," || $0 == "." }) {
            let after = s[s.index(after: idx)...]
            if (1...2).contains(after.count) {
                integerPart = String(s[..<idx])
                fraction = String(after)
            }
        }
        // Le reste ne doit contenir que des séparateurs de milliers par groupes de 3.
        let groups = integerPart.split(whereSeparator: { $0 == "," || $0 == "." }, omittingEmptySubsequences: false)
        if groups.count > 1 {
            guard let first = groups.first, (1...3).contains(first.count),
                  groups.dropFirst().allSatisfy({ $0.count == 3 }) else { return nil }
        }
        let digits = groups.joined()
        guard !digits.isEmpty || !fraction.isEmpty, let units = Int(digits.isEmpty ? "0" : digits) else { return nil }
        let frac = fraction.count == 1 ? Int(fraction)! * 10 : (Int(fraction) ?? 0)
        let value = units * 100 + frac
        return negative ? -value : value
    }

    /// Chaîne décimale stockée (point décimal), arrondie au centime le plus proche (0,5 → loin de zéro).
    static func cents(decimalString: String?) -> Int? {
        guard let raw = decimalString?.trimmingCharacters(in: .whitespaces), !raw.isEmpty,
              let value = Decimal(string: raw, locale: Locale(identifier: "en_US_POSIX")) else { return nil }
        var scaled = value * 100
        var rounded = Decimal()
        NSDecimalRound(&rounded, &scaled, 0, .plain)
        return NSDecimalNumber(decimal: rounded).intValue
    }
}
```

Note : `Decimal(string:)` accepte un préfixe numérique (« 12x ») ; le test `"x"` doit renvoyer nil :
vérifier ; si `Decimal(string: "x")` renvoie 0 au lieu de nil, ajouter avant la conversion
`guard raw.allSatisfy({ "0123456789.-+".contains($0) }) else { return nil }`.

- [ ] **Step 4 : lancer** la classe → PASS ; puis `scripts/test.sh` → `TESTS OK`.

- [ ] **Step 5 : commit** `git commit -am "Montants en centimes : format et saisie"` (ajouter les fichiers avec `git add -A` avant).

---

### Task 3 : modèles SwiftData

**Files:**
- Create: `Comptes95/Models/Models.swift`
- Test: `Comptes95Tests/ModelsTests.swift`

- [ ] **Step 1 : tests**

```swift
import SwiftData
import XCTest
@testable import Comptes95

@MainActor
final class ModelsTests: XCTestCase {
    func makeContext() throws -> ModelContext {
        let container = try ModelContainer(for: Schema(SchemaModels.all),
                                           configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        return ModelContext(container)
    }

    func testTransactionAmountFollowsSplits() throws {
        let ctx = try makeContext()
        let account = Account(name: "Courant fictif", kind: .checking)
        ctx.insert(account)
        let food = Category(name: "Alimentation")
        ctx.insert(food)
        let t = Transaction(account: account, date: Day.make(2026, 12, 2), payee: "Supermarché")
        ctx.insert(t)
        t.setSplits([(-6000, food, ""), (-2420, nil, "divers")])
        XCTAssertEqual(t.amountCents, -8420)
        XCTAssertEqual(t.splits.count, 2)
        XCTAssertEqual(t.orderedSplits.map(\.amountCents), [-6000, -2420])
        try ctx.save()
    }

    func testCategoryPath() throws {
        let ctx = try makeContext()
        let house = Category(name: "Maison")
        let energy = Category(name: "Énergie", parent: house)
        ctx.insert(house); ctx.insert(energy)
        XCTAssertEqual(energy.path, "Maison › Énergie")
        XCTAssertEqual(house.path, "Maison")
    }

    func testDeletingAccountDeletesTransactionsAndSplits() throws {
        let ctx = try makeContext()
        let account = Account(name: "Compte fictif", kind: .savings)
        ctx.insert(account)
        let t = Transaction(account: account, date: Day.make(2026, 1, 1), payee: "X")
        ctx.insert(t)
        t.setSplits([(100, nil, "")])
        try ctx.save()
        ctx.delete(account)
        try ctx.save()
        XCTAssertEqual(try ctx.fetchCount(FetchDescriptor<Transaction>()), 0)
        XCTAssertEqual(try ctx.fetchCount(FetchDescriptor<Split>()), 0)
    }

    func testDayNormalisesToNoonLocal() {
        let d = Day.make(2026, 3, 29)
        let c = Calendar.current.dateComponents([.year, .month, .day, .hour], from: d)
        XCTAssertEqual([c.year, c.month, c.day, c.hour], [2026, 3, 29, 12])
        XCTAssertEqual(Day.parseISO("2026-03-29"), d)
        XCTAssertNil(Day.parseISO("29/03/2026"))
        XCTAssertEqual(Day.format(d), "29/03/26")
    }
}
```

- [ ] **Step 2 : lancer** la classe → échec de compilation.

- [ ] **Step 3 : implémentation** `Comptes95/Models/Models.swift`

```swift
import Foundation
import SwiftData

/// Dates d'opération : un jour, stocké à midi heure locale (pas de décalage au changement d'heure).
enum Day {
    static var calendar: Calendar { Calendar.current }

    static func make(_ year: Int, _ month: Int, _ day: Int) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: 12))!
    }

    static func normalize(_ date: Date) -> Date {
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        return make(c.year!, c.month!, c.day!)
    }

    static func parseISO(_ text: String) -> Date? {
        let parts = text.prefix(10).split(separator: "-")
        guard parts.count == 3, parts[0].count == 4, let y = Int(parts[0]), let m = Int(parts[1]), let d = Int(parts[2]),
              (1...12).contains(m), (1...31).contains(d) else { return nil }
        return make(y, m, d)
    }

    static func format(_ date: Date) -> String {
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%02d/%02d/%02d", c.day!, c.month!, c.year! % 100)
    }
}

enum AccountKind: String, CaseIterable, Codable, Identifiable {
    case checking, savings, creditCard, loan, cash, investment, other
    var id: String { rawValue }
    var label: String {
        switch self {
        case .checking: "Compte courant"
        case .savings: "Épargne"
        case .creditCard: "Carte de crédit"
        case .loan: "Prêt"
        case .cash: "Espèces"
        case .investment: "Placements"
        case .other: "Autre"
        }
    }
    var symbol: String {
        switch self {
        case .checking: "building.columns.fill"
        case .savings: "banknote.fill"
        case .creditCard: "creditcard.fill"
        case .loan: "house.fill"
        case .cash: "dollarsign.circle.fill"
        case .investment: "chart.line.uptrend.xyaxis"
        case .other: "folder.fill"
        }
    }
}

enum TransactionStatus: String, CaseIterable, Codable {
    case none, cleared, reconciled
    /// Lettre de la colonne R du registre.
    var mark: String {
        switch self {
        case .none: ""
        case .cleared: "✓"
        case .reconciled: "R"
        }
    }
}

enum CategoryKind: String, Codable { case expense, income }

@Model final class AccountGroup {
    var name: String
    var order: Int
    var sourceID: String?
    @Relationship(deleteRule: .nullify, inverse: \Account.group) var accounts: [Account] = []

    init(name: String, order: Int = 0) {
        self.name = name
        self.order = order
    }
}

@Model final class Account {
    var name: String
    var kindRaw: String
    var group: AccountGroup?
    var order: Int = 0
    var hidden: Bool = false
    var includedInTotal: Bool = true
    var openingBalanceCents: Int = 0
    var number: String = ""
    var comment: String = ""
    var warningBalanceCents: Int?
    var sourceID: String?
    @Relationship(deleteRule: .cascade, inverse: \Transaction.account) var transactions: [Transaction] = []

    var kind: AccountKind {
        get { AccountKind(rawValue: kindRaw) ?? .other }
        set { kindRaw = newValue.rawValue }
    }

    init(name: String, kind: AccountKind, group: AccountGroup? = nil, order: Int = 0) {
        self.name = name
        self.kindRaw = kind.rawValue
        self.group = group
        self.order = order
    }
}

@Model final class Category {
    var name: String
    var parent: Category?
    var kindRaw: String = CategoryKind.expense.rawValue
    var order: Int = 0
    var sourceID: String?
    @Relationship(deleteRule: .cascade, inverse: \Category.parent) var children: [Category] = []

    var kind: CategoryKind {
        get { CategoryKind(rawValue: kindRaw) ?? .expense }
        set { kindRaw = newValue.rawValue }
    }

    /// « Parent › Enfant ».
    var path: String {
        var names = [name]
        var p = parent
        var guardCount = 0
        while let current = p, guardCount < 20 { names.insert(current.name, at: 0); p = current.parent; guardCount += 1 }
        return names.joined(separator: " › ")
    }

    init(name: String, parent: Category? = nil, kind: CategoryKind = .expense) {
        self.name = name
        self.parent = parent
        self.kindRaw = kind.rawValue
    }
}

@Model final class Transaction {
    var uid: UUID = UUID()
    var account: Account?
    var date: Date
    var valueDate: Date?
    var payee: String
    /// N° de chèque ou référence.
    var number: String = ""
    /// Moyen de paiement libre (« Bancontact », « Virement »…).
    var method: String = ""
    var memo: String = ""
    var statusRaw: String = TransactionStatus.none.rawValue
    var isPlanned: Bool = false
    /// Somme des ventilations, tenue à jour par `setSplits` / `recomputeAmount`.
    var amountCents: Int = 0
    /// Ordre dans la journée.
    var sortIndex: Int = 0
    /// Les deux côtés d'un virement partagent le même identifiant.
    var transferGroupID: UUID?
    var sourceID: String?
    @Relationship(deleteRule: .cascade, inverse: \Split.transaction) var splits: [Split] = []

    var status: TransactionStatus {
        get { TransactionStatus(rawValue: statusRaw) ?? .none }
        set { statusRaw = newValue.rawValue }
    }

    var orderedSplits: [Split] { splits.sorted { $0.order < $1.order } }

    init(account: Account?, date: Date, payee: String) {
        self.account = account
        self.date = Day.normalize(date)
        self.payee = payee
    }

    /// Remplace toutes les ventilations (le contexte doit déjà contenir l'opération).
    func setSplits(_ parts: [(amountCents: Int, category: Category?, memo: String)]) {
        let context = modelContext
        for s in splits { context?.delete(s) }
        splits = []
        for (i, part) in parts.enumerated() {
            let s = Split(amountCents: part.amountCents, category: part.category, memo: part.memo, order: i)
            context?.insert(s)
            s.transaction = self
            splits.append(s)
        }
        recomputeAmount()
    }

    func recomputeAmount() { amountCents = splits.reduce(0) { $0 + $1.amountCents } }
}

@Model final class Split {
    var amountCents: Int
    var category: Category?
    var memo: String
    var order: Int
    var transaction: Transaction?

    init(amountCents: Int, category: Category?, memo: String, order: Int) {
        self.amountCents = amountCents
        self.category = category
        self.memo = memo
        self.order = order
    }
}

@Model final class Payee {
    var name: String
    var lastCategory: Category?
    var useCount: Int = 0

    init(name: String, lastCategory: Category? = nil) {
        self.name = name
        self.lastCategory = lastCategory
    }
}

enum SchemaModels {
    static let all: [any PersistentModel.Type] = [
        AccountGroup.self, Account.self, Category.self, Transaction.self, Split.self, Payee.self,
    ]
}
```

- [ ] **Step 4 : lancer** la classe → PASS ; `scripts/test.sh` → `TESTS OK`.

- [ ] **Step 5 : commit** `git add -A && git commit -m "Modèles : comptes, opérations, ventilations, catégories, bénéficiaires"`

---

### Task 4 : soldes (`Ledger`)

**Files:**
- Create: `Comptes95/Logic/Ledger.swift`
- Test: `Comptes95Tests/LedgerTests.swift`

- [ ] **Step 1 : tests**

```swift
import XCTest
@testable import Comptes95

final class LedgerTests: XCTestCase {
    typealias E = Ledger.Entry
    let a = UUID(), b = UUID(), c = UUID(), d = UUID()

    func entries() -> [E] {
        [
            E(id: c, date: Day.make(2026, 12, 5), sortIndex: 0, amountCents: -9600, status: .none),
            E(id: a, date: Day.make(2026, 12, 2), sortIndex: 1, amountCents: -8420, status: .cleared),
            E(id: b, date: Day.make(2026, 12, 2), sortIndex: 0, amountCents: 245000, status: .reconciled),
            E(id: d, date: Day.make(2027, 1, 10), sortIndex: 0, amountCents: -1000, status: .none),
        ]
    }

    func testSortedByDateThenIndex() {
        XCTAssertEqual(Ledger.sorted(entries()).map(\.id), [b, a, c, d])
    }

    func testRunningBalances() {
        let r = Ledger.runningBalances(opening: 200000, entries: entries())
        XCTAssertEqual(r[b], 445000)
        XCTAssertEqual(r[a], 436580)
        XCTAssertEqual(r[c], 426980)
        XCTAssertEqual(r[d], 425980)
    }

    func testBalances() {
        let s = Ledger.summary(opening: 200000, entries: entries(), today: Day.make(2026, 12, 6))
        XCTAssertEqual(s.final, 425980)
        XCTAssertEqual(s.today, 426980)          // l'opération de janvier est future
        XCTAssertEqual(s.cleared, 436580)        // pointées + rapprochées
        XCTAssertEqual(s.unclearedCount, 2)
    }

    func testEmpty() {
        let s = Ledger.summary(opening: 500, entries: [], today: Day.make(2026, 1, 1))
        XCTAssertEqual(s.final, 500); XCTAssertEqual(s.today, 500); XCTAssertEqual(s.cleared, 500)
    }
}
```

- [ ] **Step 2 : lancer** → échec.

- [ ] **Step 3 : implémentation** `Comptes95/Logic/Ledger.swift`

```swift
import Foundation

/// Calcul des soldes d'un compte sur des instantanés (sans SwiftData).
enum Ledger {
    struct Entry: Equatable {
        var id: UUID
        var date: Date
        var sortIndex: Int
        var amountCents: Int
        var status: TransactionStatus
    }

    struct Summary: Equatable {
        var final: Int
        var today: Int
        var cleared: Int
        var unclearedCount: Int
    }

    static func sorted(_ entries: [Entry]) -> [Entry] {
        entries.sorted { ($0.date, $0.sortIndex, $0.id.uuidString) < ($1.date, $1.sortIndex, $1.id.uuidString) }
    }

    static func runningBalances(opening: Int, entries: [Entry]) -> [UUID: Int] {
        var balance = opening
        var result: [UUID: Int] = [:]
        for e in sorted(entries) {
            balance += e.amountCents
            result[e.id] = balance
        }
        return result
    }

    static func summary(opening: Int, entries: [Entry], today: Date) -> Summary {
        let limit = Day.normalize(today)
        var s = Summary(final: opening, today: opening, cleared: opening, unclearedCount: 0)
        for e in entries {
            s.final += e.amountCents
            if e.date <= limit { s.today += e.amountCents }
            if e.status == .none { s.unclearedCount += 1 } else { s.cleared += e.amountCents }
        }
        return s
    }
}

extension Transaction {
    var ledgerEntry: Ledger.Entry {
        Ledger.Entry(id: uid, date: date, sortIndex: sortIndex, amountCents: amountCents, status: status)
    }
}
```

- [ ] **Step 4 : lancer** → PASS, `scripts/test.sh` → `TESTS OK`.
- [ ] **Step 5 : commit** `git add -A && git commit -m "Soldes : courant, pointé, à date et final"`

---

### Task 5 : catégories par chemin et complétion des bénéficiaires

**Files:**
- Create: `Comptes95/Logic/CategoryPath.swift`, `Comptes95/Logic/PayeeCompleter.swift`
- Test: `Comptes95Tests/CategoryPathTests.swift`, `Comptes95Tests/PayeeCompleterTests.swift`

- [ ] **Step 1 : tests**

```swift
// CategoryPathTests.swift
import SwiftData
import XCTest
@testable import Comptes95

@MainActor
final class CategoryPathTests: XCTestCase {
    func testSplitPath() {
        XCTAssertEqual(CategoryPath.components("Maison › Énergie"), ["Maison", "Énergie"])
        XCTAssertEqual(CategoryPath.components("Maison:Énergie"), ["Maison", "Énergie"])
        XCTAssertEqual(CategoryPath.components("  Auto  "), ["Auto"])
        XCTAssertEqual(CategoryPath.components(""), [])
    }

    func testResolveFindsOrCreates() throws {
        let container = try ModelContainer(for: Schema(SchemaModels.all),
                                           configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        let ctx = ModelContext(container)
        let house = Category(name: "Maison"); ctx.insert(house)
        let energy = Category(name: "Énergie", parent: house); ctx.insert(energy)
        try ctx.save()
        XCTAssertEqual(try CategoryPath.resolve("maison:énergie", in: ctx, create: false)?.persistentModelID,
                       energy.persistentModelID)
        XCTAssertNil(try CategoryPath.resolve("Loisirs", in: ctx, create: false))
        let created = try XCTUnwrap(CategoryPath.resolve("Loisirs › Cinéma", in: ctx, create: true))
        XCTAssertEqual(created.path, "Loisirs › Cinéma")
        XCTAssertEqual(try ctx.fetchCount(FetchDescriptor<Category>()), 4)
        // pas de doublon au second appel
        _ = try CategoryPath.resolve("Loisirs › Cinéma", in: ctx, create: true)
        XCTAssertEqual(try ctx.fetchCount(FetchDescriptor<Category>()), 4)
    }
}
```

```swift
// PayeeCompleterTests.swift
import XCTest
@testable import Comptes95

final class PayeeCompleterTests: XCTestCase {
    let names: [(String, Int)] = [("Supermarché du coin", 40), ("Superette", 3), ("Garage Martin", 5),
                                  ("Pharmacie centrale", 9), ("Le Super Café", 12)]

    func testPrefixFirstThenContains() {
        XCTAssertEqual(PayeeCompleter.suggestions("sup", in: names),
                       ["Supermarché du coin", "Superette", "Le Super Café"])
    }

    func testAccentAndCaseInsensitive() {
        XCTAssertEqual(PayeeCompleter.suggestions("PHARMA", in: names), ["Pharmacie centrale"])
        XCTAssertEqual(PayeeCompleter.suggestions("supermarche", in: names), ["Supermarché du coin"])
    }

    func testEmptyAndLimit() {
        XCTAssertEqual(PayeeCompleter.suggestions("", in: names), [])
        XCTAssertEqual(PayeeCompleter.suggestions("e", in: names, limit: 2).count, 2)
    }
}
```

- [ ] **Step 2 : lancer** les deux classes → échec.

- [ ] **Step 3 : implémentation**

`Comptes95/Logic/CategoryPath.swift` :
```swift
import Foundation
import SwiftData

enum CategoryPath {
    static func key(_ s: String) -> String {
        s.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "fr_FR"))
            .trimmingCharacters(in: .whitespaces)
    }

    static func components(_ path: String) -> [String] {
        path.replacingOccurrences(of: "›", with: ":")
            .split(separator: ":")
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
    }

    /// Trouve la catégorie du chemin (insensible à la casse et aux accents) ; la crée si demandé.
    @MainActor
    static func resolve(_ path: String, in context: ModelContext, create: Bool) throws -> Category? {
        let parts = components(path)
        guard !parts.isEmpty else { return nil }
        let all = try context.fetch(FetchDescriptor<Category>())
        var parent: Category?
        for part in parts {
            let k = key(part)
            if let found = all.first(where: { key($0.name) == k && $0.parent?.persistentModelID == parent?.persistentModelID }) {
                parent = found
            } else {
                guard create else { return nil }
                let c = Category(name: part, parent: parent, kind: parent?.kind ?? .expense)
                context.insert(c)
                parent = c
            }
        }
        return parent
    }
}
```

`Comptes95/Logic/PayeeCompleter.swift` :
```swift
import Foundation

enum PayeeCompleter {
    /// Noms commençant par la saisie (les plus utilisés d'abord), puis ceux qui la contiennent.
    static func suggestions(_ input: String, in names: [(name: String, useCount: Int)], limit: Int = 8) -> [String] {
        let q = CategoryPath.key(input)
        guard !q.isEmpty else { return [] }
        let keyed = names.map { (name: $0.name, count: $0.useCount, key: CategoryPath.key($0.name)) }
        let prefix = keyed.filter { $0.key.hasPrefix(q) }.sorted { $0.count > $1.count }
        let contains = keyed.filter { !$0.key.hasPrefix(q) && $0.key.contains(q) }.sorted { $0.count > $1.count }
        return Array((prefix + contains).map(\.name).prefix(limit))
    }
}
```

Note : dans le test, `names` est `[(String, Int)]` ; si la conversion vers des tuples étiquetés ne compile
pas, déclarer le paramètre `[(String, Int)]` et lire `.0` / `.1`.

- [ ] **Step 4 : lancer** → PASS ; `scripts/test.sh` → `TESTS OK`.
- [ ] **Step 5 : commit** `git add -A && git commit -m "Catégories par chemin et complétion des bénéficiaires"`

---

### Task 6 : création, modification et suppression d'opérations (`TransactionStore`)

Toutes les écritures d'opérations passent par ici (saisie, éditeur, import ultérieur), y compris les
virements (deux opérations liées par `transferGroupID`).

**Files:**
- Create: `Comptes95/Services/TransactionStore.swift`
- Test: `Comptes95Tests/TransactionStoreTests.swift`

- [ ] **Step 1 : tests**

```swift
import SwiftData
import XCTest
@testable import Comptes95

@MainActor
final class TransactionStoreTests: XCTestCase {
    var ctx: ModelContext!
    var main: Account!
    var savings: Account!
    var food: Category!

    override func setUp() async throws {
        let container = try ModelContainer(for: Schema(SchemaModels.all),
                                           configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        ctx = ModelContext(container)
        main = Account(name: "Courant fictif", kind: .checking); ctx.insert(main)
        savings = Account(name: "Épargne fictive", kind: .savings); ctx.insert(savings)
        food = Category(name: "Alimentation"); ctx.insert(food)
        try ctx.save()
    }

    func draft(_ amount: Int, category: Category? = nil, transferTo: Account? = nil) -> TransactionDraft {
        TransactionDraft(date: Day.make(2026, 12, 2), payee: "Supermarché", number: "", method: "CB", memo: "",
                         status: .none, splits: [.init(amountCents: amount, category: category, memo: "")],
                         transferAccount: transferTo)
    }

    func testCreateSimpleUpdatesPayee() throws {
        let t = try TransactionStore.create(draft(-8420, category: food), in: main, context: ctx)
        XCTAssertEqual(t.amountCents, -8420)
        let payees = try ctx.fetch(FetchDescriptor<Payee>())
        XCTAssertEqual(payees.map(\.name), ["Supermarché"])
        XCTAssertEqual(payees.first?.lastCategory?.persistentModelID, food.persistentModelID)
        XCTAssertEqual(payees.first?.useCount, 1)
        _ = try TransactionStore.create(draft(-100, category: food), in: main, context: ctx)
        XCTAssertEqual(try ctx.fetch(FetchDescriptor<Payee>()).first?.useCount, 2)
    }

    func testSortIndexIncreasesWithinDay() throws {
        let t1 = try TransactionStore.create(draft(-1), in: main, context: ctx)
        let t2 = try TransactionStore.create(draft(-2), in: main, context: ctx)
        XCTAssertGreaterThan(t2.sortIndex, t1.sortIndex)
    }

    func testTransferCreatesPeer() throws {
        let t = try TransactionStore.create(draft(-50000, transferTo: savings), in: main, context: ctx)
        let peer = try XCTUnwrap(TransactionStore.peer(of: t, context: ctx))
        XCTAssertEqual(peer.account?.persistentModelID, savings.persistentModelID)
        XCTAssertEqual(peer.amountCents, 50000)
        XCTAssertNotNil(t.transferGroupID)
        XCTAssertEqual(peer.transferGroupID, t.transferGroupID)
    }

    func testUpdateTransferPropagatesDateAndAmount() throws {
        let t = try TransactionStore.create(draft(-50000, transferTo: savings), in: main, context: ctx)
        var d = TransactionStore.draft(from: t, context: ctx)
        d.date = Day.make(2026, 12, 3)
        d.splits = [.init(amountCents: -60000, category: nil, memo: "")]
        try TransactionStore.update(t, with: d, context: ctx)
        let peer = try XCTUnwrap(TransactionStore.peer(of: t, context: ctx))
        XCTAssertEqual(peer.amountCents, 60000)
        XCTAssertEqual(peer.date, Day.make(2026, 12, 3))
    }

    func testDeleteTransferDeletesBoth() throws {
        let t = try TransactionStore.create(draft(-50000, transferTo: savings), in: main, context: ctx)
        try TransactionStore.delete(t, context: ctx)
        XCTAssertEqual(try ctx.fetchCount(FetchDescriptor<Transaction>()), 0)
    }

    func testToggleCleared() throws {
        let t = try TransactionStore.create(draft(-1), in: main, context: ctx)
        TransactionStore.toggleCleared(t)
        XCTAssertEqual(t.status, .cleared)
        TransactionStore.toggleCleared(t)
        XCTAssertEqual(t.status, .none)
        t.status = .reconciled
        TransactionStore.toggleCleared(t)   // une opération rapprochée ne bouge pas
        XCTAssertEqual(t.status, .reconciled)
    }
}
```

- [ ] **Step 2 : lancer** → échec.

- [ ] **Step 3 : implémentation** `Comptes95/Services/TransactionStore.swift`

```swift
import Foundation
import SwiftData

struct TransactionDraft {
    struct Part: Equatable {
        var amountCents: Int
        var category: Category?
        var memo: String
        static func == (l: Part, r: Part) -> Bool {
            l.amountCents == r.amountCents && l.memo == r.memo
                && l.category?.persistentModelID == r.category?.persistentModelID
        }
    }

    var date: Date
    var payee: String
    var number: String
    var method: String
    var memo: String
    var status: TransactionStatus
    var splits: [Part]
    /// Virement : compte de l'autre côté (une seule ventilation, sans catégorie).
    var transferAccount: Account?

    var amountCents: Int { splits.reduce(0) { $0 + $1.amountCents } }
}

@MainActor
enum TransactionStore {
    static func create(_ draft: TransactionDraft, in account: Account, context: ModelContext) throws -> Transaction {
        let t = Transaction(account: account, date: draft.date, payee: draft.payee)
        context.insert(t)
        t.sortIndex = try nextSortIndex(account: account, date: t.date, context: context)
        apply(draft, to: t)
        if let other = draft.transferAccount {
            let group = UUID()
            t.transferGroupID = group
            let peer = Transaction(account: other, date: draft.date, payee: draft.payee)
            context.insert(peer)
            peer.sortIndex = try nextSortIndex(account: other, date: peer.date, context: context)
            peer.transferGroupID = group
            peer.memo = draft.memo
            peer.setSplits([(-draft.amountCents, nil, "")])
        }
        try notePayee(draft.payee, category: draft.splits.count == 1 ? draft.splits[0].category : nil, context: context)
        try context.save()
        return t
    }

    static func update(_ t: Transaction, with draft: TransactionDraft, context: ModelContext) throws {
        apply(draft, to: t)
        if let peer = try peer(of: t, context: context) {
            peer.date = Day.normalize(draft.date)
            peer.payee = draft.payee
            peer.setSplits([(-draft.amountCents, nil, "")])
        }
        try context.save()
    }

    static func delete(_ t: Transaction, context: ModelContext) throws {
        if let peer = try peer(of: t, context: context) { context.delete(peer) }
        context.delete(t)
        try context.save()
    }

    static func toggleCleared(_ t: Transaction) {
        switch t.status {
        case .none: t.status = .cleared
        case .cleared: t.status = .none
        case .reconciled: break
        }
    }

    static func peer(of t: Transaction, context: ModelContext) throws -> Transaction? {
        guard let group = t.transferGroupID else { return nil }
        let uid = t.uid
        let d = FetchDescriptor<Transaction>(predicate: #Predicate { $0.transferGroupID == group && $0.uid != uid })
        return try context.fetch(d).first
    }

    static func draft(from t: Transaction, context: ModelContext) -> TransactionDraft {
        TransactionDraft(date: t.date, payee: t.payee, number: t.number, method: t.method, memo: t.memo,
                         status: t.status,
                         splits: t.orderedSplits.map { .init(amountCents: $0.amountCents, category: $0.category, memo: $0.memo) },
                         transferAccount: (try? peer(of: t, context: context))?.account)
    }

    // MARK: - Interne

    private static func apply(_ d: TransactionDraft, to t: Transaction) {
        t.date = Day.normalize(d.date)
        t.payee = d.payee
        t.number = d.number
        t.method = d.method
        t.memo = d.memo
        t.status = d.status
        t.setSplits(d.splits.map { ($0.amountCents, d.transferAccount == nil ? $0.category : nil, $0.memo) })
    }

    private static func nextSortIndex(account: Account, date: Date, context: ModelContext) throws -> Int {
        let id = account.persistentModelID
        let day = Day.normalize(date)
        var d = FetchDescriptor<Transaction>(predicate: #Predicate { $0.account?.persistentModelID == id && $0.date == day },
                                             sortBy: [SortDescriptor(\.sortIndex, order: .reverse)])
        d.fetchLimit = 1
        return ((try context.fetch(d).first?.sortIndex) ?? -1) + 1
    }

    private static func notePayee(_ name: String, category: Category?, context: ModelContext) throws {
        let trimmed = name.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return }
        let key = CategoryPath.key(trimmed)
        let existing = try context.fetch(FetchDescriptor<Payee>()).first { CategoryPath.key($0.name) == key }
        let payee = existing ?? { let p = Payee(name: trimmed); context.insert(p); return p }()
        payee.useCount += 1
        if let category { payee.lastCategory = category }
    }
}
```

Note : si le `#Predicate` sur `account?.persistentModelID` ne compile pas, filtrer en mémoire
`account.transactions.filter { $0.date == day }.map(\.sortIndex).max()`.

- [ ] **Step 4 : lancer** → PASS ; `scripts/test.sh` → `TESTS OK`.
- [ ] **Step 5 : commit** `git add -A && git commit -m "Opérations : création, modification, suppression et virements"`

---

### Task 7 : saisie d'une ligne du registre (`RegisterEntry`)

**Files:**
- Create: `Comptes95/Logic/RegisterEntry.swift`
- Test: `Comptes95Tests/RegisterEntryTests.swift`

La ligne de saisie produit un `TransactionDraft`. La colonne Catégorie accepte un chemin de
catégorie ou un compte entre crochets (« [Épargne fictive] ») pour un virement.

- [ ] **Step 1 : tests**

```swift
import SwiftData
import XCTest
@testable import Comptes95

@MainActor
final class RegisterEntryTests: XCTestCase {
    var ctx: ModelContext!
    var main: Account!
    var savings: Account!

    override func setUp() async throws {
        let container = try ModelContainer(for: Schema(SchemaModels.all),
                                           configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        ctx = ModelContext(container)
        main = Account(name: "Courant fictif", kind: .checking); ctx.insert(main)
        savings = Account(name: "Épargne fictive", kind: .savings); ctx.insert(savings)
        try ctx.save()
    }

    func entry(debit: String = "", credit: String = "", category: String = "") -> RegisterEntry {
        RegisterEntry(date: Day.make(2026, 12, 2), number: "CB", payee: "Supermarché", category: category,
                      memo: "", debit: debit, credit: credit)
    }

    func testDebit() throws {
        let d = try entry(debit: "84,20", category: "Alimentation").draft(account: main, context: ctx)
        XCTAssertEqual(d.amountCents, -8420)
        XCTAssertEqual(d.splits.first?.category?.name, "Alimentation")   // créée à la volée
        XCTAssertNil(d.transferAccount)
    }

    func testCredit() throws {
        XCTAssertEqual(try entry(credit: "2 450").draft(account: main, context: ctx).amountCents, 245000)
    }

    func testTransferByBracketedAccount() throws {
        let d = try entry(debit: "500", category: "[épargne fictive]").draft(account: main, context: ctx)
        XCTAssertEqual(d.transferAccount?.persistentModelID, savings.persistentModelID)
        XCTAssertNil(d.splits.first?.category)
    }

    func testErrors() {
        XCTAssertThrowsError(try entry().draft(account: main, context: ctx)) {
            XCTAssertEqual($0 as? RegisterEntry.EntryError, .missingAmount)
        }
        XCTAssertThrowsError(try entry(debit: "1", credit: "2").draft(account: main, context: ctx)) {
            XCTAssertEqual($0 as? RegisterEntry.EntryError, .bothAmounts)
        }
        XCTAssertThrowsError(try entry(debit: "abc").draft(account: main, context: ctx)) {
            XCTAssertEqual($0 as? RegisterEntry.EntryError, .invalidAmount)
        }
        XCTAssertThrowsError(try entry(debit: "5", category: "[Inconnu]").draft(account: main, context: ctx)) {
            XCTAssertEqual($0 as? RegisterEntry.EntryError, .unknownAccount)
        }
        XCTAssertThrowsError(try entry(debit: "5", category: "[Courant fictif]").draft(account: main, context: ctx)) {
            XCTAssertEqual($0 as? RegisterEntry.EntryError, .transferToSelf)
        }
    }

    func testNegativeDebitBecomesCredit() throws {
        XCTAssertEqual(try entry(debit: "-10").draft(account: main, context: ctx).amountCents, 1000)
    }
}
```

- [ ] **Step 2 : lancer** → échec.

- [ ] **Step 3 : implémentation** `Comptes95/Logic/RegisterEntry.swift`

```swift
import Foundation
import SwiftData

struct RegisterEntry: Equatable {
    var date: Date
    var number: String
    var payee: String
    var category: String
    var memo: String
    var debit: String
    var credit: String

    enum EntryError: Error, Equatable, LocalizedError {
        case missingAmount, bothAmounts, invalidAmount, unknownAccount, transferToSelf
        var errorDescription: String? {
            switch self {
            case .missingAmount: "Indiquez un montant au débit ou au crédit."
            case .bothAmounts: "Un seul montant : débit ou crédit."
            case .invalidAmount: "Montant illisible."
            case .unknownAccount: "Compte de virement inconnu."
            case .transferToSelf: "Un virement doit aller vers un autre compte."
            }
        }
    }

    static func empty(date: Date = Date()) -> RegisterEntry {
        RegisterEntry(date: Day.normalize(date), number: "", payee: "", category: "", memo: "", debit: "", credit: "")
    }

    /// Nom du compte si la catégorie est « [Compte] ».
    static func transferName(_ category: String) -> String? {
        let t = category.trimmingCharacters(in: .whitespaces)
        guard t.hasPrefix("["), t.hasSuffix("]"), t.count > 2 else { return nil }
        return String(t.dropFirst().dropLast()).trimmingCharacters(in: .whitespaces)
    }

    @MainActor
    func draft(account: Account, context: ModelContext) throws -> TransactionDraft {
        let d = debit.trimmingCharacters(in: .whitespaces)
        let c = credit.trimmingCharacters(in: .whitespaces)
        if d.isEmpty && c.isEmpty { throw EntryError.missingAmount }
        if !d.isEmpty && !c.isEmpty { throw EntryError.bothAmounts }
        guard let value = Money.parse(d.isEmpty ? c : d) else { throw EntryError.invalidAmount }
        let amount = d.isEmpty ? value : -value

        var transfer: Account?
        var category: Category?
        if let name = Self.transferName(self.category) {
            let key = CategoryPath.key(name)
            guard let other = try context.fetch(FetchDescriptor<Account>()).first(where: { CategoryPath.key($0.name) == key })
            else { throw EntryError.unknownAccount }
            guard other.persistentModelID != account.persistentModelID else { throw EntryError.transferToSelf }
            transfer = other
        } else {
            category = try CategoryPath.resolve(self.category, in: context, create: true)
        }
        return TransactionDraft(date: date, payee: payee.trimmingCharacters(in: .whitespaces), number: number,
                                method: "", memo: memo, status: .none,
                                splits: [.init(amountCents: amount, category: category, memo: "")],
                                transferAccount: transfer)
    }
}
```

- [ ] **Step 4 : lancer** → PASS ; `scripts/test.sh` → `TESTS OK`.
- [ ] **Step 5 : commit** `git add -A && git commit -m "Saisie d'une ligne du registre"`

---

### Task 8 : rapprochement (`Reconciliation`)

**Files:**
- Create: `Comptes95/Logic/Reconciliation.swift`
- Test: `Comptes95Tests/ReconciliationTests.swift`

- [ ] **Step 1 : tests**

```swift
import SwiftData
import XCTest
@testable import Comptes95

@MainActor
final class ReconciliationTests: XCTestCase {
    func testDifference() {
        XCTAssertEqual(Reconciliation.difference(clearedCents: 436580, statementCents: 436580), 0)
        XCTAssertEqual(Reconciliation.difference(clearedCents: 436580, statementCents: 440000), 3420)
    }

    func testFinishMarksClearedAsReconciled() throws {
        let container = try ModelContainer(for: Schema(SchemaModels.all),
                                           configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        let ctx = ModelContext(container)
        let acc = Account(name: "Courant fictif", kind: .checking); ctx.insert(acc)
        let statuses: [TransactionStatus] = [.cleared, .none, .reconciled, .cleared]
        for (i, s) in statuses.enumerated() {
            let t = Transaction(account: acc, date: Day.make(2026, 12, i + 1), payee: "P\(i)")
            ctx.insert(t); t.setSplits([(100, nil, "")]); t.status = s
        }
        try ctx.save()
        let n = try Reconciliation.finish(account: acc, context: ctx)
        XCTAssertEqual(n, 2)
        let after = try ctx.fetch(FetchDescriptor<Transaction>(sortBy: [SortDescriptor(\.date)])).map(\.status)
        XCTAssertEqual(after, [.reconciled, .none, .reconciled, .reconciled])
    }
}
```

- [ ] **Step 2 : lancer** → échec.

- [ ] **Step 3 : implémentation** `Comptes95/Logic/Reconciliation.swift`

```swift
import Foundation
import SwiftData

@MainActor
enum Reconciliation {
    /// Écart entre le solde du relevé et le solde pointé (0 = rapprochement possible).
    nonisolated static func difference(clearedCents: Int, statementCents: Int) -> Int { statementCents - clearedCents }

    /// Passe les opérations pointées du compte à « rapprochée ». Renvoie leur nombre.
    @discardableResult
    static func finish(account: Account, context: ModelContext) throws -> Int {
        let cleared = account.transactions.filter { $0.status == .cleared }
        for t in cleared { t.status = .reconciled }
        try context.save()
        return cleared.count
    }
}
```

- [ ] **Step 4 : lancer** → PASS ; `scripts/test.sh` → `TESTS OK`.
- [ ] **Step 5 : commit** `git add -A && git commit -m "Rapprochement"`

---

### Task 9 : emplacement des données et sauvegardes

**Files:**
- Create: `Comptes95/AppSettings.swift`, `Comptes95/Services/DataLocation.swift`, `Comptes95/Services/Backup.swift`
- Test: `Comptes95Tests/BackupTests.swift`

- [ ] **Step 1 : tests**

```swift
import XCTest
@testable import Comptes95

final class BackupTests: XCTestCase {
    var dir: URL!

    override func setUpWithError() throws {
        dir = FileManager.default.temporaryDirectory.appendingPathComponent("c95-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        for ext in ["", "-wal", "-shm"] {
            try Data("x\(ext)".utf8).write(to: dir.appendingPathComponent("Comptes95.store\(ext)"))
        }
    }

    override func tearDownWithError() throws { try? FileManager.default.removeItem(at: dir) }

    func testBackupCopiesStoreFiles() throws {
        let store = dir.appendingPathComponent("Comptes95.store")
        let out = try Backup.run(storeURL: store, reason: "import", now: Date(timeIntervalSince1970: 1_800_000_000))
        let names = try FileManager.default.contentsOfDirectory(atPath: out.path).sorted()
        XCTAssertEqual(names, ["Comptes95.store", "Comptes95.store-shm", "Comptes95.store-wal"])
        XCTAssertTrue(out.lastPathComponent.hasSuffix("-import"))
        XCTAssertEqual(out.deletingLastPathComponent().lastPathComponent, "Sauvegardes")
    }

    func testKeepsOnlyLatest() throws {
        let store = dir.appendingPathComponent("Comptes95.store")
        for i in 0..<5 { _ = try Backup.run(storeURL: store, reason: "jour", now: Date(timeIntervalSince1970: Double(1_800_000_000 + i * 86_400)), keep: 3) }
        let all = try FileManager.default.contentsOfDirectory(atPath: dir.appendingPathComponent("Sauvegardes").path)
        XCTAssertEqual(all.count, 3)
    }

    func testDailyOnlyOncePerDay() throws {
        let store = dir.appendingPathComponent("Comptes95.store")
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        XCTAssertNotNil(try Backup.dailyIfNeeded(storeURL: store, now: now))
        XCTAssertNil(try Backup.dailyIfNeeded(storeURL: store, now: now.addingTimeInterval(3600)))
        XCTAssertNotNil(try Backup.dailyIfNeeded(storeURL: store, now: now.addingTimeInterval(86_400 * 2)))
    }

    func testMissingStoreIsSkipped() throws {
        XCTAssertNil(try Backup.dailyIfNeeded(storeURL: dir.appendingPathComponent("absent.store"), now: Date()))
    }
}
```

- [ ] **Step 2 : lancer** → échec.

- [ ] **Step 3 : implémentation**

`Comptes95/AppSettings.swift` :
```swift
import Foundation

enum AppSettings {
    private static let folderKey = "dataFolderPath"

    static var defaultFolder: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Mobile Documents/com~apple~CloudDocs/Documents/COMPTES/Comptes95", isDirectory: true)
    }

    static var dataFolder: URL {
        get { UserDefaults.standard.string(forKey: folderKey).map { URL(fileURLWithPath: $0, isDirectory: true) } ?? defaultFolder }
        set { UserDefaults.standard.set(newValue.path, forKey: folderKey) }
    }
}
```

`Comptes95/Services/DataLocation.swift` :
```swift
import Foundation
import SwiftData

enum DataLocation {
    static let storeFileName = "Comptes95.store"

    static func storeURL(in folder: URL) -> URL { folder.appendingPathComponent(storeFileName) }

    /// Crée le dossier si besoin, puis ouvre (ou crée) la base.
    static func openContainer(folder: URL) throws -> ModelContainer {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let config = ModelConfiguration(schema: Schema(SchemaModels.all), url: storeURL(in: folder))
        return try ModelContainer(for: Schema(SchemaModels.all), configurations: config)
    }
}
```

`Comptes95/Services/Backup.swift` :
```swift
import Foundation

/// Copies de la base dans `<dossier>/Sauvegardes/aaaa-mm-jj_hhmmss-motif/`.
enum Backup {
    static let folderName = "Sauvegardes"

    @discardableResult
    static func run(storeURL: URL, reason: String, now: Date = Date(), keep: Int = 30) throws -> URL {
        let fm = FileManager.default
        let root = storeURL.deletingLastPathComponent().appendingPathComponent(folderName, isDirectory: true)
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd_HHmmss"
        let target = root.appendingPathComponent("\(f.string(from: now))-\(reason)", isDirectory: true)
        try fm.createDirectory(at: target, withIntermediateDirectories: true)
        for ext in ["", "-wal", "-shm"] {
            let src = URL(fileURLWithPath: storeURL.path + ext)
            guard fm.fileExists(atPath: src.path) else { continue }
            let dst = target.appendingPathComponent(src.lastPathComponent)
            try? fm.removeItem(at: dst)
            try fm.copyItem(at: src, to: dst)
        }
        try prune(root: root, keep: keep)
        return target
    }

    /// Une sauvegarde « jour » si aucune n'a été faite aujourd'hui. Renvoie nil sinon (ou si la base n'existe pas).
    @discardableResult
    static func dailyIfNeeded(storeURL: URL, now: Date = Date(), keep: Int = 30) throws -> URL? {
        let fm = FileManager.default
        guard fm.fileExists(atPath: storeURL.path) else { return nil }
        let root = storeURL.deletingLastPathComponent().appendingPathComponent(folderName, isDirectory: true)
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        let today = f.string(from: now)
        let existing = (try? fm.contentsOfDirectory(atPath: root.path)) ?? []
        if existing.contains(where: { $0.hasPrefix(today) && $0.hasSuffix("-jour") }) { return nil }
        return try run(storeURL: storeURL, reason: "jour", now: now, keep: keep)
    }

    private static func prune(root: URL, keep: Int) throws {
        let fm = FileManager.default
        let names = try fm.contentsOfDirectory(atPath: root.path).filter { !$0.hasPrefix(".") }.sorted()
        for name in names.dropLast(keep) { try fm.removeItem(at: root.appendingPathComponent(name)) }
    }
}
```

- [ ] **Step 4 : lancer** → PASS ; `scripts/test.sh` → `TESTS OK`.
- [ ] **Step 5 : commit** `git add -A && git commit -m "Emplacement des données et sauvegardes"`

---

### Task 10 : composants Windows 95

**Files:**
- Create: `Comptes95/Views/Win95/Win95.swift`, `Comptes95/Views/Win95/Win95Bars.swift`
- Test: `Comptes95Tests/Win95SmokeTests.swift`

- [ ] **Step 1 : test de rendu**

```swift
import SwiftUI
import XCTest
@testable import Comptes95

@MainActor
final class Win95SmokeTests: XCTestCase {
    func render(_ view: some View, size: CGSize = CGSize(width: 600, height: 200)) -> NSBitmapImageRep? {
        let host = NSHostingView(rootView: view.frame(width: size.width, height: size.height))
        host.frame = NSRect(origin: .zero, size: size)
        host.layoutSubtreeIfNeeded()
        guard let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds) else { return nil }
        host.cacheDisplay(in: host.bounds, to: rep)
        return rep
    }

    func testComponentsRender() {
        let view = VStack(spacing: 0) {
            Win95Toolbar(items: [.init(id: "a", title: "Registre", symbol: "book.fill", enabled: true),
                                 .init(id: "b", title: "Budget", symbol: "chart.bar.fill", enabled: false)],
                         selection: .constant("a"))
            Win95Tabs(titles: ["Courant", "Épargne"], selection: .constant(0))
            Win95Panel(style: .sunken) { Text("Contenu").font(Win95.font) }
            Win95StatusBar(cells: ["Pointé : 1,00", "Solde : 2,00"])
            Button("OK") {}.buttonStyle(Win95ButtonStyle())
        }
        XCTAssertNotNil(render(view))
    }

    func testFaceColorIsClassicGray() {
        let c = NSColor(Win95.face).usingColorSpace(.sRGB)!
        XCTAssertEqual(c.redComponent, 192.0 / 255.0, accuracy: 0.01)
    }
}
```

- [ ] **Step 2 : lancer** → échec.

- [ ] **Step 3 : implémentation**

`Comptes95/Views/Win95/Win95.swift` :
```swift
import SwiftUI

enum Win95 {
    static let face = Color(red: 192 / 255, green: 192 / 255, blue: 192 / 255)
    static let light = Color.white
    static let shadow = Color(red: 128 / 255, green: 128 / 255, blue: 128 / 255)
    static let darkShadow = Color(red: 64 / 255, green: 64 / 255, blue: 64 / 255)
    static let navy = Color(red: 0, green: 0, blue: 128 / 255)
    static let ledgerAlt = Color(red: 232 / 255, green: 244 / 255, blue: 232 / 255)
    static let debit = Color(red: 160 / 255, green: 0, blue: 0)
    static let credit = Color(red: 0, green: 96 / 255, blue: 0)
    static let font = Font.custom("Tahoma", size: 11)
    static let fontBold = Font.custom("Tahoma", size: 11).bold()
    static let fontSmall = Font.custom("Tahoma", size: 10)
}

enum BevelStyle { case raised, sunken }

/// Relief Windows 95 : deux traits clairs en haut/gauche et sombres en bas/droite (inversés si creusé).
struct Bevel: ViewModifier {
    var style: BevelStyle
    var width: CGFloat = 2

    func body(content: Content) -> some View {
        content.overlay(
            GeometryReader { g in
                let w = g.size.width, h = g.size.height
                let topLeft = style == .raised ? Win95.light : Win95.shadow
                let bottomRight = style == .raised ? Win95.darkShadow : Win95.light
                Path { p in
                    p.move(to: CGPoint(x: 0, y: h)); p.addLine(to: .zero); p.addLine(to: CGPoint(x: w, y: 0))
                }.stroke(topLeft, lineWidth: width)
                Path { p in
                    p.move(to: CGPoint(x: w, y: 0)); p.addLine(to: CGPoint(x: w, y: h)); p.addLine(to: CGPoint(x: 0, y: h))
                }.stroke(bottomRight, lineWidth: width)
            }
            .allowsHitTesting(false)
        )
    }
}

extension View {
    func win95Bevel(_ style: BevelStyle = .raised, width: CGFloat = 2) -> some View { modifier(Bevel(style: style, width: width)) }
}

struct Win95ButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(Win95.font)
            .foregroundStyle(isEnabled ? Color.black : Win95.shadow)
            .padding(.horizontal, 10).padding(.vertical, 3)
            .frame(minWidth: 70)
            .background(Win95.face)
            .win95Bevel(configuration.isPressed ? .sunken : .raised)
            .offset(x: configuration.isPressed ? 1 : 0, y: configuration.isPressed ? 1 : 0)
    }
}

struct Win95Panel<Content: View>: View {
    var style: BevelStyle = .raised
    @ViewBuilder var content: Content

    var body: some View {
        content
            .background(style == .sunken ? Color.white : Win95.face)
            .win95Bevel(style)
    }
}

/// Champ de saisie creusé.
struct Win95Field: View {
    var placeholder: String
    @Binding var text: String
    var alignment: TextAlignment = .leading

    var body: some View {
        TextField(placeholder, text: $text)
            .textFieldStyle(.plain)
            .font(Win95.font)
            .multilineTextAlignment(alignment)
            .padding(.horizontal, 3).padding(.vertical, 2)
            .background(Color.white)
            .win95Bevel(.sunken)
    }
}
```

`Comptes95/Views/Win95/Win95Bars.swift` :
```swift
import SwiftUI

struct Win95Toolbar: View {
    struct Item: Identifiable {
        var id: String
        var title: String
        var symbol: String
        var enabled: Bool
    }

    var items: [Item]
    @Binding var selection: String

    var body: some View {
        HStack(spacing: 3) {
            ForEach(items) { item in
                Button { selection = item.id } label: {
                    VStack(spacing: 2) {
                        Image(systemName: item.symbol).font(.system(size: 18)).symbolRenderingMode(.multicolor)
                        Text(item.title).font(Win95.fontSmall)
                    }
                    .frame(width: 70, height: 42)
                    .foregroundStyle(item.enabled ? Color.black : Win95.shadow)
                    .background(selection == item.id ? Color(white: 0.83) : Win95.face)
                    .win95Bevel(selection == item.id ? .sunken : .raised)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(!item.enabled)
                .help(item.enabled ? item.title : "\(item.title) — bientôt")
                .accessibilityLabel(item.title)
            }
            Spacer()
        }
        .padding(4)
        .background(Win95.face)
        .overlay(alignment: .bottom) { Rectangle().fill(Win95.shadow).frame(height: 1) }
    }
}

struct Win95Tabs: View {
    var titles: [String]
    @Binding var selection: Int
    var overflow: [String] = []
    var onOverflow: (Int) -> Void = { _ in }

    var body: some View {
        HStack(alignment: .bottom, spacing: 2) {
            ForEach(Array(titles.enumerated()), id: \.offset) { i, title in
                Text(title)
                    .font(i == selection ? Win95.fontBold : Win95.font)
                    .padding(.horizontal, 10).padding(.vertical, 3)
                    .background(Win95.face)
                    .win95Bevel(.raised)
                    .offset(y: i == selection ? 1 : 3)
                    .onTapGesture { selection = i }
                    .accessibilityAddTraits(i == selection ? [.isButton, .isSelected] : .isButton)
            }
            if !overflow.isEmpty {
                Menu("▸ \(overflow.count) autres") {
                    ForEach(Array(overflow.enumerated()), id: \.offset) { i, name in Button(name) { onOverflow(i) } }
                }
                .menuStyle(.borderlessButton)
                .font(Win95.font)
                .fixedSize()
                .padding(.horizontal, 6)
            }
            Spacer()
        }
        .padding(.horizontal, 6).padding(.top, 4)
        .background(Win95.face)
    }
}

struct Win95StatusBar: View {
    var cells: [String]

    var body: some View {
        HStack(spacing: 4) {
            ForEach(Array(cells.enumerated()), id: \.offset) { _, text in
                Text(text).font(Win95.font).lineLimit(1)
                    .padding(.horizontal, 6).padding(.vertical, 2)
                    .win95Bevel(.sunken, width: 1)
            }
            Spacer()
        }
        .padding(4)
        .background(Win95.face)
    }
}
```

- [ ] **Step 4 : lancer** → PASS ; `scripts/test.sh` → `TESTS OK`.
- [ ] **Step 5 : commit** `git add -A && git commit -m "Composants Windows 95"`

---

### Task 11 : fenêtre principale, ouverture de la base, accueil

**Files:**
- Modify: `Comptes95/Comptes95App.swift`
- Create: `Comptes95/Views/MainView.swift`, `Comptes95/Views/HomeView.swift`

Pas de test unitaire (vue) ; la suite doit compiler et passer.

- [ ] **Step 1 : `Comptes95App.swift`** (remplace le contenu)

```swift
import SwiftData
import SwiftUI

@main
struct Comptes95App: App {
    static var isRunningTests: Bool { ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil }

    var body: some Scene {
        WindowGroup("Comptes 95") {
            if Self.isRunningTests { Text("Tests") } else { RootView() }
        }
        .defaultSize(width: 1280, height: 820)
    }
}

struct RootView: View {
    @State private var container: ModelContainer?
    @State private var error: String?
    @State private var folder = AppSettings.dataFolder

    var body: some View {
        Group {
            if let container {
                MainView(storeURL: DataLocation.storeURL(in: folder)).modelContainer(container)
            } else if let error {
                VStack(spacing: 12) {
                    Text("Impossible d'ouvrir les données").font(Win95.fontBold)
                    Text(error).font(Win95.font)
                    HStack {
                        Button("Choisir un dossier…", action: chooseFolder).buttonStyle(Win95ButtonStyle())
                        Button("Réessayer", action: open).buttonStyle(Win95ButtonStyle())
                    }
                }
                .padding(30).background(Win95.face).win95Bevel()
                .frame(maxWidth: .infinity, maxHeight: .infinity).background(Color(red: 0, green: 0.5, blue: 0.5))
            } else {
                Color(red: 0, green: 0.5, blue: 0.5)
            }
        }
        .frame(minWidth: 1000, minHeight: 640)
        .onAppear(perform: open)
    }

    private func open() {
        do {
            container = try DataLocation.openContainer(folder: folder)
            error = nil
            try? Backup.dailyIfNeeded(storeURL: DataLocation.storeURL(in: folder))
        } catch {
            self.error = error.localizedDescription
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

- [ ] **Step 2 : `Views/MainView.swift`**

```swift
import SwiftData
import SwiftUI

enum Screen: String, CaseIterable {
    case home, register, fixedCharges, scheduled, budget, reports, importer, accounts

    var title: String {
        switch self {
        case .home: "Accueil"
        case .register: "Registre"
        case .fixedCharges: "Charges fixes"
        case .scheduled: "Échéances"
        case .budget: "Budget"
        case .reports: "Rapports"
        case .importer: "Importer"
        case .accounts: "Comptes"
        }
    }

    var symbol: String {
        switch self {
        case .home: "house.fill"
        case .register: "book.closed.fill"
        case .fixedCharges: "pin.fill"
        case .scheduled: "calendar"
        case .budget: "chart.bar.fill"
        case .reports: "chart.pie.fill"
        case .importer: "tray.and.arrow.down.fill"
        case .accounts: "building.columns.fill"
        }
    }

    /// Écrans disponibles dans ce plan ; les autres arrivent avec les plans suivants.
    var isAvailable: Bool { [.home, .register, .importer, .accounts].contains(self) }
}

struct MainView: View {
    var storeURL: URL
    @State private var screen = Screen.register.rawValue
    @State private var selectedAccount: PersistentIdentifier?

    var body: some View {
        VStack(spacing: 0) {
            Win95Toolbar(items: Screen.allCases.map { .init(id: $0.rawValue, title: $0.title, symbol: $0.symbol, enabled: $0.isAvailable) },
                         selection: $screen)
            Group {
                switch Screen(rawValue: screen) ?? .home {
                case .home: HomeView(onOpenAccount: { selectedAccount = $0; screen = Screen.register.rawValue })
                case .register: RegisterContainer(selectedAccount: $selectedAccount)
                case .importer: ImportView(storeURL: storeURL)
                case .accounts: AccountsView()
                default: Color.clear
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Win95.face)
        }
        .font(Win95.font)
    }
}
```

- [ ] **Step 3 : `Views/HomeView.swift`**

```swift
import SwiftData
import SwiftUI

struct HomeView: View {
    var onOpenAccount: (PersistentIdentifier) -> Void
    @Query(sort: [SortDescriptor(\Account.order), SortDescriptor(\Account.name)]) private var accounts: [Account]

    private func balance(_ a: Account) -> Int {
        Ledger.summary(opening: a.openingBalanceCents, entries: a.transactions.map(\.ledgerEntry), today: Date()).today
    }

    var body: some View {
        let visible = accounts.filter { !$0.hidden }
        let total = visible.filter(\.includedInTotal).reduce(0) { $0 + balance($1) }
        VStack(alignment: .leading, spacing: 8) {
            Text("Soldes au \(Day.format(Date()))").font(Win95.fontBold)
            Win95Panel(style: .sunken) {
                ScrollView {
                    VStack(spacing: 0) {
                        ForEach(Array(visible.enumerated()), id: \.element.persistentModelID) { i, a in
                            let b = balance(a)
                            HStack {
                                Image(systemName: a.kind.symbol).foregroundStyle(Win95.navy).frame(width: 18)
                                Text(a.name)
                                Spacer()
                                Text(Money.format(b, currency: true)).foregroundStyle(b < 0 ? Win95.debit : .black).monospacedDigit()
                            }
                            .padding(.horizontal, 6).padding(.vertical, 3)
                            .background(i % 2 == 0 ? Win95.ledgerAlt : .white)
                            .contentShape(Rectangle())
                            .onTapGesture(count: 2) { onOpenAccount(a.persistentModelID) }
                        }
                        HStack {
                            Text("Total").font(Win95.fontBold)
                            Spacer()
                            Text(Money.format(total, currency: true)).font(Win95.fontBold).monospacedDigit()
                        }
                        .padding(6)
                        .overlay(alignment: .top) { Rectangle().fill(Win95.shadow).frame(height: 1) }
                    }
                }
            }
            .frame(maxWidth: 520)
            Text("Double-cliquez sur un compte pour ouvrir son registre.").font(Win95.fontSmall).foregroundStyle(Win95.darkShadow)
        }
        .padding(12)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}
```

Note : `RegisterContainer`, `ImportView` et `AccountsView` sont écrites aux tâches 12, 17 et 14.
Pour que cette tâche compile seule, créer des versions provisoires dans leurs fichiers définitifs :

```swift
// Views/Register/RegisterView.swift (provisoire, remplacé tâche 12)
import SwiftData
import SwiftUI
struct RegisterContainer: View {
    @Binding var selectedAccount: PersistentIdentifier?
    var body: some View { Text("Registre") }
}
```
```swift
// Views/Import/ImportView.swift (provisoire, remplacé tâche 17)
import SwiftUI
struct ImportView: View {
    var storeURL: URL
    var body: some View { Text("Importer") }
}
```
```swift
// Views/Accounts/AccountsView.swift (provisoire, remplacé tâche 14)
import SwiftUI
struct AccountsView: View { var body: some View { Text("Comptes") } }
```

- [ ] **Step 4 : lancer** `scripts/test.sh` → `TESTS OK` ; `scripts/build.sh` → `BUILD OK`.
- [ ] **Step 5 : commit** `git add -A && git commit -m "Fenêtre principale, ouverture de la base et accueil"`

---

### Task 12 : registre (affichage, pointage, barre d'état)

**Files:**
- Modify: `Comptes95/Views/Register/RegisterView.swift` (remplace le provisoire)
- Create: `Comptes95/Views/Register/RegisterRow.swift`

- [ ] **Step 1 : `RegisterRow.swift`**

```swift
import SwiftUI

/// Largeurs des colonnes, partagées par l'en-tête, les lignes et la ligne de saisie.
enum RegisterColumns {
    static let date: CGFloat = 70
    static let number: CGFloat = 70
    static let payee: CGFloat = 220
    static let category: CGFloat = 200
    static let amount: CGFloat = 90
    static let mark: CGFloat = 22
    static let balance: CGFloat = 100
}

struct RegisterHeader: View {
    var body: some View {
        HStack(spacing: 0) {
            cell("Date", RegisterColumns.date)
            cell("N°", RegisterColumns.number)
            cell("Bénéficiaire", RegisterColumns.payee)
            cell("Catégorie", RegisterColumns.category)
            cell("Mémo", nil)
            cell("Débit", RegisterColumns.amount, trailing: true)
            cell("R", RegisterColumns.mark)
            cell("Crédit", RegisterColumns.amount, trailing: true)
            cell("Solde", RegisterColumns.balance, trailing: true)
        }
        .font(Win95.font)
    }

    private func cell(_ title: String, _ width: CGFloat?, trailing: Bool = false) -> some View {
        Text(title)
            .frame(maxWidth: width == nil ? .infinity : width, alignment: trailing ? .trailing : .leading)
            .frame(width: width)
            .padding(.horizontal, 4).padding(.vertical, 2)
            .background(Win95.face)
            .win95Bevel(.raised, width: 1)
    }
}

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
}

struct RegisterRow: View {
    var row: RegisterRowData
    var index: Int
    var selected: Bool
    var onToggleCleared: () -> Void

    var body: some View {
        let fg: Color = selected ? .white : (row.isPlanned ? Win95.shadow : .black)
        HStack(spacing: 0) {
            text(Day.format(row.date), RegisterColumns.date)
            text(row.number, RegisterColumns.number)
            text(row.payee, RegisterColumns.payee)
            text(row.category, RegisterColumns.category, color: selected ? .white : Win95.navy)
            text(row.memo, nil)
            text(row.amountCents < 0 ? Money.format(-row.amountCents) : "", RegisterColumns.amount, trailing: true)
            Text(row.status.mark)
                .frame(width: RegisterColumns.mark)
                .contentShape(Rectangle())
                .onTapGesture(perform: onToggleCleared)
                .accessibilityLabel(row.status == .none ? "Pointer" : "Pointée")
            text(row.amountCents > 0 ? Money.format(row.amountCents) : "", RegisterColumns.amount, trailing: true,
                 color: selected ? .white : Win95.credit)
            text(Money.format(row.balanceCents), RegisterColumns.balance, trailing: true,
                 color: selected ? .white : (row.balanceCents < 0 ? Win95.debit : .black))
        }
        .font(Win95.font)
        .foregroundStyle(fg)
        .frame(height: 18)
        .background(selected ? Win95.navy : (index % 2 == 0 ? Win95.ledgerAlt : Color.white))
    }

    private func text(_ s: String, _ width: CGFloat?, trailing: Bool = false, color: Color? = nil) -> some View {
        Text(s).lineLimit(1).monospacedDigit()
            .foregroundStyle(color ?? (selected ? .white : (row.isPlanned ? Win95.shadow : .black)))
            .frame(maxWidth: width == nil ? .infinity : width, alignment: trailing ? .trailing : .leading)
            .frame(width: width)
            .padding(.horizontal, 4)
    }
}
```

- [ ] **Step 2 : `RegisterView.swift`** (contient aussi `RegisterContainer`)

```swift
import SwiftData
import SwiftUI

/// Onglets des comptes + registre du compte choisi.
struct RegisterContainer: View {
    @Binding var selectedAccount: PersistentIdentifier?
    @Query(sort: [SortDescriptor(\Account.order), SortDescriptor(\Account.name)]) private var accounts: [Account]
    static let visibleTabs = 6

    var body: some View {
        let visible = accounts.filter { !$0.hidden }
        let current = visible.first { $0.persistentModelID == selectedAccount } ?? visible.first
        VStack(spacing: 0) {
            if visible.isEmpty {
                Text("Aucun compte. Créez-en un dans « Comptes » ou importez iCompta.")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                // L'onglet du compte courant reste visible même s'il est au-delà des premiers.
                var tabs = Array(visible.prefix(Self.visibleTabs))
                let _ = {
                    if let current, !tabs.contains(where: { $0.persistentModelID == current.persistentModelID }) {
                        tabs[tabs.count - 1] = current
                    }
                }()
                let others = visible.filter { a in !tabs.contains { $0.persistentModelID == a.persistentModelID } }
                Win95Tabs(titles: tabs.map(\.name),
                          selection: Binding(get: { tabs.firstIndex { $0.persistentModelID == current?.persistentModelID } ?? 0 },
                                             set: { selectedAccount = tabs[$0].persistentModelID }),
                          overflow: others.map(\.name),
                          onOverflow: { selectedAccount = others[$0].persistentModelID })
                if let current {
                    RegisterView(account: current).id(current.persistentModelID)
                }
            }
        }
    }
}

struct RegisterView: View {
    var account: Account
    @Environment(\.modelContext) private var context
    @State private var selection: UUID?
    @State private var editing: Transaction?
    @State private var reconciling = false
    @State private var errorMessage: String?

    private var rows: [RegisterRowData] {
        let txs = account.transactions
        let balances = Ledger.runningBalances(opening: account.openingBalanceCents, entries: txs.map(\.ledgerEntry))
        let byID = Dictionary(txs.map { ($0.uid, $0) }, uniquingKeysWith: { a, _ in a })
        return Ledger.sorted(txs.map(\.ledgerEntry)).compactMap { e in
            guard let t = byID[e.id] else { return nil }
            return RegisterRowData(id: t.uid, date: t.date, number: t.number.isEmpty ? t.method : t.number,
                                   payee: t.payee, category: categoryLabel(t), memo: t.memo,
                                   amountCents: t.amountCents, status: t.status,
                                   balanceCents: balances[t.uid] ?? 0, isPlanned: t.isPlanned)
        }
    }

    private func categoryLabel(_ t: Transaction) -> String {
        if t.transferGroupID != nil, let peer = try? TransactionStore.peer(of: t, context: context) {
            return "[\(peer.account?.name ?? "?")]"
        }
        let splits = t.orderedSplits
        if splits.count > 1 { return "— Ventilée (\(splits.count)) —" }
        return splits.first?.category?.path ?? ""
    }

    var body: some View {
        let data = rows
        let summary = Ledger.summary(opening: account.openingBalanceCents, entries: account.transactions.map(\.ledgerEntry), today: Date())
        VStack(spacing: 0) {
            Win95Panel(style: .sunken) {
                VStack(spacing: 0) {
                    RegisterHeader()
                    ScrollViewReader { proxy in
                        ScrollView {
                            LazyVStack(spacing: 0) {
                                ForEach(Array(data.enumerated()), id: \.element.id) { i, row in
                                    RegisterRow(row: row, index: i, selected: selection == row.id) {
                                        if let t = account.transactions.first(where: { $0.uid == row.id }) {
                                            TransactionStore.toggleCleared(t)
                                            try? context.save()
                                        }
                                    }
                                    .id(row.id)
                                    .contentShape(Rectangle())
                                    .onTapGesture { selection = row.id }
                                    .simultaneousGesture(TapGesture(count: 2).onEnded {
                                        editing = account.transactions.first { $0.uid == row.id }
                                    })
                                    .contextMenu {
                                        Button("Modifier…") { editing = account.transactions.first { $0.uid == row.id } }
                                        Button("Supprimer", role: .destructive) { delete(row.id) }
                                    }
                                }
                            }
                        }
                        .onAppear { if let last = data.last?.id { proxy.scrollTo(last, anchor: .bottom) } }
                    }
                    EntryLine(account: account) { newID in selection = newID }
                }
            }
            .padding(6)
            Win95StatusBar(cells: [
                "Pointé : \(Money.format(summary.cleared, currency: true))",
                "\(summary.unclearedCount) à pointer",
                "Aujourd'hui : \(Money.format(summary.today, currency: true))",
                "Solde final : \(Money.format(summary.final, currency: true))",
            ])
            .overlay(alignment: .trailing) {
                Button("Rapprocher…") { reconciling = true }.buttonStyle(Win95ButtonStyle()).padding(.trailing, 6)
            }
        }
        .sheet(item: $editing) { t in TransactionEditor(transaction: t) }
        .sheet(isPresented: $reconciling) { ReconcileSheet(account: account, clearedCents: summary.cleared) }
        .alert("Erreur", isPresented: Binding(get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } })) {
            Button("OK") {}
        } message: { Text(errorMessage ?? "") }
    }

    private func delete(_ id: UUID) {
        guard let t = account.transactions.first(where: { $0.uid == id }) else { return }
        do { try TransactionStore.delete(t, context: context) } catch { errorMessage = error.localizedDescription }
    }
}
```

Pour compiler avant les tâches 13 et 14 (`EntryLine`, `TransactionEditor`, `ReconcileSheet`), créer
des versions provisoires dans leurs fichiers définitifs :

```swift
// Views/Register/EntryLine.swift (provisoire)
import SwiftUI
struct EntryLine: View {
    var account: Account
    var onSaved: (UUID) -> Void
    var body: some View { EmptyView() }
}
```
```swift
// Views/Register/TransactionEditor.swift (provisoire)
import SwiftUI
struct TransactionEditor: View {
    var transaction: Transaction
    var body: some View { Text("Opération") }
}
```
```swift
// Views/Register/ReconcileSheet.swift (provisoire)
import SwiftUI
struct ReconcileSheet: View {
    var account: Account
    var clearedCents: Int
    var body: some View { Text("Rapprochement") }
}
```

Performance : `rows` est recalculé à chaque rendu (10 000 opérations sur certains comptes au plus,
le plus gros compte en a quelques milliers). Si le défilement n'est pas fluide lors de l'essai réel
(tâche 18), mettre `rows` en cache dans un `@State` recalculé sur `.onChange(of: account.transactions.count)`
et après chaque enregistrement.

- [ ] **Step 3 : lancer** `scripts/test.sh` → `TESTS OK`.
- [ ] **Step 4 : commit** `git add -A && git commit -m "Registre : affichage, soldes, pointage et barre d'état"`

---

### Task 13 : ligne de saisie avec complétion

**Files:**
- Modify: `Comptes95/Views/Register/EntryLine.swift` (remplace le provisoire)

- [ ] **Step 1 : implémentation**

```swift
import SwiftData
import SwiftUI

struct EntryLine: View {
    var account: Account
    var onSaved: (UUID) -> Void
    @Environment(\.modelContext) private var context
    @Query(sort: \Payee.name) private var payees: [Payee]
    @Query(sort: \Category.name) private var categories: [Category]
    @Query(sort: \Account.name) private var accounts: [Account]
    @State private var entry = RegisterEntry.empty()
    @State private var showSuggestions = false
    @State private var error: String?
    @FocusState private var focus: Field?

    enum Field: Hashable { case number, payee, category, memo, debit, credit }

    private var suggestions: [String] {
        PayeeCompleter.suggestions(entry.payee, in: payees.map { ($0.name, $0.useCount) })
            .filter { $0 != entry.payee }
    }

    private var categoryChoices: [String] {
        categories.map(\.path).sorted() + accounts.filter { $0.persistentModelID != account.persistentModelID }.map { "[\($0.name)]" }
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 2) {
                DatePicker("", selection: $entry.date, displayedComponents: .date)
                    .labelsHidden().datePickerStyle(.field).font(Win95.font)
                    .frame(width: RegisterColumns.date)
                Win95Field(placeholder: "N°", text: $entry.number).frame(width: RegisterColumns.number).focused($focus, equals: .number)
                Win95Field(placeholder: "Bénéficiaire", text: $entry.payee)
                    .frame(width: RegisterColumns.payee)
                    .focused($focus, equals: .payee)
                    .onChange(of: entry.payee) { showSuggestions = focus == .payee && !suggestions.isEmpty }
                    .popover(isPresented: $showSuggestions, arrowEdge: .top) {
                        VStack(alignment: .leading, spacing: 0) {
                            ForEach(suggestions, id: \.self) { name in
                                Button { choosePayee(name) } label: {
                                    Text(name).font(Win95.font).frame(maxWidth: .infinity, alignment: .leading).padding(4)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .frame(width: RegisterColumns.payee)
                    }
                Win95Field(placeholder: "Catégorie ou [Compte]", text: $entry.category)
                    .frame(width: RegisterColumns.category)
                    .focused($focus, equals: .category)
                    .overlay(alignment: .trailing) {
                        Menu("") { ForEach(categoryChoices, id: \.self) { c in Button(c) { entry.category = c } } }
                            .menuStyle(.borderlessButton).frame(width: 18).padding(.trailing, 2)
                    }
                Win95Field(placeholder: "Mémo", text: $entry.memo).focused($focus, equals: .memo)
                Win95Field(placeholder: "Débit", text: $entry.debit, alignment: .trailing)
                    .frame(width: RegisterColumns.amount).focused($focus, equals: .debit)
                Spacer().frame(width: RegisterColumns.mark)
                Win95Field(placeholder: "Crédit", text: $entry.credit, alignment: .trailing)
                    .frame(width: RegisterColumns.amount).focused($focus, equals: .credit)
                Button("Enregistrer", action: save).buttonStyle(Win95ButtonStyle())
                    .keyboardShortcut(.defaultAction)
                    .frame(width: RegisterColumns.balance)
            }
            .padding(4)
            if let error {
                Text(error).font(Win95.font).foregroundStyle(Win95.debit).frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 6)
            }
        }
        .background(Win95.face)
        .overlay(alignment: .top) { Rectangle().fill(Win95.shadow).frame(height: 1) }
    }

    private func choosePayee(_ name: String) {
        entry.payee = name
        showSuggestions = false
        if entry.category.isEmpty, let p = payees.first(where: { $0.name == name }), let c = p.lastCategory {
            entry.category = c.path
        }
        focus = .debit
    }

    private func save() {
        do {
            let draft = try entry.draft(account: account, context: context)
            let t = try TransactionStore.create(draft, in: account, context: context)
            let keepDate = entry.date
            entry = RegisterEntry.empty(date: keepDate)
            error = nil
            focus = .payee
            onSaved(t.uid)
        } catch {
            self.error = error.localizedDescription
        }
    }
}
```

- [ ] **Step 2 : lancer** `scripts/test.sh` → `TESTS OK`.
- [ ] **Step 3 : commit** `git add -A && git commit -m "Registre : ligne de saisie avec complétion"`

---

### Task 14 : éditeur d'opération (ventilations), rapprochement, comptes

**Files:**
- Modify: `Comptes95/Views/Register/TransactionEditor.swift`, `Comptes95/Views/Register/ReconcileSheet.swift`,
  `Comptes95/Views/Accounts/AccountsView.swift` (remplacent les provisoires)

- [ ] **Step 1 : `TransactionEditor.swift`**

```swift
import SwiftData
import SwiftUI

struct TransactionEditor: View {
    var transaction: Transaction
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \Category.name) private var categories: [Category]
    @State private var draft: TransactionDraft?
    @State private var amountTexts: [String] = []
    @State private var error: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Modifier l'opération").font(Win95.fontBold)
            if let binding = Binding($draft) {
                Grid(alignment: .leading, horizontalSpacing: 8, verticalSpacing: 6) {
                    GridRow { Text("Date"); DatePicker("", selection: binding.date, displayedComponents: .date).labelsHidden() }
                    GridRow { Text("Bénéficiaire"); Win95Field(placeholder: "", text: binding.payee) }
                    GridRow { Text("N°"); Win95Field(placeholder: "", text: binding.number) }
                    GridRow { Text("Mémo"); Win95Field(placeholder: "", text: binding.memo) }
                    GridRow {
                        Text("Statut")
                        Picker("", selection: binding.status) {
                            Text("Non pointée").tag(TransactionStatus.none)
                            Text("Pointée").tag(TransactionStatus.cleared)
                            Text("Rapprochée").tag(TransactionStatus.reconciled)
                        }.labelsHidden().fixedSize()
                    }
                }
                if let other = binding.wrappedValue.transferAccount {
                    Text("Virement avec « \(other.name) » — montant (négatif = sortie) :")
                    Win95Field(placeholder: "Montant", text: amountBinding(0), alignment: .trailing).frame(width: 140)
                } else {
                    Text("Ventilations (montant négatif = dépense)").font(Win95.fontBold)
                    Win95Panel(style: .sunken) {
                        VStack(spacing: 2) {
                            ForEach(binding.splits.indices, id: \.self) { i in
                                HStack {
                                    Picker("", selection: binding.splits[i].category) {
                                        Text("— Aucune —").tag(Category?.none)
                                        ForEach(categories.sorted { $0.path < $1.path }) { c in Text(c.path).tag(Optional(c)) }
                                    }.labelsHidden().frame(width: 240)
                                    Win95Field(placeholder: "Mémo", text: binding.splits[i].memo)
                                    Win95Field(placeholder: "Montant", text: amountBinding(i), alignment: .trailing).frame(width: 100)
                                    Button("−") { removeSplit(i) }.buttonStyle(Win95ButtonStyle()).disabled(binding.wrappedValue.splits.count == 1)
                                }
                            }
                        }.padding(4)
                    }
                    HStack {
                        Button("Ajouter une ligne") { addSplit() }.buttonStyle(Win95ButtonStyle())
                        Spacer()
                        Text("Total : \(Money.format(totalCents, currency: true))").font(Win95.fontBold)
                    }
                }
            }
            if let error { Text(error).foregroundStyle(Win95.debit) }
            HStack {
                Button("Supprimer", role: .destructive) {
                    try? TransactionStore.delete(transaction, context: context); dismiss()
                }.buttonStyle(Win95ButtonStyle())
                Spacer()
                Button("Annuler") { dismiss() }.buttonStyle(Win95ButtonStyle()).keyboardShortcut(.cancelAction)
                Button("OK", action: save).buttonStyle(Win95ButtonStyle()).keyboardShortcut(.defaultAction)
            }
        }
        .font(Win95.font)
        .padding(14)
        .frame(width: 620)
        .background(Win95.face)
        .onAppear {
            let d = TransactionStore.draft(from: transaction, context: context)
            draft = d
            amountTexts = d.splits.map { Money.format($0.amountCents) }
        }
    }

    private var totalCents: Int { amountTexts.compactMap(Money.parse).reduce(0, +) }

    private func amountBinding(_ i: Int) -> Binding<String> {
        Binding(get: { i < amountTexts.count ? amountTexts[i] : "" },
                set: { if i < amountTexts.count { amountTexts[i] = $0 } })
    }

    private func addSplit() {
        draft?.splits.append(.init(amountCents: 0, category: nil, memo: ""))
        amountTexts.append("")
    }

    private func removeSplit(_ i: Int) {
        guard var d = draft, d.splits.count > 1, i < d.splits.count else { return }
        d.splits.remove(at: i)
        amountTexts.remove(at: i)
        draft = d
    }

    private func save() {
        guard var d = draft else { return }
        var parts: [TransactionDraft.Part] = []
        for (i, part) in d.splits.enumerated() {
            guard let cents = Money.parse(amountTexts[i]) else { error = "Montant illisible à la ligne \(i + 1)."; return }
            parts.append(.init(amountCents: cents, category: part.category, memo: part.memo))
        }
        d.splits = parts
        do { try TransactionStore.update(transaction, with: d, context: context); dismiss() }
        catch { self.error = error.localizedDescription }
    }
}
```

- [ ] **Step 2 : `ReconcileSheet.swift`**

```swift
import SwiftData
import SwiftUI

struct ReconcileSheet: View {
    var account: Account
    var clearedCents: Int
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var statementText = ""
    @State private var error: String?

    private var statement: Int? { Money.parse(statementText) }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Rapprocher « \(account.name) »").font(Win95.fontBold)
            Text("Pointez dans le registre les opérations qui figurent sur le relevé, puis saisissez son solde de fin.")
            HStack { Text("Solde du relevé :"); Win95Field(placeholder: "0,00", text: $statementText, alignment: .trailing).frame(width: 140) }
            Text("Solde pointé : \(Money.format(clearedCents, currency: true))")
            if let s = statement {
                let diff = Reconciliation.difference(clearedCents: clearedCents, statementCents: s)
                Text(diff == 0 ? "Différence : 0,00 € — le compte est rapproché."
                               : "Différence : \(Money.format(diff, currency: true))")
                    .font(Win95.fontBold).foregroundStyle(diff == 0 ? Win95.credit : Win95.debit)
            }
            if let error { Text(error).foregroundStyle(Win95.debit) }
            HStack {
                Spacer()
                Button("Annuler") { dismiss() }.buttonStyle(Win95ButtonStyle()).keyboardShortcut(.cancelAction)
                Button("Terminer") {
                    do { try Reconciliation.finish(account: account, context: context); dismiss() }
                    catch { self.error = error.localizedDescription }
                }
                .buttonStyle(Win95ButtonStyle())
                .disabled(statement.map { Reconciliation.difference(clearedCents: clearedCents, statementCents: $0) != 0 } ?? true)
                .keyboardShortcut(.defaultAction)
            }
        }
        .font(Win95.font).padding(14).frame(width: 420).background(Win95.face)
    }
}
```

- [ ] **Step 3 : `AccountsView.swift`**

```swift
import SwiftData
import SwiftUI

struct AccountsView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: [SortDescriptor(\Account.order), SortDescriptor(\Account.name)]) private var accounts: [Account]
    @Query(sort: \AccountGroup.order) private var groups: [AccountGroup]
    @State private var editing: Account?
    @State private var creating = false

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Button("Nouveau compte…") { creating = true }.buttonStyle(Win95ButtonStyle())
                Button("Nouveau groupe") { context.insert(AccountGroup(name: "Nouveau groupe", order: groups.count)); try? context.save() }
                    .buttonStyle(Win95ButtonStyle())
            }
            Win95Panel(style: .sunken) {
                List {
                    ForEach(groups) { g in
                        Section(g.name) { rows(accounts.filter { $0.group?.persistentModelID == g.persistentModelID }) }
                    }
                    Section("Sans groupe") { rows(accounts.filter { $0.group == nil }) }
                }
                .listStyle(.plain)
                .scrollContentBackground(.hidden)
            }
        }
        .padding(8)
        .sheet(item: $editing) { AccountEditor(account: $0, groups: groups) }
        .sheet(isPresented: $creating) { AccountEditor(account: nil, groups: groups) }
    }

    @ViewBuilder private func rows(_ list: [Account]) -> some View {
        ForEach(list) { a in
            HStack {
                Image(systemName: a.kind.symbol).foregroundStyle(Win95.navy)
                Text(a.name).foregroundStyle(a.hidden ? Win95.shadow : .black)
                Text(a.kind.label).foregroundStyle(Win95.darkShadow)
                Spacer()
                if a.hidden { Text("caché").foregroundStyle(Win95.shadow) }
                Button("Modifier…") { editing = a }.buttonStyle(Win95ButtonStyle())
            }
            .font(Win95.font)
        }
        .onMove { from, to in move(list, from: from, to: to) }
    }

    private func move(_ list: [Account], from: IndexSet, to: Int) {
        var items = list
        items.move(fromOffsets: from, toOffset: to)
        for (i, a) in items.enumerated() { a.order = i }
        try? context.save()
    }
}

struct AccountEditor: View {
    var account: Account?
    var groups: [AccountGroup]
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var kind = AccountKind.checking
    @State private var group: AccountGroup?
    @State private var hidden = false
    @State private var includedInTotal = true
    @State private var opening = "0,00"
    @State private var number = ""
    @State private var confirmDelete = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(account == nil ? "Nouveau compte" : "Modifier le compte").font(Win95.fontBold)
            Grid(alignment: .leading, horizontalSpacing: 8, verticalSpacing: 6) {
                GridRow { Text("Nom"); Win95Field(placeholder: "", text: $name) }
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
                GridRow { Text("Solde initial"); Win95Field(placeholder: "0,00", text: $opening, alignment: .trailing).frame(width: 140) }
                GridRow { Text("Numéro (IBAN)"); Win95Field(placeholder: "", text: $number) }
                GridRow { Text(""); Toggle("Caché", isOn: $hidden) }
                GridRow { Text(""); Toggle("Inclus dans le total", isOn: $includedInTotal) }
            }
            HStack {
                if account != nil {
                    Button("Supprimer…", role: .destructive) { confirmDelete = true }.buttonStyle(Win95ButtonStyle())
                        .confirmationDialog("Supprimer le compte et toutes ses opérations ?", isPresented: $confirmDelete) {
                            Button("Supprimer", role: .destructive) {
                                if let account { context.delete(account); try? context.save() }
                                dismiss()
                            }
                        }
                }
                Spacer()
                Button("Annuler") { dismiss() }.buttonStyle(Win95ButtonStyle()).keyboardShortcut(.cancelAction)
                Button("OK", action: save).buttonStyle(Win95ButtonStyle()).keyboardShortcut(.defaultAction)
                    .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty || Money.parse(opening) == nil)
            }
        }
        .font(Win95.font).padding(14).frame(width: 460).background(Win95.face)
        .onAppear {
            guard let a = account else { return }
            name = a.name; kind = a.kind; group = a.group; hidden = a.hidden
            includedInTotal = a.includedInTotal; opening = Money.format(a.openingBalanceCents); number = a.number
        }
    }

    private func save() {
        let a = account ?? { let n = Account(name: name, kind: kind); context.insert(n); return n }()
        a.name = name.trimmingCharacters(in: .whitespaces)
        a.kind = kind
        a.group = group
        a.hidden = hidden
        a.includedInTotal = includedInTotal
        a.openingBalanceCents = Money.parse(opening) ?? 0
        a.number = number
        try? context.save()
        dismiss()
    }
}
```

- [ ] **Step 4 : lancer** `scripts/test.sh` → `TESTS OK`.
- [ ] **Step 5 : commit** `git add -A && git commit -m "Éditeur d'opération, rapprochement et gestion des comptes"`

---

### Task 15 : lecture du fichier iCompta (`IComptaReader`) et faux fichier de test

**Files:**
- Create: `Comptes95/Import/IComptaReader.swift`, `Comptes95Tests/IComptaFixture.swift`
- Test: `Comptes95Tests/IComptaReaderTests.swift`

Schéma iCompta utile (relevé sur le vrai fichier, structure seulement) :
- `ICAccount(ID, class, name, hidden, parent, "index", comment, number, includedInTotal, warningBalance, type)` —
  `class` vaut `ICAccount`, `ICAccountsGroup` ou `ICPerson` ; `type` vaut `ICAccountType.CheckingAccount`,
  `SavingsAccount`, `CreditCardAccount`, `LoanAccount`, `InvestmentAccount` ; `parent` d'un compte = ID de
  son groupe.
- `ICCategory(ID, parent, "index", name, expense, income)` — `parent` d'une racine = ID absent de la table.
- `ICTransaction(ID, account, date 'aaaa-mm-jj', valueDate, "index", name, comment, amount, useSumOfSplits,
  type, number, status)` — `status` : `ICTransactionStatus.ClearedStatus`, `LockedStatus`, `CreatedStatus`,
  `ImportedStatus`, `PlannedStatus`, `CanceledStatus`. Le bénéficiaire affiché est `name`.
- `ICTransactionSplit(ID, "transaction", "index", amount, comment, category, linkedSplit)` — montants en
  texte décimal à point ; `linkedSplit` relie les deux côtés d'un virement.

- [ ] **Step 1 : faux fichier** `Comptes95Tests/IComptaFixture.swift`

```swift
import Foundation
import SQLite3

/// Fabrique un petit fichier iCompta fictif (mêmes tables et colonnes utiles que le vrai).
enum IComptaFixture {
    static func make() throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("fictif-\(UUID().uuidString).cdb")
        var db: OpaquePointer?
        guard sqlite3_open(url.path, &db) == SQLITE_OK else { throw NSError(domain: "fixture", code: 1) }
        defer { sqlite3_close(db) }
        let sql = """
        CREATE TABLE ICAccount ("sqlID" INTEGER PRIMARY KEY, "ID" TEXT UNIQUE NOT NULL, "class" TEXT NOT NULL,
          "name" TEXT NOT NULL, "hidden" INTEGER NOT NULL, "parent" TEXT NOT NULL, "index" INTEGER NOT NULL,
          "comment" TEXT, "currency" TEXT NOT NULL, "warningBalance" TEXT NOT NULL, "number" TEXT,
          "includedInTotal" INTEGER, "type" TEXT);
        CREATE TABLE ICCategory ("sqlID" INTEGER PRIMARY KEY, "ID" TEXT UNIQUE NOT NULL, "parent" TEXT NOT NULL,
          "index" INTEGER NOT NULL, "name" TEXT NOT NULL, "color" TEXT NOT NULL, "expense" INTEGER NOT NULL, "income" INTEGER NOT NULL);
        CREATE TABLE ICTransaction ("sqlID" INTEGER PRIMARY KEY, "ID" TEXT UNIQUE NOT NULL, "account" TEXT NOT NULL,
          "date" TEXT NOT NULL, "valueDate" TEXT, "index" INTEGER NOT NULL, "name" TEXT NOT NULL, "comment" TEXT,
          "useSumOfSplits" INTEGER NOT NULL, "amount" TEXT, "payee" TEXT, "type" TEXT, "number" TEXT, "status" TEXT NOT NULL);
        CREATE TABLE ICTransactionSplit ("sqlID" INTEGER PRIMARY KEY, "ID" TEXT UNIQUE NOT NULL, "transaction" TEXT NOT NULL,
          "index" INTEGER NOT NULL, "amount" TEXT, "comment" TEXT, "category" TEXT, "linkedSplit" TEXT,
          "ignoredInBudgets" INTEGER NOT NULL DEFAULT 0, "ignoredInReports" INTEGER NOT NULL DEFAULT 0,
          "ignoredInAverageBalance" INTEGER NOT NULL DEFAULT 0, "refund" INTEGER NOT NULL DEFAULT 0, "usesAccountOwners" INTEGER NOT NULL DEFAULT 0);

        INSERT INTO ICAccount VALUES (1,'G1','ICAccountsGroup','Banque fictive',0,'LIB',0,NULL,'EUR','0',NULL,1,NULL);
        INSERT INTO ICAccount VALUES (2,'P1','ICPerson','Titulaire',0,'LIB',0,NULL,'EUR','0',NULL,1,NULL);
        INSERT INTO ICAccount VALUES (3,'A1','ICAccount','Courant fictif',0,'G1',0,'note','EUR','100',
          'BE00 0000 0000 0000',1,'ICAccountType.CheckingAccount');
        INSERT INTO ICAccount VALUES (4,'A2','ICAccount','Épargne fictive',0,'G1',1,NULL,'EUR','0',NULL,1,'ICAccountType.SavingsAccount');
        INSERT INTO ICAccount VALUES (5,'A3','ICAccount','Ancien compte',1,'G1',2,NULL,'EUR','0',NULL,0,'ICAccountType.LoanAccount');

        INSERT INTO ICCategory VALUES (1,'C1','ROOT',0,'Maison','0 0 0 1',1,0);
        INSERT INTO ICCategory VALUES (2,'C2','C1',0,'Énergie','0 0 0 1',1,0);
        INSERT INTO ICCategory VALUES (3,'C3','ROOT',1,'Revenus','0 0 0 1',0,1);
        INSERT INTO ICCategory VALUES (4,'C4','ROOT',2,'Alimentation','0 0 0 1',1,0);

        -- dépense simple pointée
        INSERT INTO ICTransaction VALUES (1,'T1','A1','2026-12-02',NULL,1,'Supermarché',NULL,1,NULL,NULL,'Bancontact',NULL,'ICTransactionStatus.ClearedStatus');
        INSERT INTO ICTransactionSplit (sqlID,ID,"transaction","index",amount,category) VALUES (1,'S1','T1',0,'-84.2','C4');
        -- salaire rapproché
        INSERT INTO ICTransaction VALUES (2,'T2','A1','2026-12-01',NULL,0,'Employeur',NULL,1,NULL,NULL,'Virement',NULL,'ICTransactionStatus.LockedStatus');
        INSERT INTO ICTransactionSplit (sqlID,ID,"transaction","index",amount,category) VALUES (2,'S2','T2',0,'2450','C3');
        -- opération ventilée non pointée
        INSERT INTO ICTransaction VALUES (3,'T3','A1','2026-12-05','2026-12-06',0,'Grand magasin','memo',1,NULL,NULL,NULL,'123','ICTransactionStatus.CreatedStatus');
        INSERT INTO ICTransactionSplit (sqlID,ID,"transaction","index",amount,category,comment) VALUES (3,'S3a','T3',0,'-60','C4','courses');
        INSERT INTO ICTransactionSplit (sqlID,ID,"transaction","index",amount,category) VALUES (4,'S3b','T3',1,'-36','C2');
        -- virement courant → épargne
        INSERT INTO ICTransaction VALUES (4,'T4','A1','2026-12-03',NULL,0,'Virement épargne',NULL,1,NULL,NULL,'Virement',NULL,'ICTransactionStatus.ClearedStatus');
        INSERT INTO ICTransactionSplit (sqlID,ID,"transaction","index",amount,linkedSplit) VALUES (5,'S4a','T4',0,'-500','S4b');
        INSERT INTO ICTransaction VALUES (5,'T5','A2','2026-12-03',NULL,0,'Virement épargne',NULL,1,NULL,NULL,'Virement',NULL,'ICTransactionStatus.ClearedStatus');
        INSERT INTO ICTransactionSplit (sqlID,ID,"transaction","index",amount,linkedSplit) VALUES (6,'S4b','T5',0,'500','S4a');
        -- prévue (future)
        INSERT INTO ICTransaction VALUES (6,'T6','A1','2027-01-10',NULL,0,'Assurance',NULL,1,NULL,NULL,'Domiciliation',NULL,'ICTransactionStatus.PlannedStatus');
        INSERT INTO ICTransactionSplit (sqlID,ID,"transaction","index",amount,category) VALUES (7,'S6','T6',0,'-120.5','C1');
        -- annulée : ignorée
        INSERT INTO ICTransaction VALUES (7,'T7','A1','2026-12-04',NULL,0,'Annulée',NULL,1,NULL,NULL,NULL,NULL,'ICTransactionStatus.CanceledStatus');
        INSERT INTO ICTransactionSplit (sqlID,ID,"transaction","index",amount) VALUES (8,'S7','T7',0,'-999');
        -- montant porté par l'opération, sans ventilation
        INSERT INTO ICTransaction VALUES (8,'T8','A2','2026-11-30',NULL,0,'Intérêts',NULL,0,'12.34',NULL,NULL,NULL,'ICTransactionStatus.ImportedStatus');
        """
        var err: UnsafeMutablePointer<CChar>?
        guard sqlite3_exec(db, sql, nil, nil, &err) == SQLITE_OK else {
            let msg = err.map { String(cString: $0) } ?? "?"
            sqlite3_free(err)
            throw NSError(domain: "fixture", code: 2, userInfo: [NSLocalizedDescriptionKey: msg])
        }
        return url
    }
}
```

- [ ] **Step 2 : tests** `Comptes95Tests/IComptaReaderTests.swift`

```swift
import XCTest
@testable import Comptes95

final class IComptaReaderTests: XCTestCase {
    func testReadsAllTables() throws {
        let url = try IComptaFixture.make()
        defer { try? FileManager.default.removeItem(at: url) }
        let data = try IComptaReader.read(url)
        XCTAssertEqual(data.groups.map(\.name), ["Banque fictive"])
        XCTAssertEqual(data.accounts.map(\.name), ["Courant fictif", "Épargne fictive", "Ancien compte"])
        XCTAssertEqual(data.accounts[0].type, "ICAccountType.CheckingAccount")
        XCTAssertEqual(data.accounts[0].parentID, "G1")
        XCTAssertEqual(data.accounts[0].warningBalance, "100")
        XCTAssertTrue(data.accounts[2].hidden)
        XCTAssertFalse(data.accounts[2].includedInTotal)
        XCTAssertEqual(data.categories.count, 4)
        XCTAssertEqual(data.transactions.count, 8)
        XCTAssertEqual(data.splits.count, 8)
        let t3 = try XCTUnwrap(data.transactions.first { $0.id == "T3" })
        XCTAssertEqual(t3.valueDate, "2026-12-06")
        XCTAssertEqual(t3.number, "123")
        XCTAssertEqual(t3.comment, "memo")
        let s4a = try XCTUnwrap(data.splits.first { $0.id == "S4a" })
        XCTAssertEqual(s4a.linkedSplitID, "S4b")
        XCTAssertNil(s4a.categoryID)
    }

    func testRejectsNonIComptaFile() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("vide-\(UUID().uuidString).cdb")
        try Data("pas une base".utf8).write(to: url)
        defer { try? FileManager.default.removeItem(at: url) }
        XCTAssertThrowsError(try IComptaReader.read(url))
    }
}
```

- [ ] **Step 3 : lancer** → échec.

- [ ] **Step 4 : implémentation** `Comptes95/Import/IComptaReader.swift`

```swift
import Foundation
import SQLite3

/// Lecture brute d'un fichier iCompta (SQLite), toujours depuis une copie temporaire, en lecture seule.
enum IComptaReader {
    struct GroupRow { var id: String; var name: String; var index: Int }
    struct AccountRow {
        var id: String; var name: String; var type: String?; var hidden: Bool; var parentID: String; var index: Int
        var comment: String?; var number: String?; var includedInTotal: Bool; var warningBalance: String?
    }
    struct CategoryRow { var id: String; var parentID: String; var index: Int; var name: String; var expense: Bool; var income: Bool }
    struct TransactionRow {
        var id: String; var accountID: String; var date: String; var valueDate: String?; var index: Int
        var name: String; var comment: String?; var amount: String?; var useSumOfSplits: Bool
        var type: String?; var number: String?; var status: String
    }
    struct SplitRow {
        var id: String; var transactionID: String; var index: Int; var amount: String?
        var comment: String?; var categoryID: String?; var linkedSplitID: String?
    }
    struct Data {
        var groups: [GroupRow]; var accounts: [AccountRow]; var categories: [CategoryRow]
        var transactions: [TransactionRow]; var splits: [SplitRow]
    }

    enum ReadError: Error, LocalizedError {
        case cannotOpen(String), notICompta, query(String)
        var errorDescription: String? {
            switch self {
            case .cannotOpen(let m): "Impossible d'ouvrir le fichier : \(m)"
            case .notICompta: "Ce fichier n'est pas un fichier iCompta."
            case .query(let m): "Lecture impossible : \(m)"
            }
        }
    }

    /// Copie le fichier dans un dossier temporaire, le lit, puis supprime la copie.
    static func read(_ source: URL) throws -> Data {
        let fm = FileManager.default
        let tmpDir = fm.temporaryDirectory.appendingPathComponent("icompta-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: tmpDir, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: tmpDir) }
        let copy = tmpDir.appendingPathComponent("copie.cdb")
        try fm.copyItem(at: source, to: copy)
        for ext in ["-wal", "-shm"] where fm.fileExists(atPath: source.path + ext) {
            try fm.copyItem(atPath: source.path + ext, toPath: copy.path + ext)
        }

        var db: OpaquePointer?
        guard sqlite3_open_v2(copy.path, &db, SQLITE_OPEN_READONLY, nil) == SQLITE_OK else {
            let msg = db.map { String(cString: sqlite3_errmsg($0)) } ?? "?"
            sqlite3_close(db)
            throw ReadError.cannotOpen(msg)
        }
        defer { sqlite3_close(db) }
        let tables = try rows(db, "SELECT name FROM sqlite_master WHERE type='table'") { text($0, 0) ?? "" }
        guard Set(tables).isSuperset(of: ["ICAccount", "ICCategory", "ICTransaction", "ICTransactionSplit"]) else {
            throw ReadError.notICompta
        }

        let groups = try rows(db, #"SELECT ID, name, "index" FROM ICAccount WHERE class='ICAccountsGroup' ORDER BY "index""#) {
            GroupRow(id: text($0, 0)!, name: text($0, 1) ?? "", index: int($0, 2))
        }
        let accounts = try rows(db, #"SELECT ID, name, type, hidden, parent, "index", comment, number, includedInTotal, warningBalance FROM ICAccount WHERE class='ICAccount' ORDER BY "index""#) {
            AccountRow(id: text($0, 0)!, name: text($0, 1) ?? "", type: text($0, 2), hidden: int($0, 3) != 0,
                       parentID: text($0, 4) ?? "", index: int($0, 5), comment: text($0, 6), number: text($0, 7),
                       includedInTotal: sqlite3_column_type($0, 8) == SQLITE_NULL ? true : int($0, 8) != 0,
                       warningBalance: text($0, 9))
        }
        let categories = try rows(db, #"SELECT ID, parent, "index", name, expense, income FROM ICCategory ORDER BY "index""#) {
            CategoryRow(id: text($0, 0)!, parentID: text($0, 1) ?? "", index: int($0, 2), name: text($0, 3) ?? "",
                        expense: int($0, 4) != 0, income: int($0, 5) != 0)
        }
        let transactions = try rows(db, #"SELECT ID, account, date, valueDate, "index", name, comment, amount, useSumOfSplits, type, number, status FROM ICTransaction"#) {
            TransactionRow(id: text($0, 0)!, accountID: text($0, 1) ?? "", date: text($0, 2) ?? "", valueDate: text($0, 3),
                           index: int($0, 4), name: text($0, 5) ?? "", comment: text($0, 6), amount: text($0, 7),
                           useSumOfSplits: int($0, 8) != 0, type: text($0, 9), number: text($0, 10), status: text($0, 11) ?? "")
        }
        let splits = try rows(db, #"SELECT ID, "transaction", "index", amount, comment, category, linkedSplit FROM ICTransactionSplit"#) {
            SplitRow(id: text($0, 0)!, transactionID: text($0, 1) ?? "", index: int($0, 2), amount: text($0, 3),
                     comment: text($0, 4), categoryID: text($0, 5), linkedSplitID: text($0, 6))
        }
        return Data(groups: groups, accounts: accounts, categories: categories, transactions: transactions, splits: splits)
    }

    // MARK: - SQLite

    private static func rows<T>(_ db: OpaquePointer?, _ sql: String, _ map: (OpaquePointer) -> T) throws -> [T] {
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK, let stmt else {
            throw ReadError.query(db.map { String(cString: sqlite3_errmsg($0)) } ?? "?")
        }
        defer { sqlite3_finalize(stmt) }
        var out: [T] = []
        while true {
            let rc = sqlite3_step(stmt)
            if rc == SQLITE_ROW { out.append(map(stmt)) } else if rc == SQLITE_DONE { break }
            else { throw ReadError.query(String(cString: sqlite3_errmsg(db))) }
        }
        return out
    }

    private static func text(_ stmt: OpaquePointer, _ i: Int32) -> String? {
        guard sqlite3_column_type(stmt, i) != SQLITE_NULL, let c = sqlite3_column_text(stmt, i) else { return nil }
        let s = String(cString: c)
        return s.isEmpty ? nil : s
    }

    private static func int(_ stmt: OpaquePointer, _ i: Int32) -> Int { Int(sqlite3_column_int64(stmt, i)) }
}
```

Note : `sqlite3_prepare_v2` sur un fichier qui n'est pas une base renvoie « file is not a database » :
le test `testRejectsNonIComptaFile` attend une erreur (peu importe laquelle).

- [ ] **Step 5 : lancer** la classe → PASS ; `scripts/test.sh` → `TESTS OK`.
- [ ] **Step 6 : commit** `git add -A && git commit -m "Lecture d'un fichier iCompta"`

---

### Task 16 : import iCompta et rapport de contrôle (`IComptaImporter`)

**Files:**
- Create: `Comptes95/Import/IComptaImporter.swift`
- Test: `Comptes95Tests/IComptaImporterTests.swift`

Règles de conversion :
- Groupes `ICAccountsGroup` → `AccountGroup` ; `ICPerson` ignoré.
- Type : `CheckingAccount`→checking, `SavingsAccount`→savings, `CreditCardAccount`→creditCard,
  `LoanAccount`→loan, `InvestmentAccount`→investment, autre→other. Solde initial 0.
- Statut : `ClearedStatus`→cleared, `LockedStatus`→reconciled, `CreatedStatus`/`ImportedStatus`→none,
  `PlannedStatus`→none avec `isPlanned = true`, `CanceledStatus`→**non importée** (comptée dans le rapport).
- Ventilations : celles de la table ; une opération sans ventilation reçoit une ventilation unique du
  montant de l'opération, sans catégorie.
- Virements : deux ventilations liées (`linkedSplit`) → les deux opérations partagent un `transferGroupID`.
- `name` → bénéficiaire, `comment` → mémo, `number` → numéro, `type` → moyen de paiement, `index` → ordre.
- Bénéficiaires : un `Payee` par nom distinct, avec le nombre d'utilisations et la catégorie de sa
  dernière opération à ventilation unique catégorisée.
- `sourceID` = ID iCompta partout.
- **Contrôle** : pour chaque compte, nombre d'opérations importées et somme des montants calculés à partir
  des lignes source, comparés à ceux relus dans le contexte après insertion ; tout écart → `rollback`,
  rien n'est enregistré. Le rapport donne aussi, par compte, le solde au jour de l'import (opérations
  datées jusqu'à aujourd'hui) pour comparaison visuelle avec iCompta.
- Base non vide : refus, sauf `replaceExisting` (tout est effacé avant l'import). Une sauvegarde est faite
  par l'appelant avant.

- [ ] **Step 1 : tests**

```swift
import SwiftData
import XCTest
@testable import Comptes95

@MainActor
final class IComptaImporterTests: XCTestCase {
    var container: ModelContainer!
    var ctx: ModelContext!
    var file: URL!

    override func setUp() async throws {
        container = try ModelContainer(for: Schema(SchemaModels.all),
                                       configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        ctx = ModelContext(container)
        file = try IComptaFixture.make()
    }

    override func tearDown() async throws { try? FileManager.default.removeItem(at: file) }

    func importNow(replace: Bool = false) throws -> IComptaImporter.Report {
        try IComptaImporter.run(source: file, context: ctx, replaceExisting: replace, today: Day.make(2026, 12, 6))
    }

    func testImportsEverything() throws {
        let report = try importNow()
        XCTAssertTrue(report.isConsistent)
        XCTAssertEqual(report.skippedCanceled, 1)
        let accounts = try ctx.fetch(FetchDescriptor<Account>(sortBy: [SortDescriptor(\.order)]))
        XCTAssertEqual(accounts.map(\.name), ["Courant fictif", "Épargne fictive", "Ancien compte"])
        XCTAssertEqual(accounts.map(\.kind), [.checking, .savings, .loan])
        XCTAssertEqual(accounts[0].group?.name, "Banque fictive")
        XCTAssertEqual(accounts[0].warningBalanceCents, 10000)
        XCTAssertEqual(accounts[0].number, "BE00 0000 0000 0000")
        XCTAssertTrue(accounts[2].hidden)
        XCTAssertEqual(try ctx.fetchCount(FetchDescriptor<Transaction>()), 7)
        let energy = try XCTUnwrap(try ctx.fetch(FetchDescriptor<Category>()).first { $0.name == "Énergie" })
        XCTAssertEqual(energy.path, "Maison › Énergie")
        XCTAssertEqual(try ctx.fetch(FetchDescriptor<Category>()).first { $0.name == "Revenus" }?.kind, .income)
    }

    func testAmountsStatusesAndSplits() throws {
        _ = try importNow()
        let all = try ctx.fetch(FetchDescriptor<Transaction>())
        func t(_ id: String) -> Transaction { all.first { $0.sourceID == id }! }
        XCTAssertEqual(t("T1").amountCents, -8420)
        XCTAssertEqual(t("T1").status, .cleared)
        XCTAssertEqual(t("T1").method, "Bancontact")
        XCTAssertEqual(t("T2").status, .reconciled)
        XCTAssertEqual(t("T3").amountCents, -9600)
        XCTAssertEqual(t("T3").orderedSplits.map(\.memo), ["courses", ""])
        XCTAssertEqual(t("T3").valueDate, Day.make(2026, 12, 6))
        XCTAssertEqual(t("T3").memo, "memo")
        XCTAssertTrue(t("T6").isPlanned)
        XCTAssertEqual(t("T8").amountCents, 1234)
        XCTAssertEqual(t("T8").splits.count, 1)
    }

    func testTransfersAreLinked() throws {
        _ = try importNow()
        let all = try ctx.fetch(FetchDescriptor<Transaction>())
        let a = all.first { $0.sourceID == "T4" }!, b = all.first { $0.sourceID == "T5" }!
        XCTAssertNotNil(a.transferGroupID)
        XCTAssertEqual(a.transferGroupID, b.transferGroupID)
        XCTAssertEqual(try TransactionStore.peer(of: a, context: ctx)?.sourceID, "T5")
    }

    func testReportBalances() throws {
        let report = try importNow()
        let courant = try XCTUnwrap(report.lines.first { $0.accountName == "Courant fictif" })
        // 2450 - 84,20 - 96 - 500 = 1769,80 au 06/12 ; la prévue de janvier (-120,50) est exclue du solde du jour
        XCTAssertEqual(courant.balanceTodayCents, 176980)
        XCTAssertEqual(courant.sourceCount, 5)
        XCTAssertEqual(courant.importedCount, 5)
        XCTAssertEqual(courant.sourceSumCents, courant.importedSumCents)
    }

    func testPayees() throws {
        _ = try importNow()
        let payees = try ctx.fetch(FetchDescriptor<Payee>())
        XCTAssertEqual(payees.first { $0.name == "Supermarché" }?.lastCategory?.name, "Alimentation")
        XCTAssertEqual(payees.first { $0.name == "Virement épargne" }?.useCount, 2)
    }

    func testRefusesNonEmptyBaseUnlessReplace() throws {
        _ = try importNow()
        XCTAssertThrowsError(try importNow()) { XCTAssertEqual($0 as? IComptaImporter.ImportError, .notEmpty) }
        let report = try importNow(replace: true)
        XCTAssertTrue(report.isConsistent)
        XCTAssertEqual(try ctx.fetchCount(FetchDescriptor<Account>()), 3)
        XCTAssertEqual(try ctx.fetchCount(FetchDescriptor<Transaction>()), 7)
    }

    func testInconsistencyRollsBack() throws {
        IComptaImporter.testHookCorruptFirstAmount = true
        defer { IComptaImporter.testHookCorruptFirstAmount = false }
        XCTAssertThrowsError(try importNow()) {
            guard case .inconsistent(let report)? = $0 as? IComptaImporter.ImportError else { return XCTFail("\($0)") }
            XCTAssertFalse(report.isConsistent)
        }
        XCTAssertEqual(try ctx.fetchCount(FetchDescriptor<Account>()), 0)
        XCTAssertEqual(try ctx.fetchCount(FetchDescriptor<Transaction>()), 0)
    }
}
```

- [ ] **Step 2 : lancer** → échec.

- [ ] **Step 3 : implémentation** `Comptes95/Import/IComptaImporter.swift`

```swift
import Foundation
import SwiftData

@MainActor
enum IComptaImporter {
    struct Line: Identifiable, Equatable {
        var id: String { sourceAccountID }
        var sourceAccountID: String
        var accountName: String
        var sourceCount: Int
        var importedCount: Int
        var sourceSumCents: Int
        var importedSumCents: Int
        var balanceTodayCents: Int
        var isConsistent: Bool { sourceCount == importedCount && sourceSumCents == importedSumCents }
    }

    struct Report: Equatable {
        var lines: [Line]
        var skippedCanceled: Int
        var categories: Int
        var payees: Int
        var isConsistent: Bool { lines.allSatisfy(\.isConsistent) }
    }

    enum ImportError: Error, Equatable, LocalizedError {
        case notEmpty
        case inconsistent(Report)
        var errorDescription: String? {
            switch self {
            case .notEmpty: "La base contient déjà des comptes. Choisissez « Tout remplacer » pour réimporter."
            case .inconsistent: "Le contrôle a trouvé des écarts : rien n'a été importé."
            }
        }
    }

    /// Tests uniquement : fausse le premier montant pour vérifier l'annulation.
    static var testHookCorruptFirstAmount = false

    static func run(source: URL, context: ModelContext, replaceExisting: Bool, today: Date = Date()) throws -> Report {
        let data = try IComptaReader.read(source)
        let hasAccounts = try context.fetchCount(FetchDescriptor<Account>()) > 0
        if hasAccounts && !replaceExisting { throw ImportError.notEmpty }
        context.autosaveEnabled = false
        do {
            if replaceExisting { try deleteAll(context) }
            let report = try insert(data, into: context, today: today)
            guard report.isConsistent else {
                context.rollback()
                throw ImportError.inconsistent(report)
            }
            try context.save()
            return report
        } catch {
            context.rollback()
            throw error
        }
    }

    // MARK: - Conversion

    static func kind(_ type: String?) -> AccountKind {
        switch type {
        case "ICAccountType.CheckingAccount": .checking
        case "ICAccountType.SavingsAccount": .savings
        case "ICAccountType.CreditCardAccount": .creditCard
        case "ICAccountType.LoanAccount": .loan
        case "ICAccountType.InvestmentAccount": .investment
        default: .other
        }
    }

    /// nil = opération annulée (non importée).
    static func status(_ raw: String) -> (TransactionStatus, planned: Bool)? {
        switch raw {
        case "ICTransactionStatus.ClearedStatus": (.cleared, false)
        case "ICTransactionStatus.LockedStatus": (.reconciled, false)
        case "ICTransactionStatus.PlannedStatus": (.none, true)
        case "ICTransactionStatus.CanceledStatus": nil
        default: (.none, false)
        }
    }

    private static func deleteAll(_ context: ModelContext) throws {
        try context.delete(model: Split.self)
        try context.delete(model: Transaction.self)
        try context.delete(model: Payee.self)
        try context.delete(model: Account.self)
        try context.delete(model: AccountGroup.self)
        try context.delete(model: Category.self)
    }

    private static func insert(_ data: IComptaReader.Data, into context: ModelContext, today: Date) throws -> Report {
        // Groupes et comptes
        var groups: [String: AccountGroup] = [:]
        for g in data.groups {
            let group = AccountGroup(name: g.name, order: g.index)
            group.sourceID = g.id
            context.insert(group)
            groups[g.id] = group
        }
        var accounts: [String: Account] = [:]
        for (i, a) in data.accounts.enumerated() {
            let account = Account(name: a.name, kind: kind(a.type), group: groups[a.parentID], order: i)
            account.hidden = a.hidden
            account.includedInTotal = a.includedInTotal
            account.comment = a.comment ?? ""
            account.number = a.number ?? ""
            if let w = Money.cents(decimalString: a.warningBalance), w != 0 { account.warningBalanceCents = w }
            account.sourceID = a.id
            context.insert(account)
            accounts[a.id] = account
        }

        // Catégories (deux passes : création puis parents)
        var categories: [String: Category] = [:]
        for c in data.categories {
            let cat = Category(name: c.name, kind: (c.income && !c.expense) ? .income : .expense)
            cat.order = c.index
            cat.sourceID = c.id
            context.insert(cat)
            categories[c.id] = cat
        }
        for c in data.categories { categories[c.id]?.parent = categories[c.parentID] }

        // Opérations et ventilations
        let splitsByTx = Dictionary(grouping: data.splits, by: \.transactionID)
        var txBySplitID: [String: Transaction] = [:]
        var skipped = 0
        var sourceStats: [String: (count: Int, sum: Int)] = [:]
        var corruptNext = testHookCorruptFirstAmount
        for row in data.transactions {
            guard let account = accounts[row.accountID], let date = Day.parseISO(row.date) else { continue }
            guard let (st, planned) = status(row.status) else { skipped += 1; continue }
            let t = Transaction(account: account, date: date, payee: row.name)
            context.insert(t)
            t.valueDate = row.valueDate.flatMap(Day.parseISO)
            t.memo = row.comment ?? ""
            t.number = row.number ?? ""
            t.method = row.type ?? ""
            t.sortIndex = row.index
            t.status = st
            t.isPlanned = planned
            t.sourceID = row.id
            let rows = (splitsByTx[row.id] ?? []).sorted { $0.index < $1.index }
            var parts: [(Int, Category?, String)] = rows.map {
                (Money.cents(decimalString: $0.amount) ?? 0, $0.categoryID.flatMap { categories[$0] }, $0.comment ?? "")
            }
            if parts.isEmpty { parts = [(Money.cents(decimalString: row.amount) ?? 0, nil, "")] }
            let sourceSum = parts.reduce(0) { $0 + $1.0 }
            if corruptNext { parts[0].0 += 1; corruptNext = false }
            t.setSplits(parts)
            for s in rows { txBySplitID[s.id] = t }
            sourceStats[row.accountID, default: (0, 0)].count += 1
            sourceStats[row.accountID, default: (0, 0)].sum += sourceSum
        }

        // Virements
        for s in data.splits {
            guard let linked = s.linkedSplitID, let a = txBySplitID[s.id], let b = txBySplitID[linked],
                  a.persistentModelID != b.persistentModelID else { continue }
            let group = a.transferGroupID ?? b.transferGroupID ?? UUID()
            a.transferGroupID = group
            b.transferGroupID = group
        }

        // Bénéficiaires
        let allTx = accounts.values.flatMap(\.transactions).sorted { ($0.date, $0.sortIndex) < ($1.date, $1.sortIndex) }
        var payees: [String: Payee] = [:]
        for t in allTx where !t.payee.isEmpty {
            let key = CategoryPath.key(t.payee)
            let p = payees[key] ?? { let n = Payee(name: t.payee); context.insert(n); payees[key] = n; return n }()
            p.useCount += 1
            if t.splits.count == 1, let c = t.splits.first?.category { p.lastCategory = c }
        }

        // Contrôle : relecture depuis le contexte
        let limit = Day.normalize(today)
        let lines: [Line] = data.accounts.compactMap { a in
            guard let account = accounts[a.id] else { return nil }
            let txs = account.transactions
            let imported = txs.reduce(0) { $0 + $1.splits.reduce(0) { $0 + $1.amountCents } }
            let todayBalance = account.openingBalanceCents + txs.filter { $0.date <= limit }.reduce(0) { $0 + $1.amountCents }
            let src = sourceStats[a.id] ?? (0, 0)
            return Line(sourceAccountID: a.id, accountName: a.name, sourceCount: src.count, importedCount: txs.count,
                        sourceSumCents: src.sum, importedSumCents: imported, balanceTodayCents: todayBalance)
        }
        return Report(lines: lines, skippedCanceled: skipped, categories: categories.count, payees: payees.count)
    }
}
```

Note : `context.rollback()` doit annuler les insertions non enregistrées ; si le test
`testInconsistencyRollsBack` montre des objets restants, insérer dans un `ModelContext(container)` dédié
(créé par `run`) au lieu du contexte reçu, et ne l'enregistrer que si le contrôle passe. Si
`account.transactions` n'est pas rempli tant que le contexte n'est pas enregistré, calculer le contrôle
avec `context.fetch(FetchDescriptor<Transaction>())` groupé par `account?.sourceID`.

- [ ] **Step 4 : lancer** la classe → PASS ; `scripts/test.sh` → `TESTS OK`.
- [ ] **Step 5 : commit** `git add -A && git commit -m "Import iCompta avec rapport de contrôle"`

---

### Task 17 : écran Importer (iCompta)

**Files:**
- Modify: `Comptes95/Views/Import/ImportView.swift` (remplace le provisoire)

- [ ] **Step 1 : implémentation**

```swift
import SwiftData
import SwiftUI

struct ImportView: View {
    var storeURL: URL
    @Environment(\.modelContext) private var context
    @Query private var accounts: [Account]
    @State private var source = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent("Library/Mobile Documents/com~apple~CloudDocs/Documents/COMPTES/2023.cdb")
    @State private var report: IComptaImporter.Report?
    @State private var error: String?
    @State private var running = false
    @State private var confirmReplace = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Reprendre les données d'iCompta").font(Win95.fontBold)
            Text("Le fichier est copié puis lu ; l'original n'est jamais modifié. Une sauvegarde de la base est faite avant l'import.")
            HStack {
                Text("Fichier :")
                Text(source.path).lineLimit(1).truncationMode(.middle)
                    .padding(.horizontal, 4).padding(.vertical, 2).background(Color.white).win95Bevel(.sunken)
                Button("Choisir…", action: choose).buttonStyle(Win95ButtonStyle())
            }
            HStack {
                Button(running ? "Import en cours…" : "Importer") { start(replace: false) }
                    .buttonStyle(Win95ButtonStyle()).disabled(running || !accounts.isEmpty)
                if !accounts.isEmpty {
                    Button("Tout remplacer…") { confirmReplace = true }.buttonStyle(Win95ButtonStyle()).disabled(running)
                    Text("La base contient déjà \(accounts.count) compte(s).").foregroundStyle(Win95.darkShadow)
                }
            }
            if let error { Text(error).foregroundStyle(Win95.debit) }
            if let report { ReportTable(report: report) }
            Spacer()
        }
        .font(Win95.font)
        .padding(12)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .confirmationDialog("Effacer toutes les données de Comptes 95 et réimporter iCompta ?", isPresented: $confirmReplace) {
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
        running = true
        error = nil
        report = nil
        defer { running = false }
        do {
            try? context.save()
            try Backup.run(storeURL: storeURL, reason: "avant-import-icompta")
            report = try IComptaImporter.run(source: source, context: context, replaceExisting: replace)
        } catch IComptaImporter.ImportError.inconsistent(let r) {
            report = r
            error = IComptaImporter.ImportError.inconsistent(r).localizedDescription
        } catch {
            self.error = error.localizedDescription
        }
    }
}

private struct ReportTable: View {
    var report: IComptaImporter.Report

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(report.isConsistent ? "Contrôle réussi — comparez les soldes avec ceux d'iCompta."
                                     : "Écarts trouvés — rien n'a été importé.")
                .font(Win95.fontBold).foregroundStyle(report.isConsistent ? Win95.credit : Win95.debit)
            Text("\(report.categories) catégories, \(report.payees) bénéficiaires, \(report.skippedCanceled) opération(s) annulée(s) ignorée(s).")
            Win95Panel(style: .sunken) {
                ScrollView {
                    VStack(spacing: 0) {
                        HStack {
                            Text("Compte").frame(maxWidth: .infinity, alignment: .leading)
                            Text("Opérations").frame(width: 120, alignment: .trailing)
                            Text("Solde du jour").frame(width: 130, alignment: .trailing)
                            Text("État").frame(width: 60)
                        }.font(Win95.fontBold).padding(4).background(Win95.face)
                        ForEach(Array(report.lines.enumerated()), id: \.element.id) { i, l in
                            HStack {
                                Text(l.accountName).frame(maxWidth: .infinity, alignment: .leading)
                                Text("\(l.importedCount) / \(l.sourceCount)").frame(width: 120, alignment: .trailing)
                                Text(Money.format(l.balanceTodayCents, currency: true)).frame(width: 130, alignment: .trailing)
                                Text(l.isConsistent ? "OK" : "ÉCART").foregroundStyle(l.isConsistent ? Win95.credit : Win95.debit).frame(width: 60)
                            }
                            .monospacedDigit().padding(.horizontal, 4).padding(.vertical, 2)
                            .background(i % 2 == 0 ? Win95.ledgerAlt : .white)
                        }
                    }
                }
            }
            .frame(maxHeight: 420)
        }
        .font(Win95.font)
    }
}
```

- [ ] **Step 2 : lancer** `scripts/test.sh` → `TESTS OK` ; `scripts/build.sh` → `BUILD OK`.
- [ ] **Step 3 : commit** `git add -A && git commit -m "Écran d'import iCompta"`

---

### Task 18 : essai réel sur une copie (contrôleur, sans interface)

Fait par le contrôleur ou un agent ; **aucune donnée réelle** dans les messages ni dans le dépôt.

- [ ] **Step 1 :** test temporaire `Comptes95Tests/ZZRealImportTrial.swift` (jamais committé) qui lit
  `ProcessInfo.processInfo.environment["TRIAL_FILE"]`, importe dans un conteneur en mémoire et imprime
  une seule ligne : `TRIAL accounts=N consistent=true/false tx=N skipped=N categories=N payees=N
  inconsistentAccounts=N duration=Xs`, puis mesure le temps de calcul de `Ledger.runningBalances` sur le
  plus gros compte (`TRIAL biggestAccountTx=N ledgerMs=N`).
- [ ] **Step 2 :** lancer avec `xcodebuild test` (mêmes options que `scripts/test.sh`, sans `-quiet`,
  `-only-testing:Comptes95Tests/ZZRealImportTrial`, variable `TEST_RUNNER_TRIAL_FILE=<copie de 2023.cdb
  dans le dossier de travail temporaire>`). Relever les lignes `TRIAL`.
- [ ] **Step 3 :** supprimer le test temporaire et la copie ; `git status --short` vide.
- [ ] **Step 4 :** en cas d'écart ou d'erreur : décrire le cas de manière générique (sans données) et
  corriger par TDD avec une donnée fictive reproduisant la structure.

---

### Task 19 : documentation, dépôt privé, première version

**Files:**
- Create: `README.md`, `CHANGELOG.md`, `docs/GUIDE-UTILISATEUR.md`, `docs/ARCHITECTURE.md`

- [ ] **Step 1 :** `README.md` (présentation, installation, emplacement des données, scripts),
  `CHANGELOG.md` (« 1.0 — décembre 2026 : registre au style Windows 95, comptes, ventilations, virements,
  pointage, rapprochement, sauvegardes, reprise d'iCompta avec contrôle »), guide utilisateur (premier
  lancement, import iCompta, saisie, raccourcis : Tab, Entrée, double-clic, clic sur R, rapprochement,
  sauvegardes et restauration manuelle), architecture (fichiers et choix : centimes entiers, logique pure,
  conversion iCompta).
- [ ] **Step 2 :** `scripts/test.sh` → `TESTS OK` ; `git grep -n -iE "2023\.cdb" -- ':!docs' ':!Comptes95/Views/Import'`
  ne renvoie rien d'autre que le chemin par défaut documenté.
- [ ] **Step 3 :** commit `git add -A && git commit -m "Documentation de Comptes 95 1.0"`.
- [ ] **Step 4 (avec l'accord de l'utilisateur) :** `gh repo create glecomte62/Comptes95 --private --source . --push`,
  `scripts/make-dmg.sh`, `scripts/install.sh`, tag `v1.0`.

---

## Revue du plan (contrôleur)

- Couverture de la spécification, étapes 1–2 : modèles (comptes, groupes, opérations, ventilations,
  catégories, bénéficiaires) T3 ; registre, saisie, complétion, ventilation, pointage, rapprochement,
  barre d'état T7–T8, T12–T14 ; comptes T14 ; composants Windows 95 T10 ; accueil (soldes) T11 ;
  sauvegardes T9 ; import iCompta + contrôle T15–T17 ; essai réel T18.
- Reportés aux plans suivants (conformément à l'ordre de construction) : échéances, budgets, règles,
  profils d'import, charges fixes, rapports, synchronisation bancaire, et sur l'accueil les échéances et
  charges du mois. Les tables iCompta correspondantes (`ICScheduledTransaction`, `ICBudget*`, `LARule`,
  `ICImportPlugin`) seront lues par des extensions de `IComptaReader` dans ces plans, avec une commande
  « Compléter depuis iCompta » qui n'ajoute que ces éléments.
