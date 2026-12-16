# Mac Money — plan 10 : module Budget — plan de réalisation

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** écran Budget à enveloppes mensuelles (dépenses variables), propositions sur 6 mois, mise de côté du reste
net en fin de mois par un virement créé en un clic, carte « Budget du mois » à l'Accueil.

**Architecture:** trois modèles SwiftData (`BudgetEnvelope`, `BudgetSetup`, `BudgetMonth`) ; calculs purs dans
`Logic/Budget.swift` à partir des `ReportEntry` des rapports ; pont SwiftData dans `Services/BudgetSource.swift`,
écritures dans `Services/BudgetStore.swift` ; vues dans `Views/Budget/`. Résultats gardés dans `DataCache`.

**Tech Stack:** Swift 5, SwiftUI, SwiftData, XCTest, macOS 27 ; projet généré par XcodeGen.

Spec : `docs/superpowers/specs/2026-12-16-macmoney-budget-design.md`.

## Règles du projet (à respecter dans chaque tâche)

- Dossier du projet : `~/Library/Mobile Documents/com~apple~CloudDocs/Documents/XCODE/COMPTES95` (iCloud Drive).
  Des doublons « X 2.swift » peuvent apparaître : `git status` avant chaque commit, les comparer (`cmp`) et les
  écarter s'ils sont identiques.
- Tests : `scripts/test.sh` (tout) ou `scripts/test.sh -only-testing:MacMoneyTests/<Classe>` (une classe).
  Sortie attendue en cas de succès : dernière ligne `TESTS OK`. Le lanceur s'est déjà bloqué une fois sans raison :
  relancer avant de conclure.
- Nouveaux fichiers Swift : XcodeGen les prend automatiquement (le script relance `xcodegen generate`).
- **Données fictives uniquement** dans les tests et aperçus ; jamais les vraies données dans le dépôt.
- Textes en français, commentaires en français, style des fichiers voisins.
- Commits : message en français, terminé par `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>`.

## Fichiers

| Fichier | Rôle |
|---|---|
| `MacMoney/Models/Models.swift` (modifié) | `BudgetEnvelope`, `BudgetSetup`, `BudgetMonth` ; ajout à `SchemaModels.all` |
| `MacMoney/Logic/Budget.swift` (créé) | calculs purs : rattachement, dépensé, reste, rythme, niveaux, propositions |
| `MacMoney/Services/BudgetSource.swift` (créé) | SwiftData → `Budget` : enveloppes, entrées, mois, propositions |
| `MacMoney/Services/BudgetStore.swift` (créé) | enveloppes, réglages, mise de côté, statut du mois |
| `MacMoney/Views/Budget/BudgetView.swift` (créé) | écran Budget |
| `MacMoney/Views/Budget/EnvelopesEditorSheet.swift` (créé) | feuille « Modifier les enveloppes… » (+ propositions, réglages) |
| `MacMoney/Views/Budget/SaveAsideSheet.swift` (créé) | feuille « Mettre de côté » |
| `MacMoney/Views/Budget/BudgetHomeCard.swift` (créé) | carte de l'Accueil |
| `MacMoney/Views/MainWindow.swift` (modifié) | Budget disponible, routage |
| `MacMoney/Views/Home/HomeView.swift` (modifié) | carte Budget |
| `MacMoneyTests/BudgetModelsTests.swift`, `BudgetTests.swift`, `BudgetSuggestionsTests.swift`, `BudgetSourceTests.swift`, `BudgetStoreTests.swift`, `BudgetPreviewExportTests.swift` (créés) | tests |
| `MacMoneyTests/ScreenSmokeTests.swift` (modifié) | rendu des écrans Budget |
| `project.yml`, `CHANGELOG.md` (modifiés) | version 2.35 |

---

### Task 1 : modèles du budget

**Files:**
- Modify: `MacMoney/Models/Models.swift` (avant `enum SchemaModels`, et la liste `SchemaModels.all`)
- Test: `MacMoneyTests/BudgetModelsTests.swift`

- [ ] **Step 1 : test qui échoue**

```swift
import SwiftData
import XCTest
@testable import MacMoney

@MainActor
final class BudgetModelsTests: XCTestCase {
    func testBudgetModelsPersistAndCategoryDeletionNullifies() throws {
        let container = try ModelContainer(for: Schema(SchemaModels.all), configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        let ctx = container.mainContext
        let food = MacMoney.Category(name: "Courses fictives"); ctx.insert(food)
        let e = BudgetEnvelope(category: food, monthlyCents: 45_000, order: 0); ctx.insert(e)
        let s = BudgetSetup(startYear: 2026, startMonth: 12); ctx.insert(s)
        s.savingsAccountKey = "livret-fictif"
        let m = BudgetMonth(year: 2026, month: 11); ctx.insert(m)
        m.savedCents = 8_420
        try ctx.save()
        XCTAssertEqual(try ctx.fetch(FetchDescriptor<BudgetEnvelope>()).first?.category?.name, "Courses fictives")
        XCTAssertEqual(try ctx.fetch(FetchDescriptor<BudgetSetup>()).first?.savingsAccountKey, "livret-fictif")
        XCTAssertEqual(try ctx.fetch(FetchDescriptor<BudgetMonth>()).first?.savedCents, 8_420)
        ctx.delete(food)
        try ctx.save()
        let left = try ctx.fetch(FetchDescriptor<BudgetEnvelope>())
        XCTAssertEqual(left.count, 1)
        XCTAssertNil(left.first?.category)
    }
}
```

- [ ] **Step 2 : vérifier l'échec**

Run: `scripts/test.sh -only-testing:MacMoneyTests/BudgetModelsTests`
Expected: échec de compilation, « cannot find 'BudgetEnvelope' in scope ».

- [ ] **Step 3 : modèles**

Dans `Models.swift`, juste avant `enum SchemaModels {` :

```swift
/// Enveloppe du budget : plafond mensuel des dépenses d'une catégorie (et de ses sous-catégories).
/// Catégorie supprimée : `category` devient nil, l'enveloppe est ignorée puis supprimée (`BudgetStore.purgeOrphans`).
@Model final class BudgetEnvelope {
    var uid: UUID = UUID()
    var category: Category?
    /// Plafond mensuel, positif.
    var monthlyCents: Int = 0
    var order: Int = 0

    init(category: Category?, monthlyCents: Int, order: Int) {
        self.category = category
        self.monthlyCents = monthlyCents
        self.order = order
    }
}

/// Réglages du budget (une seule ligne) : comptes de la mise de côté et mois de début.
@Model final class BudgetSetup {
    /// `Account.key` du compte qui paie la mise de côté.
    var fromAccountKey: String?
    /// `Account.key` du livret qui la reçoit.
    var savingsAccountKey: String?
    var startYear: Int = 2026
    var startMonth: Int = 1

    init(startYear: Int, startMonth: Int) {
        self.startYear = startYear
        self.startMonth = startMonth
    }
}

/// Mise de côté d'un mois terminé : virement créé, ou mois passé (« Pas ce mois-ci »).
@Model final class BudgetMonth {
    var year: Int = 2026
    var month: Int = 1
    var transactionUID: UUID?
    var savedCents: Int = 0
    var skipped: Bool = false

    init(year: Int, month: Int) {
        self.year = year
        self.month = month
    }
}
```

Puis, dans `SchemaModels.all`, ajouter à la fin de la liste : `BudgetEnvelope.self, BudgetSetup.self, BudgetMonth.self,`.

- [ ] **Step 4 : vérifier le succès**

Run: `scripts/test.sh -only-testing:MacMoneyTests/BudgetModelsTests`
Expected: `TESTS OK`.

- [ ] **Step 5 : commit**

```bash
git add MacMoney/Models/Models.swift MacMoneyTests/BudgetModelsTests.swift
git commit -m "Budget : modèles enveloppe, réglages et mise de côté du mois

Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>"
```

---

### Task 2 : calculs du mois (logique pure)

**Files:**
- Create: `MacMoney/Logic/Budget.swift`
- Test: `MacMoneyTests/BudgetTests.swift`

- [ ] **Step 1 : tests qui échouent**

```swift
import XCTest
@testable import MacMoney

final class BudgetTests: XCTestCase {
    let dec = ReportMonth(year: 2026, month: 12)

    func entry(_ day: Int, _ cents: Int, _ path: [String], month: Int = 12) -> ReportEntry {
        ReportEntry(date: Day.make(2026, month, day), amountCents: cents, kind: cents < 0 ? .expense : .income,
                    root: path[0], sub: nil, payee: "Fictif", account: "Courant fictif", path: path)
    }

    func testMostPreciseEnvelopeWinsAndAccentsIgnored() {
        let envs = [Budget.Envelope(id: "a", path: ["Reste à vivre"], capCents: 50_000),
                    Budget.Envelope(id: "b", path: ["Reste à vivre", "Courses"], capCents: 40_000)]
        XCTAssertEqual(Budget.envelope(for: ["RESTE A VIVRE", "courses", "Épicerie"], among: envs)?.id, "b")
        XCTAssertEqual(Budget.envelope(for: ["Reste à vivre", "Horeca"], among: envs)?.id, "a")
        XCTAssertNil(Budget.envelope(for: ["Voiture"], among: envs))
    }

    func testMonthSpentNetOfRefundsBoundedAndRemainingIsNet() {
        let envs = [Budget.Envelope(id: "c", path: ["Courses"], capCents: 30_000),
                    Budget.Envelope(id: "h", path: ["Horeca"], capCents: 10_000),
                    Budget.Envelope(id: "v", path: ["Voiture"], capCents: 5_000)]
        let entries = [entry(2, -25_000, ["Courses"]), entry(5, -8_000, ["Courses", "Marché"]),
                       entry(6, 3_000, ["Courses"]),            // remboursement : réduit le dépensé
                       entry(7, -5_000, ["Horeca"]),
                       entry(8, 2_000, ["Voiture"]),            // seulement une entrée d'argent : 0, pas négatif
                       entry(30, -9_999, ["Courses"], month: 11), // autre mois : ignoré
                       entry(9, -4_000, ["Loisirs"])]           // sans enveloppe : ignoré
        let m = Budget.month(envs, entries: entries, month: dec)
        XCTAssertEqual(m.lines.map(\.spentCents), [30_000, 5_000, 0])
        XCTAssertEqual(m.capCents, 45_000)
        XCTAssertEqual(m.spentCents, 35_000)
        XCTAssertEqual(m.remainingCents, 10_000)
        XCTAssertEqual(Budget.toSave(m), 10_000)
    }

    func testOverspentMonthSavesNothing() {
        let envs = [Budget.Envelope(id: "c", path: ["Courses"], capCents: 10_000),
                    Budget.Envelope(id: "h", path: ["Horeca"], capCents: 5_000)]
        let m = Budget.month(envs, entries: [entry(2, -13_000, ["Courses"]), entry(3, -3_000, ["Horeca"])], month: dec)
        XCTAssertEqual(m.remainingCents, -1_000)
        XCTAssertEqual(Budget.toSave(m), 0)
    }

    func testLevels() {
        XCTAssertEqual(Budget.level(spentCents: 7_900, capCents: 10_000), .ok)
        XCTAssertEqual(Budget.level(spentCents: 8_000, capCents: 10_000), .warning)
        XCTAssertEqual(Budget.level(spentCents: 10_000, capCents: 10_000), .warning)
        XCTAssertEqual(Budget.level(spentCents: 10_001, capCents: 10_000), .over)
        XCTAssertEqual(Budget.level(spentCents: 0, capCents: 0), .ok)
        XCTAssertEqual(Budget.level(spentCents: 1, capCents: 0), .over)
    }

    func testPaceAndPerDay() {
        // 31 jours en décembre ; le 10 : 10/31 du plafond, 22 jours restants (aujourd'hui compris).
        XCTAssertEqual(Budget.paceCents(capCents: 31_000, month: dec, today: Day.make(2026, 12, 10)), 10_000)
        XCTAssertNil(Budget.paceCents(capCents: 31_000, month: dec, today: Day.make(2027, 1, 2)))
        XCTAssertEqual(Budget.perDayCents(remainingCents: 22_000, month: dec, today: Day.make(2026, 12, 10)), 1_000)
        XCTAssertNil(Budget.perDayCents(remainingCents: -5, month: dec, today: Day.make(2026, 12, 10)))
        XCTAssertNil(Budget.perDayCents(remainingCents: 22_000, month: dec, today: Day.make(2026, 11, 30)))
    }
}
```

- [ ] **Step 2 : vérifier l'échec**

Run: `scripts/test.sh -only-testing:MacMoneyTests/BudgetTests`
Expected: échec de compilation, « cannot find 'Budget' in scope ».

- [ ] **Step 3 : implémentation**

`MacMoney/Logic/Budget.swift` :

```swift
import Foundation

/// Calculs du budget à enveloppes, sans SwiftData : rattachement des opérations aux enveloppes, dépensé, reste,
/// rythme du mois et propositions (voir la spec du plan 10).
enum Budget {
    /// Enveloppe vue par les calculs : chemin de sa catégorie (principale d'abord) et plafond mensuel.
    struct Envelope: Equatable {
        var id: String
        var path: [String]
        var capCents: Int
    }

    enum Level: Equatable { case ok, warning, over }

    struct Line: Equatable, Identifiable {
        var id: String
        var path: [String]
        var capCents: Int
        /// Sorties − entrées d'argent du mois, borné à 0.
        var spentCents: Int
        var remainingCents: Int { capCents - spentCents }
        var level: Level { Budget.level(spentCents: spentCents, capCents: capCents) }
        /// Part du plafond dépensée (peut dépasser 1).
        var ratio: Double { capCents > 0 ? Double(spentCents) / Double(capCents) : (spentCents > 0 ? 2 : 0) }
    }

    struct Month: Equatable {
        var month: ReportMonth
        var lines: [Line]
        var capCents: Int { lines.reduce(0) { $0 + $1.capCents } }
        var spentCents: Int { lines.reduce(0) { $0 + $1.spentCents } }
        /// Net : les dépassements mangent les restes.
        var remainingCents: Int { capCents - spentCents }
    }

    /// Chemin comparé sans casse ni accents.
    static func key(_ path: [String]) -> [String] { path.map(CategoryPath.key) }

    /// Enveloppe la plus précise dont le chemin commence le chemin donné ; nil si aucune.
    static func envelope(for path: [String], among envelopes: [Envelope]) -> Envelope? {
        let k = key(path)
        return envelopes
            .filter { e in let ek = key(e.path); ek.count <= k.count && Array(k.prefix(ek.count)) == ek }
            .max { $0.path.count < $1.path.count }
    }

    /// Lignes du mois dans l'ordre des enveloppes.
    static func month(_ envelopes: [Envelope], entries: [ReportEntry], month: ReportMonth) -> Month {
        var net: [String: Int] = [:]
        for e in entries where e.date >= month.start && e.date < month.end {
            guard let env = envelope(for: e.fullPath, among: envelopes) else { continue }
            net[env.id, default: 0] += e.amountCents
        }
        let lines = envelopes.map { env in
            Line(id: env.id, path: env.path, capCents: env.capCents, spentCents: max(0, -(net[env.id] ?? 0)))
        }
        return Month(month: month, lines: lines)
    }

    /// Vert sous 80 %, orange jusqu'à 100 % compris, rouge au-delà.
    static func level(spentCents: Int, capCents: Int) -> Level {
        guard capCents > 0 else { return spentCents > 0 ? .over : .ok }
        if spentCents > capCents { return .over }
        return spentCents * 10 >= capCents * 8 ? .warning : .ok
    }

    /// Montant « normal » dépensé à ce jour (plafond au prorata des jours écoulés) ; nil hors du mois.
    static func paceCents(capCents: Int, month: ReportMonth, today: Date) -> Int? {
        guard let (day, days) = position(month, today) else { return nil }
        return capCents * day / days
    }

    /// Reste à dépenser par jour jusqu'à la fin du mois (aujourd'hui compris) ; nil hors du mois ou sans reste.
    static func perDayCents(remainingCents: Int, month: ReportMonth, today: Date) -> Int? {
        guard remainingCents > 0, let (day, days) = position(month, today) else { return nil }
        return remainingCents / (days - day + 1)
    }

    /// Montant à mettre de côté pour un mois terminé : le reste net s'il est positif.
    static func toSave(_ m: Month) -> Int { max(0, m.remainingCents) }

    /// (jour du mois, nombre de jours) si `today` est dans le mois.
    private static func position(_ month: ReportMonth, _ today: Date) -> (Int, Int)? {
        let d = Day.normalize(today)
        guard d >= month.start, d < month.end else { return nil }
        let days = Day.calendar.range(of: .day, in: .month, for: month.start)?.count ?? 30
        let day = Day.calendar.component(.day, from: d)
        return (day, days)
    }
}
```

- [ ] **Step 4 : vérifier le succès**

Run: `scripts/test.sh -only-testing:MacMoneyTests/BudgetTests`
Expected: `TESTS OK`.

- [ ] **Step 5 : commit**

```bash
git add MacMoney/Logic/Budget.swift MacMoneyTests/BudgetTests.swift
git commit -m "Budget : calculs du mois (enveloppe la plus précise, dépensé net, reste net, rythme)

Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>"
```

---

### Task 3 : propositions sur 6 mois (logique pure)

**Files:**
- Modify: `MacMoney/Logic/Budget.swift` (ajout en fin d'enum)
- Test: `MacMoneyTests/BudgetSuggestionsTests.swift`

- [ ] **Step 1 : tests qui échouent**

```swift
import XCTest
@testable import MacMoney

final class BudgetSuggestionsTests: XCTestCase {
    let current = ReportMonth(year: 2026, month: 12)

    func entry(_ month: Int, _ cents: Int, _ path: [String], kind: CategoryKind = .expense) -> ReportEntry {
        ReportEntry(date: Day.make(2026, month, 10), amountCents: cents, kind: kind, root: path[0], sub: nil,
                    payee: "Fictif", account: "Courant fictif", path: path)
    }

    func testSuggestionsAverageOverSixFullMonthsRoundedUpToTenEuros() {
        // Courses : 6 mois de juin à novembre, 300,50 € par mois → moyenne 300,50 → 310 €.
        var entries = (6...11).map { entry($0, -30_050, ["Reste à vivre", "Courses", "Marché"]) }
        // Horeca : 3 mois seulement (100 € chacun) → moyenne 50 € → 50 €.
        entries += [7, 9, 11].map { entry($0, -10_000, ["Reste à vivre", "Horeca"]) }
        // Cadeaux : 2 mois → écarté (moins de 3 mois sur 6).
        entries += [8, 10].map { entry($0, -5_000, ["Reste à vivre", "Cadeaux"]) }
        // Mois en cours et mois trop ancien : ignorés.
        entries += [entry(12, -99_900, ["Reste à vivre", "Courses"]), entry(5, -99_900, ["Reste à vivre", "Courses"])]
        let s = Budget.suggestions(entries: entries, current: current, excluded: [])
        XCTAssertEqual(s.map(\.path), [["Reste à vivre", "Courses"], ["Reste à vivre", "Horeca"]])
        XCTAssertEqual(s.map(\.capCents), [31_000, 5_000])
        XCTAssertEqual(s.map(\.months), [6, 3])
    }

    func testExclusions() {
        var entries: [ReportEntry] = []
        for m in 6...11 {
            entries.append(entry(m, -50_000, ["Crédits & emprunts", "Prêt auto"]))       // mot exclu
            entries.append(entry(m, -4_000, ["Frais fixes", "Assurance auto"]))          // mot exclu
            entries.append(entry(m, 200_000, ["Salaire"], kind: .income))                // revenu
            entries.append(entry(m, -20_000, ["Énergie", "Électricité"]))                // charge fixe
            entries.append(entry(m, -6_000, ["Reste à vivre", "Voiture"]))               // enveloppe existante
            entries.append(entry(m, -7_000, [Reports.uncategorized]))                    // sans catégorie
            entries.append(entry(m, -8_000, ["Reste à vivre", "Horeca"]))                // gardé
        }
        let s = Budget.suggestions(entries: entries, current: current,
                                   excluded: [["Énergie", "Électricité"], ["Reste à vivre", "Voiture"]])
        XCTAssertEqual(s.map(\.path), [["Reste à vivre", "Horeca"]])
    }

    func testRootCategoryWithoutChildIsItsOwnLine() {
        let entries = (6...11).map { entry($0, -2_000, ["Tabac"]) }
        XCTAssertEqual(Budget.suggestions(entries: entries, current: current, excluded: []).first?.path, ["Tabac"])
    }
}
```

- [ ] **Step 2 : vérifier l'échec**

Run: `scripts/test.sh -only-testing:MacMoneyTests/BudgetSuggestionsTests`
Expected: échec de compilation, « type 'Budget' has no member 'suggestions' ».

- [ ] **Step 3 : implémentation**

Ajouter dans `enum Budget` (avant `private static func position`) :

```swift
    /// Enveloppe proposée : ligne « par sous-catégorie » des rapports, plafond = moyenne des 6 derniers mois complets
    /// arrondie à la dizaine d'euros supérieure.
    struct Suggestion: Equatable, Identifiable {
        var path: [String]
        var capCents: Int
        var averageCents: Int
        /// Nombre de mois (sur 6) avec des dépenses.
        var months: Int
        var id: String { path.joined(separator: " › ") }
    }

    /// Mots (sans casse ni accents) qui écartent une catégorie des propositions : charges fixes et revenus.
    static let excludedWords = ["credit", "emprunt", "pret", "assurance", "epargne", "impot", "salaire", "pension"]

    /// `excluded` : chemins des catégories reliées à une charge fixe et des enveloppes existantes ; une ligne est
    /// écartée si son chemin commence l'un d'eux ou commence par l'un d'eux.
    static func suggestions(entries: [ReportEntry], current: ReportMonth, excluded: [[String]]) -> [Suggestion] {
        let months = current.lastMonths(7).dropLast()   // les 6 mois complets avant le mois en cours
        guard let first = months.first, let last = months.last else { return [] }
        let skipRoots = Set([Reports.uncategorized, Reports.transfers, Reports.loanRepayment].map(CategoryPath.key))
        let excludedKeys = excluded.map(key)
        var net: [String: [Int: Int]] = [:]     // ligne → mois → montant signé
        var paths: [String: [String]] = [:]
        for e in entries where e.date >= first.start && e.date < last.end && e.kind != .income {
            let full = e.fullPath
            guard let root = full.first, !skipRoots.contains(CategoryPath.key(root)) else { continue }
            let line = Array(full.prefix(2))
            let id = key(line).joined(separator: "›")
            net[id, default: [:]][ReportMonth(containing: e.date).id, default: 0] += e.amountCents
            paths[id] = paths[id] ?? line
        }
        return net.compactMap { id, byMonth -> Suggestion? in
            guard let path = paths[id] else { return nil }
            let k = key(path)
            let text = k.joined(separator: " ")
            if excludedWords.contains(where: { text.contains($0) }) { return nil }
            if excludedKeys.contains(where: { x in
                Array(x.prefix(k.count)) == k || Array(k.prefix(x.count)) == x
            }) { return nil }
            let spent = months.map { max(0, -(byMonth[$0.id] ?? 0)) }
            let active = spent.filter { $0 > 0 }.count
            guard active >= 3 else { return nil }
            let average = spent.reduce(0, +) / months.count
            let cap = (average + 999) / 1_000 * 1_000
            return Suggestion(path: path, capCents: cap, averageCents: average, months: active)
        }
        .sorted { $0.averageCents != $1.averageCents ? $0.averageCents > $1.averageCents : $0.id < $1.id }
    }
```

- [ ] **Step 4 : vérifier le succès**

Run: `scripts/test.sh -only-testing:MacMoneyTests/BudgetSuggestionsTests -only-testing:MacMoneyTests/BudgetTests`
Expected: `TESTS OK`.

- [ ] **Step 5 : commit**

```bash
git add MacMoney/Logic/Budget.swift MacMoneyTests/BudgetSuggestionsTests.swift
git commit -m "Budget : propositions d'enveloppes sur les 6 derniers mois

Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>"
```

---

### Task 4 : écritures (BudgetStore)

**Files:**
- Create: `MacMoney/Services/BudgetStore.swift`
- Test: `MacMoneyTests/BudgetStoreTests.swift`

- [ ] **Step 1 : tests qui échouent**

```swift
import SwiftData
import XCTest
@testable import MacMoney

@MainActor
final class BudgetStoreTests: XCTestCase {
    var container: ModelContainer!
    var ctx: ModelContext { container.mainContext }
    var courant: Account!
    var livret: Account!
    var food: MacMoney.Category!

    override func setUp() async throws {
        container = try ModelContainer(for: Schema(SchemaModels.all), configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        courant = Account(name: "Courant fictif", kind: .checking, order: 0); ctx.insert(courant); courant.key = "courant"
        livret = Account(name: "Livret fictif", kind: .savings, order: 1); ctx.insert(livret); livret.key = "livret"
        food = MacMoney.Category(name: "Courses fictives"); ctx.insert(food)
        try ctx.save()
    }

    func testAddCreatesSetupAndRefusesDuplicateCategory() throws {
        let e = try BudgetStore.add(category: food, capCents: 40_000, context: ctx, today: Day.make(2026, 12, 16))
        XCTAssertEqual(e.order, 0)
        let s = try BudgetStore.setup(context: ctx, today: Day.make(2027, 3, 1))
        XCTAssertEqual([s.startYear, s.startMonth], [2026, 12])
        XCTAssertEqual(s.fromAccountKey, "courant")
        XCTAssertNil(s.savingsAccountKey)
        XCTAssertThrowsError(try BudgetStore.add(category: food, capCents: 1, context: ctx)) {
            XCTAssertEqual($0 as? BudgetStore.StoreError, .duplicateCategory)
        }
    }

    func testMoveAndPurgeOrphans() throws {
        let other = MacMoney.Category(name: "Horeca fictif"); ctx.insert(other)
        let a = try BudgetStore.add(category: food, capCents: 1_000, context: ctx)
        let b = try BudgetStore.add(category: other, capCents: 2_000, context: ctx)
        try BudgetStore.move(from: IndexSet(integer: 1), to: 0, context: ctx)
        XCTAssertEqual(try BudgetStore.envelopes(context: ctx).map(\.uid), [b.uid, a.uid])
        ctx.delete(other); try ctx.save()
        try BudgetStore.purgeOrphans(context: ctx)
        XCTAssertEqual(try BudgetStore.envelopes(context: ctx).map(\.uid), [a.uid])
    }

    func testSaveAsideCreatesTransferAndStatus() throws {
        let nov = ReportMonth(year: 2026, month: 11)
        XCTAssertEqual(try BudgetStore.status(month: nov, context: ctx), .none)
        let t = try BudgetStore.saveAside(month: nov, amountCents: 8_420, from: courant, to: livret,
                                          date: Day.make(2026, 12, 2), context: ctx)
        XCTAssertEqual(t.amountCents, -8_420)
        XCTAssertEqual(t.account?.key, "courant")
        XCTAssertEqual(t.memo, "Épargne budget novembre 2026")
        let peer = try XCTUnwrap(TransactionStore.peer(of: t, context: ctx))
        XCTAssertEqual(peer.account?.key, "livret")
        XCTAssertEqual(peer.amountCents, 8_420)
        XCTAssertEqual(try BudgetStore.status(month: nov, context: ctx), .saved(cents: 8_420, date: Day.make(2026, 12, 2), uid: t.uid))
        try TransactionStore.delete(t, context: ctx)
        XCTAssertEqual(try BudgetStore.status(month: nov, context: ctx), .none, "virement supprimé : à refaire")
    }

    func testSaveAsideRefusesSameAccountAndZero() {
        let nov = ReportMonth(year: 2026, month: 11)
        XCTAssertThrowsError(try BudgetStore.saveAside(month: nov, amountCents: 100, from: courant, to: courant,
                                                       date: Date(), context: ctx)) {
            XCTAssertEqual($0 as? BudgetStore.StoreError, .sameAccount)
        }
        XCTAssertThrowsError(try BudgetStore.saveAside(month: nov, amountCents: 0, from: courant, to: livret,
                                                       date: Date(), context: ctx)) {
            XCTAssertEqual($0 as? BudgetStore.StoreError, .nothingToSave)
        }
    }

    func testSkipAndUnskip() throws {
        let oct = ReportMonth(year: 2026, month: 10)
        try BudgetStore.skip(month: oct, context: ctx)
        XCTAssertEqual(try BudgetStore.status(month: oct, context: ctx), .skipped)
        try BudgetStore.unskip(month: oct, context: ctx)
        XCTAssertEqual(try BudgetStore.status(month: oct, context: ctx), .none)
    }
}
```

- [ ] **Step 2 : vérifier l'échec**

Run: `scripts/test.sh -only-testing:MacMoneyTests/BudgetStoreTests`
Expected: échec de compilation, « cannot find 'BudgetStore' in scope ».

- [ ] **Step 3 : implémentation**

`MacMoney/Services/BudgetStore.swift` :

```swift
import Foundation
import SwiftData

/// Écritures du budget : enveloppes, réglages, mise de côté d'un mois terminé.
@MainActor
enum BudgetStore {
    enum StoreError: Error, Equatable, LocalizedError {
        case duplicateCategory, sameAccount, nothingToSave
        var errorDescription: String? {
            switch self {
            case .duplicateCategory: "Cette catégorie a déjà une enveloppe."
            case .sameAccount: "Choisissez deux comptes différents pour la mise de côté."
            case .nothingToSave: "Le montant à mettre de côté doit être positif."
            }
        }
    }

    enum MonthStatus: Equatable {
        case none
        case saved(cents: Int, date: Date, uid: UUID)
        case skipped
    }

    static func envelopes(context: ModelContext) throws -> [BudgetEnvelope] {
        try context.fetch(FetchDescriptor<BudgetEnvelope>(sortBy: [SortDescriptor(\.order)]))
    }

    /// Ajoute une enveloppe ; crée les réglages au besoin (début du budget = mois de `today`).
    @discardableResult
    static func add(category: Category, capCents: Int, context: ModelContext, today: Date = Date()) throws -> BudgetEnvelope {
        let all = try envelopes(context: context)
        if all.contains(where: { $0.category?.persistentModelID == category.persistentModelID }) {
            throw StoreError.duplicateCategory
        }
        _ = try setup(context: context, today: today)
        let e = BudgetEnvelope(category: category, monthlyCents: max(0, capCents), order: (all.map(\.order).max() ?? -1) + 1)
        context.insert(e)
        try save(context)
        return e
    }

    static func remove(_ e: BudgetEnvelope, context: ModelContext) throws {
        context.delete(e)
        try save(context)
    }

    static func setCap(_ e: BudgetEnvelope, cents: Int, context: ModelContext) throws {
        e.monthlyCents = max(0, cents)
        try save(context)
    }

    static func move(from source: IndexSet, to destination: Int, context: ModelContext) throws {
        var list = try envelopes(context: context)
        list.move(fromOffsets: source, toOffset: destination)
        for (i, e) in list.enumerated() where e.order != i { e.order = i }
        try save(context)
    }

    /// Enveloppes dont la catégorie a été supprimée.
    static func purgeOrphans(context: ModelContext) throws {
        let orphans = try envelopes(context: context).filter { $0.category == nil }
        guard !orphans.isEmpty else { return }
        orphans.forEach(context.delete)
        try save(context)
    }

    /// Réglages (créés au premier appel : début = mois de `today`, compte de départ = premier compte courant inclus).
    static func setup(context: ModelContext, today: Date = Date()) throws -> BudgetSetup {
        if let s = try context.fetch(FetchDescriptor<BudgetSetup>()).first { return s }
        let m = ReportMonth(containing: today)
        let s = BudgetSetup(startYear: m.year, startMonth: m.month)
        let accounts = try context.fetch(FetchDescriptor<Account>(sortBy: [SortDescriptor(\.order), SortDescriptor(\.name)]))
        s.fromAccountKey = accounts.first { $0.kind == .checking && $0.includedInTotal && !$0.hidden }?.key
        context.insert(s)
        try save(context)
        return s
    }

    static func status(month: ReportMonth, context: ModelContext) throws -> MonthStatus {
        guard let m = try record(month, context: context) else { return .none }
        if m.skipped { return .skipped }
        guard let uid = m.transactionUID, let t = try TransactionStore.live(uid: uid, context: context) else { return .none }
        return .saved(cents: m.savedCents, date: t.date, uid: uid)
    }

    /// Crée le virement de mise de côté (non pointé) puis mémorise le mois ; tout ou rien.
    @discardableResult
    static func saveAside(month: ReportMonth, amountCents: Int, from: Account, to: Account, date: Date,
                          context: ModelContext) throws -> Transaction {
        guard amountCents > 0 else { throw StoreError.nothingToSave }
        guard from.persistentModelID != to.persistentModelID else { throw StoreError.sameAccount }
        let draft = TransactionDraft(date: Day.normalize(date), payee: "Épargne budget", number: "", method: "",
                                     memo: "Épargne budget \(month.label)", status: .none,
                                     splits: [.init(amountCents: -amountCents, category: nil, memo: "")],
                                     transferAccount: to)
        let t = try TransactionStore.create(draft, in: from, context: context)
        do {
            let m = try record(month, context: context) ?? {
                let n = BudgetMonth(year: month.year, month: month.month); context.insert(n); return n
            }()
            m.transactionUID = t.uid
            m.savedCents = amountCents
            m.skipped = false
            try context.save()
            return t
        } catch {
            context.rollback()
            try? TransactionStore.delete(t, context: context)
            throw error
        }
    }

    static func skip(month: ReportMonth, context: ModelContext) throws {
        let m = try record(month, context: context) ?? {
            let n = BudgetMonth(year: month.year, month: month.month); context.insert(n); return n
        }()
        m.skipped = true
        try save(context)
    }

    static func unskip(month: ReportMonth, context: ModelContext) throws {
        guard let m = try record(month, context: context) else { return }
        m.skipped = false
        try save(context)
    }

    private static func record(_ month: ReportMonth, context: ModelContext) throws -> BudgetMonth? {
        let y = month.year, mo = month.month
        return try context.fetch(FetchDescriptor<BudgetMonth>(predicate: #Predicate { $0.year == y && $0.month == mo })).first
    }

    private static func save(_ context: ModelContext) throws {
        do { try context.save() } catch { context.rollback(); throw error }
    }
}
```

Note : l'initialiseur membre à membre de `TransactionDraft` suit l'ordre de déclaration (`date, payee, number,
method, memo, status, splits, transferAccount`, puis les champs facultatifs à valeur par défaut).

- [ ] **Step 4 : vérifier le succès**

Run: `scripts/test.sh -only-testing:MacMoneyTests/BudgetStoreTests`
Expected: `TESTS OK`.

- [ ] **Step 5 : commit**

```bash
git add MacMoney/Services/BudgetStore.swift MacMoneyTests/BudgetStoreTests.swift
git commit -m "Budget : enveloppes, réglages et mise de côté (virement vers le livret)

Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>"
```

---

### Task 5 : pont SwiftData (BudgetSource)

**Files:**
- Create: `MacMoney/Services/BudgetSource.swift`
- Test: `MacMoneyTests/BudgetSourceTests.swift`

- [ ] **Step 1 : tests qui échouent**

```swift
import SwiftData
import XCTest
@testable import MacMoney

@MainActor
final class BudgetSourceTests: XCTestCase {
    func testMonthUsesReportRulesAndSuggestionsExcludeFixedChargesAndEnvelopes() throws {
        let container = try ModelContainer(for: Schema(SchemaModels.all), configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        let ctx = container.mainContext
        let a = Account(name: "Courant fictif", kind: .checking, order: 0); ctx.insert(a)
        let off = Account(name: "Hors total fictif", kind: .checking, order: 1); ctx.insert(off); off.includedInTotal = false
        let livret = Account(name: "Livret fictif", kind: .savings, order: 2); ctx.insert(livret)
        let vivre = MacMoney.Category(name: "Reste à vivre"); ctx.insert(vivre)
        let courses = MacMoney.Category(name: "Courses", parent: vivre); ctx.insert(courses)
        let horeca = MacMoney.Category(name: "Horeca", parent: vivre); ctx.insert(horeca)
        let energie = MacMoney.Category(name: "Énergie"); ctx.insert(energie)
        let charge = FixedCharge(name: "Électricité fictive", kind: .monthly); ctx.insert(charge); charge.category = energie
        func tx(_ acc: Account, _ m: Int, _ d: Int, _ cents: Int, _ c: MacMoney.Category?) -> MacMoney.Transaction {
            let t = MacMoney.Transaction(account: acc, date: Day.make(2026, m, d), payee: "Fictif"); ctx.insert(t)
            t.setSplits([(cents, c, "")]); return t
        }
        _ = tx(a, 12, 3, -12_000, courses)
        _ = tx(off, 12, 4, -50_000, courses)                         // compte hors total : ignoré
        let planned = tx(a, 12, 5, -7_000, courses); planned.isPlanned = true   // prévue : ignorée
        let transfer = tx(a, 12, 6, -30_000, nil); transfer.splits[0].transferAccount = livret  // virement : ignoré
        for m in 6...11 { _ = tx(a, m, 10, -9_000, horeca); _ = tx(a, m, 11, -8_000, energie); _ = tx(a, m, 12, -4_000, courses) }
        try BudgetStore.add(category: courses, capCents: 30_000, context: ctx, today: Day.make(2026, 12, 1))

        let entries = BudgetSource.entries(context: ctx)
        let month = BudgetSource.month(ReportMonth(year: 2026, month: 12), entries: entries, context: ctx)
        XCTAssertEqual(month.lines.map(\.spentCents), [12_000])
        XCTAssertEqual(month.lines.first?.path, ["Reste à vivre", "Courses"])

        let s = BudgetSource.suggestions(entries: entries, current: ReportMonth(year: 2026, month: 12), context: ctx)
        XCTAssertEqual(s.map(\.path), [["Reste à vivre", "Horeca"]], "Énergie (charge fixe) et Courses (enveloppe) écartées")
    }
}
```

- [ ] **Step 2 : vérifier l'échec**

Run: `scripts/test.sh -only-testing:MacMoneyTests/BudgetSourceTests`
Expected: échec de compilation, « cannot find 'BudgetSource' in scope ».

- [ ] **Step 3 : implémentation**

`MacMoney/Services/BudgetSource.swift` :

```swift
import Foundation
import SwiftData

/// Du modèle vers les calculs du budget : enveloppes, entrées des rapports (comptes inclus dans le total, prêts
/// ignorés, virements internes et opérations prévues exclus), mois et propositions.
@MainActor
enum BudgetSource {
    /// Enveloppes dans leur ordre ; celles sans catégorie (catégorie supprimée) sont ignorées.
    static func envelopes(context: ModelContext) -> [Budget.Envelope] {
        ((try? BudgetStore.envelopes(context: context)) ?? []).compactMap { e in
            guard let c = e.category else { return nil }
            return Budget.Envelope(id: e.uid.uuidString, path: c.path.components(separatedBy: " › "), capCents: e.monthlyCents)
        }
    }

    /// Toutes les entrées des rapports (à garder dans le `DataCache`, clé `budget.entries`).
    static func entries(context: ModelContext) -> [ReportEntry] {
        let accounts = (try? context.fetch(FetchDescriptor<Account>())) ?? []
        return ReportSource.entries(accounts: ReportSource.accounts(accounts))
    }

    static func month(_ month: ReportMonth, entries: [ReportEntry], context: ModelContext) -> Budget.Month {
        Budget.month(envelopes(context: context), entries: entries, month: month)
    }

    /// Propositions : catégories reliées à une charge fixe et enveloppes existantes écartées.
    static func suggestions(entries: [ReportEntry], current: ReportMonth, context: ModelContext) -> [Budget.Suggestion] {
        let charges = (try? context.fetch(FetchDescriptor<FixedCharge>())) ?? []
        let excluded = charges.compactMap { $0.category?.path.components(separatedBy: " › ") }
            + envelopes(context: context).map(\.path)
        return Budget.suggestions(entries: entries, current: current, excluded: excluded)
    }
}
```

- [ ] **Step 4 : vérifier le succès**

Run: `scripts/test.sh -only-testing:MacMoneyTests/BudgetSourceTests`
Expected: `TESTS OK`.

- [ ] **Step 5 : commit**

```bash
git add MacMoney/Services/BudgetSource.swift MacMoneyTests/BudgetSourceTests.swift
git commit -m "Budget : lecture des enveloppes et des opérations (règles des rapports)

Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>"
```

---

### Task 6 : écran Budget et routage

**Files:**
- Create: `MacMoney/Views/Budget/BudgetView.swift`
- Modify: `MacMoney/Views/MainWindow.swift` (`isAvailable`, `detail`)
- Modify: `MacMoneyTests/ScreenSmokeTests.swift` (ajout d'un test)

Les feuilles `EnvelopesEditorSheet` et `SaveAsideSheet` arrivent aux tâches 7 et 8 ; ici l'écran les référence déjà,
donc créer d'abord deux fichiers minimaux qui compilent (remplacés aux tâches suivantes) :

- [ ] **Step 1 : feuilles minimales**

`MacMoney/Views/Budget/EnvelopesEditorSheet.swift` :

```swift
import SwiftUI

/// Feuille « Modifier les enveloppes… » (complétée à la tâche 7).
struct EnvelopesEditorSheet: View {
    var proposeOnOpen = false
    @Environment(\.dismiss) private var dismiss
    var body: some View { Button("Fermer") { dismiss() }.padding(20) }
}
```

`MacMoney/Views/Budget/SaveAsideSheet.swift` :

```swift
import SwiftUI

/// Feuille « Mettre de côté » (complétée à la tâche 8).
struct SaveAsideSheet: View {
    var month: ReportMonth
    var amountCents: Int
    @Environment(\.dismiss) private var dismiss
    var body: some View { Button("Fermer") { dismiss() }.padding(20) }
}
```

- [ ] **Step 2 : test de rendu qui échoue**

Dans `ScreenSmokeTests`, ajouter :

```swift
    func testBudgetViewRenders() throws {
        let ctx = container.mainContext
        let food = try ctx.fetch(FetchDescriptor<MacMoney.Category>()).first!
        renderInEveryTheme({ BudgetView() })                                    // état vide
        try BudgetStore.add(category: food, capCents: 30_000, context: ctx, today: Day.make(2026, 12, 1))
        renderInEveryTheme({ BudgetView(initialMonth: ReportMonth(year: 2026, month: 12)) })
        renderInEveryTheme({ BudgetView(initialMonth: ReportMonth(year: 2026, month: 11)) })   // mois passé, bandeau
    }
```

Run: `scripts/test.sh -only-testing:MacMoneyTests/ScreenSmokeTests/testBudgetViewRenders`
Expected: échec de compilation, « cannot find 'BudgetView' in scope ».

- [ ] **Step 3 : l'écran**

`MacMoney/Views/Budget/BudgetView.swift` :

```swift
import SwiftData
import SwiftUI

/// Écran Budget : enveloppes du mois (dépensé / plafond, rythme), reste net, mise de côté des mois terminés.
struct BudgetView: View {
    var initialMonth: ReportMonth? = nil
    /// Double-clic sur une opération d'une enveloppe : registre de son compte.
    var onOpenTransaction: (Account, UUID) -> Void = { _, _ in }
    @Environment(\.modelContext) private var context
    @Environment(\.theme) private var theme
    @Environment(DataCache.self) private var cache
    // Observées : l'écran se redessine quand les enveloppes, les réglages ou les mois changent.
    @Query(sort: \BudgetEnvelope.order) private var envelopeModels: [BudgetEnvelope]
    @Query private var setups: [BudgetSetup]
    @Query private var monthRecords: [BudgetMonth]
    @State private var month = ReportMonth(containing: Date())
    @State private var editing = false
    @State private var proposing = false
    @State private var savingAside = false
    @State private var opened: Budget.Line?
    @State private var error: String?

    var body: some View {
        let p = theme.palette
        let entries = cache.value("budget.entries") { BudgetSource.entries(context: context) }
        let data = cache.value("budget|\(month.id)|\(envelopeModels.map { "\($0.uid)\($0.monthlyCents)\($0.order)" }.joined())") {
            BudgetSource.month(month, entries: entries, context: context)
        }
        VStack(spacing: 0) {
            header
            if data.lines.isEmpty {
                EmptyStateView(title: "Aucune enveloppe",
                               message: "Fixez un plafond par mois pour vos dépenses du quotidien (courses, sorties, voiture…).",
                               value: 50)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                Button("Proposer mes enveloppes") { proposing = true }
                    .buttonStyle(ThemedButtonStyle(prominent: true)).padding(.bottom, 30)
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 12) {
                        tiles(data)
                        banner(data)
                        ReportCard(title: "Enveloppes de \(month.label)") {
                            VStack(spacing: 10) {
                                ForEach(data.lines) { line in
                                    row(line).contentShape(Rectangle()).onTapGesture(count: 2) { opened = line }
                                }
                            }
                        }
                        Text("Double-cliquez une enveloppe pour voir ses opérations du mois. Comptes inclus dans le total ; virements entre vos comptes et opérations prévues exclus ; un remboursement réduit le dépensé.")
                            .font(theme.font(10)).foregroundStyle(p.registerSecondaryText.color)
                    }
                    .padding(20)
                    .frame(maxWidth: 1000, alignment: .topLeading)
                    .frame(maxWidth: .infinity, alignment: .topLeading)
                }
            }
        }
        .themedSurface(.window)
        .navigationTitle("Budget")
        .onAppear {
            if let initialMonth { month = initialMonth }
            try? BudgetStore.purgeOrphans(context: context)
        }
        .sheet(isPresented: $editing) { EnvelopesEditorSheet() }
        .sheet(isPresented: $proposing) { EnvelopesEditorSheet(proposeOnOpen: true) }
        .sheet(isPresented: $savingAside) { SaveAsideSheet(month: month, amountCents: Budget.toSave(data)) }
        .sheet(item: $opened) { line in
            CategoryOperationsSheet(title: line.path.joined(separator: " › "), period: month.title,
                                    entries: operations(line, entries: entries, envelopes: data.lines), onOpen: open)
        }
        .alert("Erreur", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
            Button("OK") {}
        } message: { Text(error ?? "") }
    }

    private var header: some View {
        HStack(spacing: 10) {
            ThemedTitle(text: "Budget — \(month.title)")
            Spacer()
            Button { month = month.previous } label: { Image(systemName: "chevron.left") }.buttonStyle(ThemedButtonStyle())
            Button("Ce mois-ci") { month = ReportMonth(containing: Date()) }.buttonStyle(ThemedButtonStyle())
            Button { month = month.adding(1) } label: { Image(systemName: "chevron.right") }.buttonStyle(ThemedButtonStyle())
            Button("Modifier les enveloppes…") { editing = true }.buttonStyle(ThemedButtonStyle(prominent: true))
        }
        .padding(.horizontal, 20).padding(.vertical, 12)
    }

    private func tiles(_ data: Budget.Month) -> some View {
        let p = theme.palette
        let perDay = Budget.perDayCents(remainingCents: data.remainingCents, month: month, today: Date())
        return HStack(spacing: 12) {
            tile("Plafond total", Money.format(data.capCents, currency: true), p.registerText)
            tile("Dépensé", Money.format(data.spentCents, currency: true), p.registerText)
            tile(data.remainingCents >= 0 ? "Reste" : "Dépassé",
                 Money.format(abs(data.remainingCents), currency: true),
                 data.remainingCents >= 0 ? p.credit : p.debit,
                 detail: perDay.map { "≈ \(Money.format($0, currency: true)) / jour jusqu'à la fin du mois" })
        }
    }

    private func tile(_ title: String, _ value: String, _ color: UInt32, detail: String? = nil) -> some View {
        let p = theme.palette
        return VStack(alignment: .leading, spacing: 4) {
            Text(title).font(theme.font(11)).foregroundStyle(p.registerSecondaryText.color)
            Text(value).font(theme.font(22, weight: .bold)).monospacedDigit().foregroundStyle(color.color)
            if let detail { Text(detail).font(theme.font(10.5)).foregroundStyle(p.registerSecondaryText.color) }
        }
        .padding(12)
        .frame(maxWidth: .infinity, minHeight: 78, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 8).fill(p.paper.color))
        .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(p.fieldBorder.color))
    }

    private func row(_ line: Budget.Line) -> some View {
        let p = theme.palette
        let category = envelopeModels.first { $0.uid.uuidString == line.id }?.category
        let pace = Budget.paceCents(capCents: line.capCents, month: month, today: Date())
        let barColor: UInt32 = switch line.level { case .ok: p.credit; case .warning: 0xE69A1E; case .over: p.debit }
        return VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
                if let category { CategoryIconView(category: category) }
                Text(line.path.last ?? "").fontWeight(.semibold)
                Text(line.path.dropLast().joined(separator: " › ")).foregroundStyle(p.registerSecondaryText.color)
                Spacer()
                Text("\(Money.format(line.spentCents)) / \(Money.format(line.capCents, currency: true))").monospacedDigit()
                Text(line.remainingCents >= 0 ? "reste \(Money.format(line.remainingCents, currency: true))"
                                              : "dépassé de \(Money.format(-line.remainingCents, currency: true))")
                    .monospacedDigit().fontWeight(.semibold)
                    .foregroundStyle((line.remainingCents >= 0 ? p.credit : p.debit).color)
                    .frame(width: 150, alignment: .trailing)
            }
            GeometryReader { g in
                ZStack(alignment: .leading) {
                    Capsule().fill(p.paperLine.color)
                    Capsule().fill(barColor.color).frame(width: g.size.width * min(1, line.ratio))
                    if let pace, line.capCents > 0 {
                        Rectangle().fill(p.registerText.color.opacity(0.7)).frame(width: 2, height: 14)
                            .offset(x: g.size.width * Double(pace) / Double(line.capCents) - 1)
                            .help("Au rythme régulier : \(Money.format(pace, currency: true)) aujourd'hui")
                    }
                }
            }
            .frame(height: 10)
        }
        .font(theme.font(12)).foregroundStyle(p.registerText.color)
    }

    /// Bandeau d'un mois terminé (à partir du mois de début du budget).
    @ViewBuilder private func banner(_ data: Budget.Month) -> some View {
        let p = theme.palette
        let now = ReportMonth(containing: Date())
        let start = setups.first.map { ReportMonth(year: $0.startYear, month: $0.startMonth) } ?? now
        if month < now, !(month < start) {
            let status = (try? BudgetStore.status(month: month, context: context)) ?? .none
            let toSave = Budget.toSave(data)
            HStack(spacing: 10) {
                switch status {
                case .saved(let cents, let date, _):
                    Image(systemName: "checkmark.seal.fill").foregroundStyle(p.credit.color)
                    Text("Mis de côté : \(Money.format(cents, currency: true)) le \(Day.format(date))")
                case .skipped:
                    Image(systemName: "minus.circle").foregroundStyle(p.registerSecondaryText.color)
                    Text("Pas de mise de côté pour \(month.label).")
                    Spacer()
                    Button("Annuler") { run { try BudgetStore.unskip(month: month, context: context) } }
                        .buttonStyle(ThemedButtonStyle())
                case .none where toSave > 0:
                    Image(systemName: "banknote.fill").foregroundStyle(p.credit.color)
                    Text("\(month.title) : il reste \(Money.format(toSave, currency: true))").fontWeight(.semibold)
                    Spacer()
                    Button("Pas ce mois-ci") { run { try BudgetStore.skip(month: month, context: context) } }
                        .buttonStyle(ThemedButtonStyle())
                    Button("Mettre de côté…") { savingAside = true }.buttonStyle(ThemedButtonStyle(prominent: true))
                case .none:
                    Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(p.debit.color)
                    Text(data.remainingCents < 0 ? "\(month.title) dépassé de \(Money.format(-data.remainingCents, currency: true))"
                                                 : "\(month.title) : rien à mettre de côté")
                }
                if case .saved = status { Spacer() }
                if case .none = status, toSave <= 0 { Spacer() }
            }
            .font(theme.font(12)).foregroundStyle(p.registerText.color)
            .padding(10)
            .background(RoundedRectangle(cornerRadius: 8).fill(p.paper.color))
            .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(p.fieldBorder.color))
        }
    }

    /// Opérations du mois rattachées à cette enveloppe (pas à une enveloppe plus précise).
    private func operations(_ line: Budget.Line, entries: [ReportEntry], envelopes: [Budget.Line]) -> [ReportEntry] {
        let envs = envelopes.map { Budget.Envelope(id: $0.id, path: $0.path, capCents: $0.capCents) }
        return entries.filter { e in
            e.date >= month.start && e.date < month.end && e.amountCents != 0
                && Budget.envelope(for: e.fullPath, among: envs)?.id == line.id
        }
        .sorted { ($0.date, $0.account, $0.payee) > ($1.date, $1.account, $1.payee) }
    }

    private func open(_ uid: UUID) {
        guard let t = try? TransactionStore.live(uid: uid, context: context), let account = t.account else { return }
        opened = nil
        onOpenTransaction(account, uid)
    }

    private func run(_ action: () throws -> Void) {
        do { try action() } catch { self.error = error.localizedDescription }
    }
}
```

- [ ] **Step 4 : routage**

Dans `MainWindow.swift` :

1. Remplacer le corps de `isAvailable` par :

```swift
    var isAvailable: Bool { true }
```

(et le commentaire au-dessus par `/// Tous les écrans sont construits.`)

2. Dans `detail`, remplacer le bloc `default:` (et ses deux lignes `ContentUnavailableView…`) par :

```swift
        case .budget:
            BudgetView(onOpenTransaction: { account, uid in
                commands.reveal = uid
                destination = .account(account.key)
            })
```

- [ ] **Step 5 : vérifier le succès**

Run: `scripts/test.sh -only-testing:MacMoneyTests/ScreenSmokeTests`
Expected: `TESTS OK`.

- [ ] **Step 6 : commit**

```bash
git add MacMoney/Views/Budget MacMoney/Views/MainWindow.swift MacMoneyTests/ScreenSmokeTests.swift
git commit -m "Budget : écran (tuiles, enveloppes, rythme, bandeau du mois terminé) et entrée de la barre latérale

Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>"
```

---

### Task 7 : feuille « Modifier les enveloppes… » (avec propositions et réglages)

**Files:**
- Modify (remplacer entièrement): `MacMoney/Views/Budget/EnvelopesEditorSheet.swift`
- Modify: `MacMoneyTests/ScreenSmokeTests.swift`

- [ ] **Step 1 : test de rendu**

Dans `ScreenSmokeTests`, ajouter :

```swift
    func testEnvelopesEditorRenders() throws {
        let ctx = container.mainContext
        let food = try ctx.fetch(FetchDescriptor<MacMoney.Category>()).first!
        try BudgetStore.add(category: food, capCents: 30_000, context: ctx, today: Day.make(2026, 12, 1))
        renderInEveryTheme({ EnvelopesEditorSheet() }, size: CGSize(width: 720, height: 600))
        renderInEveryTheme({ EnvelopesEditorSheet(proposeOnOpen: true) }, size: CGSize(width: 720, height: 600))
    }
```

- [ ] **Step 2 : la feuille**

Remplacer `MacMoney/Views/Budget/EnvelopesEditorSheet.swift` par :

```swift
import SwiftData
import SwiftUI

/// Feuille « Modifier les enveloppes… » : plafonds, ordre, ajout, propositions sur 6 mois, réglages de la mise de côté.
struct EnvelopesEditorSheet: View {
    var proposeOnOpen = false
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Environment(\.theme) private var theme
    @Environment(DataCache.self) private var cache
    @Query(sort: \BudgetEnvelope.order) private var envelopes: [BudgetEnvelope]
    @Query(sort: [SortDescriptor(\Account.order), SortDescriptor(\Account.name)]) private var accounts: [Account]
    @State private var newCategory = ""
    @State private var newCap = ""
    @State private var caps: [UUID: String] = [:]
    @State private var suggestions: [Budget.Suggestion] = []
    @State private var chosen: Set<String> = []
    @State private var suggestedCaps: [String: String] = [:]
    @State private var showingSuggestions = false
    @State private var setup: BudgetSetup?
    @State private var error: String?

    var body: some View {
        let p = theme.palette
        VStack(alignment: .leading, spacing: 12) {
            ThemedTitle(text: showingSuggestions ? "Propositions (6 derniers mois)" : "Enveloppes")
            if showingSuggestions { suggestionList } else { envelopeList; addRow; settings }
            if let error { Text(error).foregroundStyle(p.debit.color).font(theme.font(11)) }
            HStack {
                if showingSuggestions {
                    Button("Retour") { showingSuggestions = false }.buttonStyle(ThemedButtonStyle())
                    Spacer()
                    Button("Ajouter les \(chosen.count) enveloppe(s)") { addChosen() }
                        .buttonStyle(ThemedButtonStyle(prominent: true)).disabled(chosen.isEmpty)
                } else {
                    Button("Proposer à partir des 6 derniers mois") { propose() }.buttonStyle(ThemedButtonStyle())
                    Spacer()
                    Button("Terminé") { commitCaps(); dismiss() }
                        .buttonStyle(ThemedButtonStyle(prominent: true)).keyboardShortcut(.defaultAction)
                }
            }
        }
        .font(theme.bodyFont)
        .foregroundStyle(p.registerText.color)
        .padding(16)
        .frame(width: 720, height: 600, alignment: .topLeading)
        .themedSurface(.inspector)
        .onAppear {
            setup = try? BudgetStore.setup(context: context)
            if proposeOnOpen { propose() }
        }
    }

    private var envelopeList: some View {
        let p = theme.palette
        return List {
            ForEach(envelopes) { e in
                HStack {
                    if let c = e.category { CategoryIconView(category: c); Text(c.path) } else { Text("Catégorie supprimée") }
                    Spacer()
                    ThemedField(placeholder: "Plafond", text: Binding(
                        get: { caps[e.uid] ?? Money.format(e.monthlyCents) },
                        set: { caps[e.uid] = $0 }))
                        .frame(width: 100)
                        .onSubmit { commitCaps() }
                    Text("€ / mois").foregroundStyle(p.registerSecondaryText.color)
                    Button(role: .destructive) { run { try BudgetStore.remove(e, context: context) } } label: {
                        Image(systemName: "trash")
                    }
                    .buttonStyle(.borderless)
                }
            }
            .onMove { from, to in run { try BudgetStore.move(from: from, to: to, context: context) } }
        }
        .frame(minHeight: 240)
        .scrollContentBackground(.hidden)
        .background(p.paper.color)
    }

    private var addRow: some View {
        HStack {
            CategoryField(text: $newCategory)
            ThemedField(placeholder: "Plafond", text: $newCap).frame(width: 100)
            Button("Ajouter") { addOne() }.buttonStyle(ThemedButtonStyle())
                .disabled(newCategory.trimmingCharacters(in: .whitespaces).isEmpty)
        }
    }

    @ViewBuilder private var settings: some View {
        if let setup {
            let p = theme.palette
            VStack(alignment: .leading, spacing: 6) {
                Text("Mise de côté en fin de mois").fontWeight(.semibold)
                HStack {
                    Text("Depuis")
                    Picker("", selection: Binding(get: { setup.fromAccountKey ?? "" },
                                                  set: { setup.fromAccountKey = $0.isEmpty ? nil : $0; saveSetup() })) {
                        Text("—").tag("")
                        ForEach(accounts.filter { $0.kind != .loan && !$0.hidden }) { Text($0.name).tag($0.key) }
                    }
                    .labelsHidden().frame(width: 220)
                    Text("vers")
                    Picker("", selection: Binding(get: { setup.savingsAccountKey ?? "" },
                                                  set: { setup.savingsAccountKey = $0.isEmpty ? nil : $0; saveSetup() })) {
                        Text("— à choisir —").tag("")
                        ForEach(accounts.filter { $0.kind != .loan && !$0.hidden }) { Text($0.name).tag($0.key) }
                    }
                    .labelsHidden().frame(width: 220)
                }
                HStack {
                    Text("Budget suivi depuis")
                    Picker("", selection: Binding(get: { setup.startYear * 100 + setup.startMonth },
                                                  set: { setup.startYear = $0 / 100; setup.startMonth = $0 % 100; saveSetup() })) {
                        ForEach(ReportMonth(containing: Date()).lastMonths(24).reversed()) { Text($0.title).tag($0.id) }
                    }
                    .labelsHidden().frame(width: 180)
                    Text("(aucune mise de côté proposée avant ce mois)").foregroundStyle(p.registerSecondaryText.color)
                }
            }
        }
    }

    private var suggestionList: some View {
        let p = theme.palette
        return Group {
            if suggestions.isEmpty {
                Text("Aucune proposition : pas assez de dépenses régulières sur les 6 derniers mois (hors charges fixes, crédits, assurances, épargne, impôts et enveloppes existantes).")
                    .foregroundStyle(p.registerSecondaryText.color)
                Spacer()
            } else {
                List(suggestions) { s in
                    HStack {
                        Toggle("", isOn: Binding(get: { chosen.contains(s.id) },
                                                 set: { if $0 { chosen.insert(s.id) } else { chosen.remove(s.id) } }))
                            .toggleStyle(.checkbox).labelsHidden()
                        Text(s.id)
                        Spacer()
                        Text("moy. \(Money.format(s.averageCents, currency: true)) · \(s.months)/6 mois")
                            .foregroundStyle(p.registerSecondaryText.color)
                        ThemedField(placeholder: "Plafond", text: Binding(get: { suggestedCaps[s.id] ?? Money.format(s.capCents) },
                                                                         set: { suggestedCaps[s.id] = $0 }))
                            .frame(width: 100)
                    }
                }
                .scrollContentBackground(.hidden)
                .background(p.paper.color)
            }
        }
    }

    private func propose() {
        let entries = cache.value("budget.entries") { BudgetSource.entries(context: context) }
        suggestions = BudgetSource.suggestions(entries: entries, current: ReportMonth(containing: Date()), context: context)
        chosen = []
        suggestedCaps = [:]
        showingSuggestions = true
    }

    private func addChosen() {
        run {
            for s in suggestions where chosen.contains(s.id) {
                guard let c = try CategoryPath.resolve(s.id, in: context, create: false) else { continue }
                try BudgetStore.add(category: c, capCents: Money.parse(suggestedCaps[s.id] ?? "") ?? s.capCents, context: context)
            }
            showingSuggestions = false
        }
    }

    private func addOne() {
        run {
            guard let c = try CategoryPath.resolve(newCategory, in: context, create: false) else {
                error = "Catégorie introuvable : choisissez-la dans la liste."
                return
            }
            try BudgetStore.add(category: c, capCents: Money.parse(newCap) ?? 0, context: context)
            newCategory = ""
            newCap = ""
        }
    }

    private func commitCaps() {
        run {
            for e in envelopes {
                guard let text = caps[e.uid], let cents = Money.parse(text), cents != e.monthlyCents else { continue }
                try BudgetStore.setCap(e, cents: cents, context: context)
            }
            caps = [:]
        }
    }

    private func saveSetup() { run { try context.save() } }

    private func run(_ action: () throws -> Void) {
        error = nil
        do { try action() } catch { self.error = error.localizedDescription }
    }
}
```

`CategoryPath.resolve(_:in:create:)` renvoie `Category?` pour un chemin « A › B » ; `Money.parse` renvoie des centimes.

- [ ] **Step 3 : vérifier**

Run: `scripts/test.sh -only-testing:MacMoneyTests/ScreenSmokeTests`
Expected: `TESTS OK`.

- [ ] **Step 4 : commit**

```bash
git add MacMoney/Views/Budget/EnvelopesEditorSheet.swift MacMoneyTests/ScreenSmokeTests.swift
git commit -m "Budget : feuille des enveloppes (plafonds, ordre, propositions, réglages de la mise de côté)

Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>"
```

---

### Task 8 : feuille « Mettre de côté »

**Files:**
- Modify (remplacer entièrement): `MacMoney/Views/Budget/SaveAsideSheet.swift`
- Modify: `MacMoneyTests/ScreenSmokeTests.swift`

- [ ] **Step 1 : test de rendu**

```swift
    func testSaveAsideSheetRenders() {
        renderInEveryTheme({ SaveAsideSheet(month: ReportMonth(year: 2026, month: 11), amountCents: 8_420) },
                           size: CGSize(width: 480, height: 300))
    }
```

- [ ] **Step 2 : la feuille**

```swift
import SwiftData
import SwiftUI

/// Feuille « Mettre de côté » : crée le virement du reste du mois vers le livret (montant modifiable).
struct SaveAsideSheet: View {
    var month: ReportMonth
    var amountCents: Int
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Environment(\.theme) private var theme
    @Query(sort: [SortDescriptor(\Account.order), SortDescriptor(\Account.name)]) private var accounts: [Account]
    @State private var amount = ""
    @State private var fromKey = ""
    @State private var toKey = ""
    @State private var error: String?

    var body: some View {
        let p = theme.palette
        let choices = accounts.filter { $0.kind != .loan && !$0.hidden }
        VStack(alignment: .leading, spacing: 12) {
            ThemedTitle(text: "Mettre de côté — \(month.title)")
            Text("Crée un virement non pointé ; faites le vrai virement dans votre banque, la synchronisation le reconnaîtra.")
                .font(theme.font(11)).foregroundStyle(p.registerSecondaryText.color)
                .fixedSize(horizontal: false, vertical: true)
            Grid(alignment: .leading, horizontalSpacing: 10, verticalSpacing: 8) {
                GridRow {
                    Text("Montant")
                    HStack { ThemedField(placeholder: "0,00", text: $amount).frame(width: 120); Text("€") }
                }
                GridRow {
                    Text("Depuis")
                    Picker("", selection: $fromKey) {
                        Text("— à choisir —").tag("")
                        ForEach(choices) { Text($0.name).tag($0.key) }
                    }.labelsHidden().frame(width: 260)
                }
                GridRow {
                    Text("Vers")
                    Picker("", selection: $toKey) {
                        Text("— à choisir —").tag("")
                        ForEach(choices) { Text($0.name).tag($0.key) }
                    }.labelsHidden().frame(width: 260)
                }
                GridRow { Text("Date"); Text(Day.format(Date())) }
            }
            if let error { Text(error).foregroundStyle(p.debit.color).font(theme.font(11)) }
            HStack {
                Spacer()
                Button("Annuler") { dismiss() }.buttonStyle(ThemedButtonStyle()).keyboardShortcut(.cancelAction)
                Button("Valider") { validate() }.buttonStyle(ThemedButtonStyle(prominent: true)).keyboardShortcut(.defaultAction)
                    .disabled(fromKey.isEmpty || toKey.isEmpty)
            }
        }
        .font(theme.bodyFont)
        .foregroundStyle(p.registerText.color)
        .padding(16)
        .frame(width: 480)
        .themedSurface(.inspector)
        .onAppear {
            amount = Money.format(amountCents)
            if let s = try? BudgetStore.setup(context: context) {
                fromKey = s.fromAccountKey ?? ""
                toKey = s.savingsAccountKey ?? ""
            }
        }
    }

    private func validate() {
        guard let cents = Money.parse(amount) else { error = "Montant illisible."; return }
        guard let from = accounts.first(where: { $0.key == fromKey }), let to = accounts.first(where: { $0.key == toKey }) else {
            error = "Choisissez les deux comptes."
            return
        }
        do {
            // Le livret choisi ici devient celui des prochains mois.
            if let s = try? BudgetStore.setup(context: context) { s.fromAccountKey = fromKey; s.savingsAccountKey = toKey }
            try BudgetStore.saveAside(month: month, amountCents: cents, from: from, to: to, date: Date(), context: context)
            dismiss()
        } catch {
            self.error = error.localizedDescription
        }
    }
}
```

- [ ] **Step 3 : vérifier**

Run: `scripts/test.sh -only-testing:MacMoneyTests/ScreenSmokeTests`
Expected: `TESTS OK`.

- [ ] **Step 4 : commit**

```bash
git add MacMoney/Views/Budget/SaveAsideSheet.swift MacMoneyTests/ScreenSmokeTests.swift
git commit -m "Budget : feuille de mise de côté (virement vers le livret)

Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>"
```

---

### Task 9 : carte de l'Accueil

**Files:**
- Create: `MacMoney/Views/Budget/BudgetHomeCard.swift`
- Modify: `MacMoney/Views/Home/HomeView.swift` (paramètre `onOpenBudget`, requête des enveloppes, carte dans `leftColumn`)
- Modify: `MacMoney/Views/MainWindow.swift` (appel de `HomeView`)
- Modify: `MacMoneyTests/ScreenSmokeTests.swift`

- [ ] **Step 1 : test de rendu**

```swift
    func testBudgetHomeCardRenders() {
        let dec = ReportMonth(year: 2026, month: 12)
        let current = Budget.Month(month: dec, lines: [Budget.Line(id: "a", path: ["Courses"], capCents: 30_000, spentCents: 32_000),
                                                       Budget.Line(id: "b", path: ["Horeca"], capCents: 10_000, spentCents: 2_000)])
        let previous = Budget.Month(month: dec.previous, lines: [Budget.Line(id: "a", path: ["Courses"], capCents: 30_000, spentCents: 21_580)])
        renderInEveryTheme({ BudgetHomeCard(current: current, previous: previous, previousToSave: 8_420, onOpen: {}) },
                           size: CGSize(width: 520, height: 160))
    }
```

- [ ] **Step 2 : la carte**

`MacMoney/Views/Budget/BudgetHomeCard.swift` :

```swift
import SwiftUI

/// Accueil : reste du budget du mois, enveloppes dépassées, mise de côté du mois précédent à faire.
struct BudgetHomeCard: View {
    var current: Budget.Month
    var previous: Budget.Month?
    /// Montant à mettre de côté pour le mois précédent (0 : rien à faire ou déjà fait).
    var previousToSave: Int
    var onOpen: () -> Void
    @Environment(\.theme) private var theme

    var body: some View {
        let p = theme.palette
        let over = current.lines.filter { $0.level == .over }
        Button(action: onOpen) {
            ReportCard(title: "Budget de \(current.month.label)") {
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text(current.remainingCents >= 0 ? "Reste \(Money.format(current.remainingCents, currency: true))"
                                                         : "Dépassé de \(Money.format(-current.remainingCents, currency: true))")
                            .fontWeight(.semibold)
                            .foregroundStyle((current.remainingCents >= 0 ? p.credit : p.debit).color)
                        Text("sur \(Money.format(current.capCents, currency: true))").foregroundStyle(p.registerSecondaryText.color)
                        Spacer()
                        Image(systemName: "chevron.right").foregroundStyle(p.registerSecondaryText.color)
                    }
                    if !over.isEmpty {
                        Text("Dépassé : " + over.map { $0.path.last ?? "" }.joined(separator: ", "))
                            .foregroundStyle(p.debit.color)
                    }
                    if let previous, previousToSave > 0 {
                        Text("\(previous.month.title) : \(Money.format(previousToSave, currency: true)) à mettre de côté")
                            .foregroundStyle(p.credit.color)
                    }
                }
                .monospacedDigit()
                .font(theme.font(12)).foregroundStyle(p.registerText.color)
            }
        }
        .buttonStyle(.plain)
    }
}
```

- [ ] **Step 3 : brancher dans l'Accueil**

Dans `HomeView.swift` :

1. Après `var onOpenFixedCharges: () -> Void = {}`, ajouter `var onOpenBudget: () -> Void = {}`.
2. Avec les autres `@Query`, ajouter `@Query private var budgetEnvelopes: [BudgetEnvelope]` et
   `@Query private var budgetSetups: [BudgetSetup]`.
3. Dans `leftColumn`, juste après le bloc `if !fixedCharges.isEmpty, let r = fixedChargesThisYear { … }`, ajouter :

```swift
            if !budgetEnvelopes.isEmpty { budgetCard }
```

4. Ajouter dans `HomeView` :

```swift
    /// Carte Budget : mois en cours, et mois précédent s'il reste quelque chose à mettre de côté.
    @ViewBuilder private var budgetCard: some View {
        let now = ReportMonth(containing: Date())
        let prev = now.previous
        let entries = cache.value("budget.entries") { BudgetSource.entries(context: context) }
        let current = cache.value("budget.home|\(now.id)") { BudgetSource.month(now, entries: entries, context: context) }
        let previous = cache.value("budget.home|\(prev.id)") { BudgetSource.month(prev, entries: entries, context: context) }
        let start = budgetSetups.first.map { ReportMonth(year: $0.startYear, month: $0.startMonth) } ?? now
        let pending = !(prev < start) && ((try? BudgetStore.status(month: prev, context: context)) ?? .none) == .none
        BudgetHomeCard(current: current, previous: previous, previousToSave: pending ? Budget.toSave(previous) : 0,
                       onOpen: onOpenBudget)
    }
```

(`cache` et `context` existent déjà dans `HomeView` : `@Environment(DataCache.self) private var cache`,
`@Environment(\.modelContext) private var context`.)

5. Dans `MainWindow.swift`, dans l'appel `HomeView(…)`, ajouter après `onOpenFixedCharges: { destination = .fixedCharges },` :
   `onOpenBudget: { destination = .budget },`.

- [ ] **Step 4 : vérifier**

Run: `scripts/test.sh -only-testing:MacMoneyTests/ScreenSmokeTests`
Expected: `TESTS OK`.

- [ ] **Step 5 : commit**

```bash
git add MacMoney/Views/Budget/BudgetHomeCard.swift MacMoney/Views/Home/HomeView.swift MacMoney/Views/MainWindow.swift MacMoneyTests/ScreenSmokeTests.swift
git commit -m "Budget : carte de l'Accueil (reste du mois, dépassements, mise de côté à faire)

Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>"
```

---

### Task 10 : aperçu fictif, migration sur copie, version 2.35

**Files:**
- Create: `MacMoneyTests/BudgetPreviewExportTests.swift`
- Modify: `project.yml` (`MARKETING_VERSION: "2.35"`, `CURRENT_PROJECT_VERSION: "52"`), `CHANGELOG.md`

- [ ] **Step 1 : aperçu fictif**

```swift
import SwiftData
import SwiftUI
import XCTest
@testable import MacMoney

/// Aperçu (données fictives) de l'écran Budget, clair et sombre, écrit en PNG dans MM_PREVIEW_OUT ; ignoré sinon.
@MainActor
final class BudgetPreviewExportTests: XCTestCase {
    func testExport() throws {
        guard let out = ProcessInfo.processInfo.environment["MM_PREVIEW_OUT"] else { throw XCTSkip("MM_PREVIEW_OUT non défini") }
        let container = try ModelContainer(for: Schema(SchemaModels.all), configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        let ctx = container.mainContext
        let a = Account(name: "Courant fictif", kind: .checking, order: 0); ctx.insert(a)
        let l = Account(name: "Livret fictif", kind: .savings, order: 1); ctx.insert(l)
        let vivre = MacMoney.Category(name: "Reste à vivre"); ctx.insert(vivre)
        let now = ReportMonth(containing: Date())
        var cats: [MacMoney.Category] = []
        for (name, cap) in [("Courses", 45_000), ("Horeca", 15_000), ("Voiture", 20_000), ("Frais journaliers", 10_000)] {
            let c = MacMoney.Category(name: name, parent: vivre); ctx.insert(c); cats.append(c)
            try BudgetStore.add(category: c, capCents: cap, context: ctx, today: now.previous.start)
        }
        for (i, c) in cats.enumerated() {
            for (m, d, cents) in [(now, 3, -9_000 * (i + 1)), (now, 9, -4_500), (now.previous, 12, -7_000 * (i + 1))] {
                let t = MacMoney.Transaction(account: a, date: Day.make(m.year, m.month, d), payee: "Commerce fictif"); ctx.insert(t)
                t.setSplits([(cents, c, "")])
            }
        }
        try ctx.save()
        let prefs = AppPreferences(defaults: UserDefaults(suiteName: "mm-preview-\(UUID().uuidString)")!)
        for (name, dark, month) in [("budget-clair", false, now), ("budget-sombre", true, now), ("budget-mois-passe", false, now.previous)] {
            let size = CGSize(width: 1000, height: 640)
            let root = BudgetView(initialMonth: month).environment(prefs).environment(DataCache(observe: false))
                .environment(\.theme, ResolvedTheme.make(.ledger, dark: dark)).modelContainer(container)
            let window = NSWindow(contentRect: NSRect(origin: .zero, size: size), styleMask: [.borderless], backing: .buffered, defer: false)
            let host = NSHostingView(rootView: root.frame(width: size.width, height: size.height, alignment: .top))
            window.contentView = host
            window.orderFront(nil)
            host.layoutSubtreeIfNeeded()
            RunLoop.main.run(until: Date().addingTimeInterval(1.0))
            host.layoutSubtreeIfNeeded()
            let rep = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds))
            host.cacheDisplay(in: host.bounds, to: rep)
            window.orderOut(nil)
            try XCTUnwrap(rep.representation(using: .png, properties: [:]))
                .write(to: URL(fileURLWithPath: out).appendingPathComponent("\(name).png"))
        }
    }
}
```

Run (dossier de sortie dans le scratchpad de la session) :
`TEST_RUNNER_MM_PREVIEW_OUT=<dossier> scripts/test.sh -only-testing:MacMoneyTests/BudgetPreviewExportTests`
Expected: `TESTS OK` et trois PNG. Les regarder : barres, couleurs, repère du jour, bandeau du mois passé lisibles en
clair et en sombre ; corriger l'écran si besoin (puis relancer).

- [ ] **Step 2 : migration sur une copie de la base réelle**

```bash
S=<scratchpad>; mkdir -p "$S/budget-data"
sqlite3 ~/Library/Mobile\ Documents/com~apple~CloudDocs/Documents/COMPTES/MacMoney/MacMoney.store ".backup '$S/budget-data/MacMoney.store'"
CONFIGURATION=Release scripts/build.sh
~/Library/Developer/Xcode/DerivedData/MacMoney-cli/Build/Products/Release/MacMoney.app/Contents/MacOS/MacMoney -dataFolderPath "$S/budget-data" &
```

Avant de lancer : `defaults export fr.glecomte.MacMoney "$S/prefs.plist"` (préférences partagées avec l'app
installée) ; après l'essai, quitter l'app puis `defaults import fr.glecomte.MacMoney "$S/prefs.plist"`.
Vérifier : l'app s'ouvre, les comptes ont leurs soldes, l'écran Budget s'affiche (état vide), et
`sqlite3 "$S/budget-data/MacMoney.store" ".tables"` liste `ZBUDGETENVELOPE`, `ZBUDGETSETUP`, `ZBUDGETMONTH`.
Ne rien afficher d'autre que des totaux.

- [ ] **Step 3 : version et journal**

`project.yml` : `MARKETING_VERSION: "2.35"`, `CURRENT_PROJECT_VERSION: "52"`.
`CHANGELOG.md`, sous `# Journal des versions` :

```markdown
## 2.35 — décembre 2026 — Budget à enveloppes

- écran **Budget** (barre latérale) : une enveloppe par catégorie de dépenses du quotidien, plafond mensuel ;
  tuiles plafond / dépensé / reste (avec « par jour jusqu'à la fin du mois »), barre par enveloppe (vert, orange
  à 80 %, rouge au-delà) et repère du rythme régulier ; double-clic : opérations du mois de l'enveloppe ;
- **propositions** à partir des 6 derniers mois (hors charges fixes, crédits, assurances, épargne, impôts,
  revenus), plafond = moyenne arrondie à la dizaine supérieure, à cocher ;
- **fin de mois** : le reste net (dépassements déduits) est proposé en épargne ; « Mettre de côté… » crée le
  virement vers le livret choisi (montant modifiable), « Pas ce mois-ci » sinon ;
- carte **Budget du mois** à l'Accueil.
```

- [ ] **Step 4 : suite complète**

Run: `scripts/test.sh`
Expected: `TESTS OK`.

- [ ] **Step 5 : commit**

```bash
git add project.yml CHANGELOG.md MacMoneyTests/BudgetPreviewExportTests.swift MacMoney
git commit -m "Budget à enveloppes ; version 2.35

Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>"
```

Installation, push, DMG et release : seulement avec l'accord de l'utilisateur.
