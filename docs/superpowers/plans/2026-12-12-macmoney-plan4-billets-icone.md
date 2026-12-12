# Mac Money 2026 — Plan 4 : billets de banque et icône — Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal :** une série de billets originaux « Mac Money » (style Moderne choisi) dessinés en SwiftUI, utilisés sur l'accueil (liasse selon le total, billet froissé si négatif), dans les états vides et les comptes Espèces (en-tête, comptage du portefeuille) ; et l'icône de l'application « Registre et trésor » (registre relié cuir, billet, pièces d'or), avec une variante simplifiée pour 16 et 32 px.

**Architecture :** logique pure testée (`Logic/Banknotes.swift` : couleurs par valeur et par apparence, paliers de la liasse, libellés ; `Logic/WalletCount.swift` : total, écart, encodage) ; un modèle `CashCount` (comptages mémorisés) ; vues dans `Views/Banknotes/` (billet, liasse, billet froissé, état vide, en-tête Espèces, feuille de comptage) ; l'icône est une vue SwiftUI (`Views/AppIcon/AppIconArt.swift`) exportée en PNG par un test lancé par `scripts/make-icon.sh` dans `Assets.xcassets/AppIcon.appiconset`.

**Tech Stack :** Swift 5, SwiftUI (`ImageRenderer`), SwiftData, AppKit, XCTest, XcodeGen. macOS 27, Xcode 27.2.

**Spec :** `docs/superpowers/specs/2026-12-12-macmoney-credits-categories-billets-design.md`, partie C. Planche des propositions : artifact « Mac Money — billets et icône : propositions » (billets B « Moderne », icône 1 « Registre et trésor »).

**Choix précisés :**
- Valeurs 5, 10, 20, 50, 100, 200, 500 ; couleurs (distinctes de l'euro) : 5 sarcelle `2F7F86`, 10 violet `5B3F8C`, 20 vert `3F6B4E`, 50 bordeaux `8C2F39`, 100 bleu nuit `2C4A7A`, 200 ocre `8A6418`, 500 anthracite `3A3A40`.
- Teinte selon le thème : Livre coloré = voile chaud (papier ancien) ; Aqua = reflet brillant ; macOS = sans effet. En apparence sombre, le fond pâle du billet s'assombrit.
- Paliers de la liasse (total des comptes inclus) : 0 = négatif (billet froissé « à découvert ») ; 1 < 1 000 € ; 2 < 5 000 € ; 3 < 20 000 € ; 4 < 100 000 € ; 5 au-delà.
- Comptage du portefeuille : coupures réelles en euros (billets 500 à 5 €, pièces 2 € à 1 centime) ; contrôle seul, aucune opération créée ; chaque comptage est mémorisé avec sa date et le solde du compte à ce moment.
- Comptes Espèces : symbole `banknote.fill` ; les comptes Épargne passent à `dollarsign.circle.fill` (qui était celui des Espèces).

---

## Règles constantes (à respecter à chaque tâche)

- Dépôt (chemin iCloud, toujours entre guillemets) : `"/Users/guillaumelecomte/Library/Mobile Documents/com~apple~CloudDocs/Documents/XCODE/COMPTES95"`, branche `plan1-socle`.
- Tests : `scripts/test.sh` (affiche `TESTS OK`) ; une classe : `scripts/test.sh -only-testing:MacMoneyTests/NomDeLaClasse`. Délai Bash 600000 ms. Échec sans message : lire le `.xcresult` le plus récent de `~/Library/Developer/Xcode/DerivedData/MacMoney-cli/Logs/Test/` avec `xcrun xcresulttool get test-results tests --path …`.
- TDD : test d'abord, le voir échouer, coder, le voir passer, puis la suite complète.
- Données de test **toujours fictives**. Ne jamais lire, ouvrir ni écrire sous `Documents/COMPTES`.
- Commits en français, terminés par `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>`. Jamais de push.
- « unable to type-check this expression in reasonable time » : découper en sous-vues ou fonctions et lire l'erreur réelle qui suit.
- Une action destructrice n'est jamais un bouton mis en avant (`ThemedButtonStyle(prominent: true)` réservé à l'action principale sûre).

## Fichiers

| Fichier | Rôle |
|---|---|
| `MacMoney/Logic/Banknotes.swift` (créé) | valeurs, couleurs, mélange, libellés, numéro de série, paliers, liasse |
| `MacMoney/Logic/WalletCount.swift` (créé) | coupures, total, écart, encodage, libellés |
| `MacMoney/Models/Models.swift` (modifié) | `CashCount`, `Account.cashCounts`, `latestCashCount`, symboles Espèces / Épargne |
| `MacMoney/Theme/ResolvedTheme.swift` (modifié) | `isDark` |
| `MacMoney/Views/Banknotes/BanknoteView.swift` (créé) | un billet, `CrumpledBanknoteView`, `BanknoteStackView` |
| `MacMoney/Views/Banknotes/EmptyStateView.swift` (créé) | état vide illustré |
| `MacMoney/Views/Banknotes/CashViews.swift` (créé) | `CashHeaderView`, `WalletCountSheet`, `CoinView` |
| `MacMoney/Views/Home/HomeView.swift` (modifié) | en-tête liasse, accueil sans compte |
| `MacMoney/Views/Register/AccountDetailView.swift` (modifié) | état vide, en-tête Espèces |
| `MacMoney/Views/AppIcon/AppIconArt.swift` (créé) | dessin de l'icône, export PNG |
| `scripts/make-icon.sh` (créé), `MacMoney/Assets.xcassets/AppIcon.appiconset/*` (générés) | icône |
| Tests | `BanknotesTests`, `WalletCountTests`, `CashCountTests`, `AppIconExportTests`, `ScreenSmokeTests` (ajouts) |

---

### Task 1 : Logique des billets

**Files :**
- Create : `MacMoney/Logic/Banknotes.swift`
- Test : `MacMoneyTests/BanknotesTests.swift`

- [ ] **Step 1 : écrire les tests**

`MacMoneyTests/BanknotesTests.swift` :

```swift
import XCTest
@testable import MacMoney

final class BanknotesTests: XCTestCase {
    func testSeries() {
        XCTAssertEqual(Banknotes.values, [5, 10, 20, 50, 100, 200, 500])
        let mains = Banknotes.values.map(Banknotes.mainColor)
        XCTAssertEqual(Set(mains).count, mains.count, "une couleur par valeur")
        XCTAssertEqual(Banknotes.mainColor(50), 0x8C2F39)
        XCTAssertTrue(Banknotes.values.allSatisfy { !Banknotes.words($0).isEmpty })
        XCTAssertEqual(Banknotes.words(200), "DEUX CENTS")
    }

    func testMix() {
        XCTAssertEqual(Banknotes.mix(0x000000, 0xFFFFFF, 0.5), 0x808080)
        XCTAssertEqual(Banknotes.mix(0x123456, 0xFFFFFF, 0), 0x123456)
        XCTAssertEqual(Banknotes.mix(0x123456, 0xFFFFFF, 1), 0xFFFFFF)
    }

    func testDarkPaleIsDarker() {
        func luminance(_ c: UInt32) -> Int { Int((c >> 16) & 0xFF) + Int((c >> 8) & 0xFF) + Int(c & 0xFF) }
        for v in Banknotes.values {
            XCTAssertLessThan(luminance(Banknotes.colors(v, dark: true).pale), luminance(Banknotes.colors(v, dark: false).pale), "\(v)")
        }
    }

    func testSerial() {
        XCTAssertTrue(Banknotes.serial(50).hasPrefix("MM 0050 "))
        XCTAssertEqual(Banknotes.serial(50), Banknotes.serial(50))
        XCTAssertEqual(Banknotes.serial(50).count, 12)
    }

    func testTiers() {
        XCTAssertEqual(Banknotes.tier(totalCents: -1), 0)
        XCTAssertEqual(Banknotes.tier(totalCents: 0), 1)
        XCTAssertEqual(Banknotes.tier(totalCents: 99_999), 1)
        XCTAssertEqual(Banknotes.tier(totalCents: 100_000), 2)
        XCTAssertEqual(Banknotes.tier(totalCents: 499_999), 2)
        XCTAssertEqual(Banknotes.tier(totalCents: 500_000), 3)
        XCTAssertEqual(Banknotes.tier(totalCents: 1_999_999), 3)
        XCTAssertEqual(Banknotes.tier(totalCents: 2_000_000), 4)
        XCTAssertEqual(Banknotes.tier(totalCents: 9_999_999), 4)
        XCTAssertEqual(Banknotes.tier(totalCents: 10_000_000), 5)
    }

    func testStackValues() {
        XCTAssertEqual(Banknotes.stackValues(tier: 0), [10])
        XCTAssertEqual(Banknotes.stackValues(tier: 1), [10])
        XCTAssertEqual(Banknotes.stackValues(tier: 3), [10, 20, 50])
        XCTAssertEqual(Banknotes.stackValues(tier: 5), [10, 20, 50, 100, 200])
        XCTAssertEqual(Banknotes.stackValues(tier: 9), [10, 20, 50, 100, 200])
    }
}
```

- [ ] **Step 2 : vérifier l'échec**

Run : `scripts/test.sh -only-testing:MacMoneyTests/BanknotesTests` → échec de compilation (`cannot find 'Banknotes'`).

- [ ] **Step 3 : implémenter**

`MacMoney/Logic/Banknotes.swift` :

```swift
import Foundation

/// Billets originaux « Mac Money » (style Moderne) : valeurs, couleurs, libellés, liasse de l'accueil.
enum Banknotes {
    static let values = [5, 10, 20, 50, 100, 200, 500]

    static func mainColor(_ value: Int) -> UInt32 {
        switch value {
        case 5: 0x2F7F86
        case 10: 0x5B3F8C
        case 20: 0x3F6B4E
        case 50: 0x8C2F39
        case 100: 0x2C4A7A
        case 200: 0x8A6418
        case 500: 0x3A3A40
        default: 0x3F6B4E
        }
    }

    static func words(_ value: Int) -> String {
        switch value {
        case 5: "CINQ"
        case 10: "DIX"
        case 20: "VINGT"
        case 50: "CINQUANTE"
        case 100: "CENT"
        case 200: "DEUX CENTS"
        case 500: "CINQ CENTS"
        default: String(value)
        }
    }

    /// Mélange de deux couleurs « 0xRRGGBB » : t = 0 → a, t = 1 → b.
    static func mix(_ a: UInt32, _ b: UInt32, _ t: Double) -> UInt32 {
        func channel(_ shift: UInt32) -> UInt32 {
            let x = Double((a >> shift) & 0xFF), y = Double((b >> shift) & 0xFF)
            return UInt32((x + (y - x) * t).rounded()) << shift
        }
        return channel(16) | channel(8) | channel(0)
    }

    struct Colors: Equatable {
        /// Aplat et textes sur le fond pâle.
        var main: UInt32
        /// Fond du billet.
        var pale: UInt32
    }

    static func colors(_ value: Int, dark: Bool) -> Colors {
        let main = mainColor(value)
        if dark { return Colors(main: mix(main, 0xFFFFFF, 0.18), pale: mix(main, 0x1C1C1E, 0.72)) }
        return Colors(main: main, pale: mix(main, 0xFFFFFF, 0.88))
    }

    /// « MM 0050 3950 » : stable pour une valeur donnée.
    static func serial(_ value: Int) -> String {
        "MM " + String(format: "%04d", value % 10_000) + " " + String(format: "%04d", (value * 7_919 + 1_234) % 10_000)
    }

    /// 0 : total négatif ; puis 1 à 5 selon le total (en centimes).
    static func tier(totalCents: Int) -> Int {
        switch totalCents {
        case ..<0: 0
        case ..<100_000: 1
        case ..<500_000: 2
        case ..<2_000_000: 3
        case ..<10_000_000: 4
        default: 5
        }
    }

    /// Billets de la liasse, du dessous au-dessus.
    static func stackValues(tier: Int) -> [Int] {
        Array([10, 20, 50, 100, 200].prefix(min(max(tier, 1), 5)))
    }
}
```

- [ ] **Step 4 : vérifier le succès**

Run : `scripts/test.sh -only-testing:MacMoneyTests/BanknotesTests` → `TESTS OK`, puis `scripts/test.sh` → `TESTS OK`.

- [ ] **Step 5 : commit**

```bash
git add MacMoney/Logic/Banknotes.swift MacMoneyTests/BanknotesTests.swift
git commit -m "Billets : valeurs, couleurs, paliers de la liasse

Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>"
```

---

### Task 2 : Comptage du portefeuille (logique et modèle)

**Files :**
- Create : `MacMoney/Logic/WalletCount.swift`
- Modify : `MacMoney/Models/Models.swift`
- Test : `MacMoneyTests/WalletCountTests.swift`, `MacMoneyTests/CashCountTests.swift`

- [ ] **Step 1 : écrire les tests**

`MacMoneyTests/WalletCountTests.swift` :

```swift
import XCTest
@testable import MacMoney

final class WalletCountTests: XCTestCase {
    func testDenominations() {
        XCTAssertEqual(WalletCount.notes, [50_000, 20_000, 10_000, 5_000, 2_000, 1_000, 500])
        XCTAssertEqual(WalletCount.coins, [200, 100, 50, 20, 10, 5, 2, 1])
    }

    func testTotal() {
        XCTAssertEqual(WalletCount.total([2_000: 2, 500: 1, 200: 3, 1: 4]), 4_000 + 500 + 600 + 4)
        XCTAssertEqual(WalletCount.total([:]), 0)
        XCTAssertEqual(WalletCount.total([1_000: -3]), 0)   // jamais négatif
    }

    func testEncodeDecode() {
        let counts = [2_000: 2, 500: 1, 50: 0, 1: 4]
        XCTAssertEqual(WalletCount.encode(counts), "2000:2,500:1,1:4")
        XCTAssertEqual(WalletCount.decode("2000:2,500:1,1:4"), [2_000: 2, 500: 1, 1: 4])
        XCTAssertEqual(WalletCount.decode(""), [:])
        XCTAssertEqual(WalletCount.decode("2000:2,abc,7:3,500:-1,100:x"), [2_000: 2])   // inconnus et illisibles ignorés
    }

    func testLabels() {
        XCTAssertEqual(WalletCount.label(50_000), "500\u{00A0}€")
        XCTAssertEqual(WalletCount.label(200), "2\u{00A0}€")
        XCTAssertEqual(WalletCount.label(50), "0,50\u{00A0}€")
    }
}
```

`MacMoneyTests/CashCountTests.swift` :

```swift
import SwiftData
import XCTest
@testable import MacMoney

@MainActor
final class CashCountTests: XCTestCase {
    func testStoredWithAccountAndLatest() throws {
        let container = try ModelContainer(for: Schema(SchemaModels.all),
                                           configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        let ctx = ModelContext(container)
        let cash = Account(name: "Portefeuille fictif", kind: .cash); ctx.insert(cash)
        ctx.insert(CashCount(account: cash, date: Day.make(2027, 1, 5), counts: [2_000: 1], balanceCents: 2_500))
        let last = CashCount(account: cash, date: Day.make(2027, 2, 5), counts: [2_000: 2, 200: 1], balanceCents: 4_000)
        ctx.insert(last)
        try ctx.save()
        XCTAssertEqual(cash.cashCounts.count, 2)
        XCTAssertEqual(cash.latestCashCount?.date, Day.make(2027, 2, 5))
        XCTAssertEqual(last.counts, [2_000: 2, 200: 1])
        XCTAssertEqual(last.totalCents, 4_200)
        XCTAssertEqual(last.differenceCents, 200)
        ctx.delete(cash)
        try ctx.save()
        XCTAssertEqual(try ctx.fetchCount(FetchDescriptor<CashCount>()), 0)
    }

    func testCashSymbol() {
        XCTAssertEqual(AccountKind.cash.symbol, "banknote.fill")
        XCTAssertEqual(AccountKind.savings.symbol, "dollarsign.circle.fill")
    }
}
```

- [ ] **Step 2 : vérifier l'échec**

Run : `scripts/test.sh -only-testing:MacMoneyTests/WalletCountTests` → échec de compilation.

- [ ] **Step 3 : implémenter**

`MacMoney/Logic/WalletCount.swift` :

```swift
import Foundation

/// Comptage des espèces : coupures en centimes, total, encodage « coupure:nombre ».
enum WalletCount {
    static let notes = [50_000, 20_000, 10_000, 5_000, 2_000, 1_000, 500]
    static let coins = [200, 100, 50, 20, 10, 5, 2, 1]
    static var all: [Int] { notes + coins }

    static func total(_ counts: [Int: Int]) -> Int {
        counts.reduce(0) { $0 + $1.key * max(0, $1.value) }
    }

    /// Coupures connues, nombres positifs, de la plus grande à la plus petite.
    static func encode(_ counts: [Int: Int]) -> String {
        all.compactMap { d in (counts[d] ?? 0) > 0 ? "\(d):\(counts[d]!)" : nil }.joined(separator: ",")
    }

    static func decode(_ text: String) -> [Int: Int] {
        var out: [Int: Int] = [:]
        let known = Set(all)
        for part in text.split(separator: ",") {
            let kv = part.split(separator: ":")
            guard kv.count == 2, let d = Int(kv[0]), let n = Int(kv[1]), known.contains(d), n > 0 else { continue }
            out[d] = n
        }
        return out
    }

    /// « 500 € », « 2 € », « 0,50 € ».
    static func label(_ cents: Int) -> String {
        cents % 100 == 0 ? "\(cents / 100)" + Money.nbsp + "€" : Money.format(cents, currency: true)
    }
}
```

Dans `MacMoney/Models/Models.swift` :

1. `AccountKind.symbol` : `case .savings: "dollarsign.circle.fill"` et `case .cash: "banknote.fill"`.
2. Dans `Account`, sous la relation `loanTerms` :

```swift
    /// Comptages du portefeuille (comptes Espèces) ; supprimés avec le compte.
    @Relationship(deleteRule: .cascade, inverse: \CashCount.account) var cashCounts: [CashCount] = []

    var latestCashCount: CashCount? { cashCounts.max { $0.date < $1.date } }
```

3. Après la classe `LoanTerms` :

```swift
/// Comptage des espèces d'un compte, avec le solde du compte au même moment. Contrôle seul.
@Model final class CashCount {
    var account: Account?
    var date: Date = Date(timeIntervalSince1970: 0)
    var countsRaw: String = ""
    var balanceCents: Int = 0

    init(account: Account?, date: Date, counts: [Int: Int], balanceCents: Int) {
        self.account = account
        self.date = date
        self.countsRaw = WalletCount.encode(counts)
        self.balanceCents = balanceCents
    }

    var counts: [Int: Int] {
        get { WalletCount.decode(countsRaw) }
        set { countsRaw = WalletCount.encode(newValue) }
    }

    var totalCents: Int { WalletCount.total(counts) }
    /// Compté − solde du compte : positif = plus d'espèces que prévu.
    var differenceCents: Int { totalCents - balanceCents }
}
```

4. `SchemaModels.all` : ajouter `CashCount.self` en fin de liste.

- [ ] **Step 4 : vérifier le succès**

Run : `scripts/test.sh -only-testing:MacMoneyTests/WalletCountTests`, puis `-only-testing:MacMoneyTests/CashCountTests`, puis `scripts/test.sh` → `TESTS OK`. (Si un test existant attend l'ancien symbole Épargne ou Espèces, le mettre à jour.)

- [ ] **Step 5 : commit**

```bash
git add MacMoney/Logic/WalletCount.swift MacMoney/Models/Models.swift MacMoneyTests/WalletCountTests.swift MacMoneyTests/CashCountTests.swift
git commit -m "Espèces : comptage du portefeuille mémorisé, symbole billet

Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>"
```

---

### Task 3 : Le billet dessiné

**Files :**
- Modify : `MacMoney/Theme/ResolvedTheme.swift`
- Create : `MacMoney/Views/Banknotes/BanknoteView.swift`
- Test : `MacMoneyTests/ScreenSmokeTests.swift` (ajout), `MacMoneyTests/ThemeTests.swift` (ajout)

- [ ] **Step 1 : écrire les tests**

Dans `MacMoneyTests/ThemeTests.swift`, dans la classe :

```swift
    func testIsDark() {
        XCTAssertTrue(ResolvedTheme.make(.ledger, dark: true).isDark)
        XCTAssertFalse(ResolvedTheme.make(.aqua, dark: false).isDark)
    }
```

Dans `MacMoneyTests/ScreenSmokeTests.swift` :

```swift
    func testBanknotesRender() {
        for v in Banknotes.values {
            renderInEveryTheme({ BanknoteView(value: v, width: 230) }, size: CGSize(width: 240, height: 120))
        }
        for tier in 0...5 {
            renderInEveryTheme({ BanknoteStackView(tier: tier, width: 160) }, size: CGSize(width: 220, height: 130))
        }
        renderInEveryTheme({ CrumpledBanknoteView(width: 160) }, size: CGSize(width: 200, height: 130))
    }
```

- [ ] **Step 2 : vérifier l'échec**

Run : `scripts/test.sh -only-testing:MacMoneyTests/ThemeTests` → échec de compilation (`isDark`).

- [ ] **Step 3 : `isDark`**

Dans `MacMoney/Theme/ResolvedTheme.swift`, `struct ResolvedTheme` : ajouter `var isDark: Bool = false` après `alternatingRows`, et dans `make` passer `isDark: dark` à l'initialiseur :

```swift
        return ResolvedTheme(id: id, palette: palette, style: id.style, accent: accent ?? palette.accent,
                             textScale: textScale, density: density, alternatingRows: alternatingRows, isDark: dark)
```

- [ ] **Step 4 : les vues**

`MacMoney/Views/Banknotes/BanknoteView.swift` :

```swift
import SwiftUI

/// Billet « Mac Money » (style Moderne), dessiné à 460 × 230 puis mis à l'échelle de `width`.
struct BanknoteView: View {
    var value: Int
    var width: CGFloat = 230
    @Environment(\.theme) private var theme

    var body: some View {
        let c = Banknotes.colors(value, dark: theme.isDark)
        let main = Color(hex: c.main)
        let big = value >= 100
        ZStack(alignment: .topLeading) {
            Color(hex: c.pale)
            Path { p in
                p.move(to: CGPoint(x: 250, y: 0)); p.addLine(to: CGPoint(x: 460, y: 0))
                p.addLine(to: CGPoint(x: 460, y: 230)); p.addLine(to: CGPoint(x: 150, y: 230)); p.closeSubpath()
            }
            .fill(main)
            Circle().fill(.white.opacity(0.08)).frame(width: 180, height: 180).position(x: 400, y: 40)
            Circle().fill(.white.opacity(0.08)).frame(width: 112, height: 112).position(x: 400, y: 40)
            LinearGradient(colors: [Color(hex: 0xC9E8F2), Color(hex: 0xE9D5F2), Color(hex: 0xF6E6C4), Color(hex: 0xCDEBDD)],
                           startPoint: .top, endPoint: .bottom)
                .frame(width: 22, height: 230).offset(x: 208)
            Text("MAC MONEY").font(.system(size: 14, weight: .bold, design: .rounded)).tracking(3)
                .foregroundStyle(main).offset(x: 28, y: 30)
            Text("\(value)").font(.system(size: big ? 92 : 128, weight: .bold, design: .rounded)).tracking(-4)
                .foregroundStyle(main).offset(x: 20, y: big ? 58 : 34)
            Text("\(Banknotes.words(value)) UNITÉS").font(.system(size: 11, weight: .semibold)).tracking(2)
                .foregroundStyle(main.opacity(0.75)).offset(x: 28, y: 192)
            RoundedRectangle(cornerRadius: 14).strokeBorder(.white, lineWidth: 2.5).frame(width: 66, height: 54).offset(x: 350, y: 148)
            Text("MM").font(.system(size: 24, weight: .bold, design: .rounded)).foregroundStyle(.white)
                .frame(width: 66, height: 54).offset(x: 350, y: 148)
            Text("\(value)").font(.system(size: 26, weight: .bold, design: .rounded)).foregroundStyle(.white)
                .frame(width: 120, alignment: .trailing).offset(x: 312, y: 20)
            Text(Banknotes.serial(value)).font(.system(size: 10, weight: .semibold)).tracking(2)
                .foregroundStyle(.white.opacity(0.85)).offset(x: 260, y: 194)
            VStack(alignment: .leading, spacing: 8) {
                Capsule().fill(.white.opacity(0.35)).frame(width: 70, height: 2)
                Capsule().fill(.white.opacity(0.35)).frame(width: 52, height: 2)
                Capsule().fill(.white.opacity(0.35)).frame(width: 62, height: 2)
            }
            .offset(x: 262, y: 92)
            tint
        }
        .frame(width: 460, height: 230)
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .scaleEffect(width / 460, anchor: .topLeading)
        .frame(width: width, height: width / 2, alignment: .topLeading)
        .accessibilityElement()
        .accessibilityLabel("Billet de \(value) unités Mac Money")
    }

    /// Livre coloré : papier ancien ; Aqua : reflet ; macOS : rien.
    @ViewBuilder private var tint: some View {
        switch theme.id {
        case .ledger: Color(hex: 0xC8A56A).opacity(theme.isDark ? 0.06 : 0.12).blendMode(.multiply)
        case .aqua:
            LinearGradient(colors: [.white.opacity(0.45), .white.opacity(0)], startPoint: .top, endPoint: .center)
        case .modern: Color.clear
        }
    }
}

/// Billet froissé et grisé : total négatif.
struct CrumpledBanknoteView: View {
    var width: CGFloat = 160
    @Environment(\.theme) private var theme

    var body: some View {
        VStack(spacing: 6) {
            BanknoteView(value: 10, width: width)
                .saturation(0.35)
                .overlay {
                    Path { p in
                        let w = width, h = width / 2
                        p.move(to: CGPoint(x: w * 0.30, y: 0)); p.addLine(to: CGPoint(x: w * 0.42, y: h * 0.45)); p.addLine(to: CGPoint(x: w * 0.35, y: h))
                        p.move(to: CGPoint(x: w * 0.68, y: 0)); p.addLine(to: CGPoint(x: w * 0.60, y: h * 0.55)); p.addLine(to: CGPoint(x: w * 0.72, y: h))
                        p.move(to: CGPoint(x: 0, y: h * 0.40)); p.addLine(to: CGPoint(x: w, y: h * 0.58))
                    }
                    .stroke(.black.opacity(0.18), lineWidth: 1.2)
                }
                .rotation3DEffect(.degrees(14), axis: (x: 1, y: -0.4, z: 0))
                .rotationEffect(.degrees(-7))
            Text("à découvert").font(theme.font(11)).foregroundStyle(theme.palette.debit.color)
        }
        .accessibilityElement()
        .accessibilityLabel("Billet froissé : total à découvert")
    }
}

/// Liasse de l'accueil : de 1 à 5 billets selon le palier ; palier 0 → billet froissé.
struct BanknoteStackView: View {
    var tier: Int
    var width: CGFloat = 160

    var body: some View {
        if tier <= 0 {
            CrumpledBanknoteView(width: width)
        } else {
            let values = Banknotes.stackValues(tier: tier)
            ZStack(alignment: .bottomLeading) {
                ForEach(Array(values.enumerated()), id: \.offset) { i, v in
                    BanknoteView(value: v, width: width)
                        .shadow(color: .black.opacity(0.18), radius: 2, y: 1)
                        .rotationEffect(.degrees(Double(i % 2 == 0 ? -1 : 1) * Double(i) * 2.5))
                        .offset(x: CGFloat(i) * 8, y: -CGFloat(i) * 5)
                }
            }
            .frame(width: width + 40, height: width / 2 + 30, alignment: .bottomLeading)
            .accessibilityElement()
            .accessibilityLabel("Liasse de \(values.count) billet\(values.count > 1 ? "s" : "")")
        }
    }
}
```

- [ ] **Step 5 : vérifier le succès**

Run : `scripts/test.sh -only-testing:MacMoneyTests/ThemeTests`, puis `-only-testing:MacMoneyTests/ScreenSmokeTests`, puis `scripts/test.sh` → `TESTS OK`.

- [ ] **Step 6 : commit**

```bash
git add MacMoney/Theme/ResolvedTheme.swift MacMoney/Views/Banknotes/BanknoteView.swift MacMoneyTests/ThemeTests.swift MacMoneyTests/ScreenSmokeTests.swift
git commit -m "Billets : billet dessiné (style Moderne, teinte du thème), liasse, billet froissé

Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>"
```

---

### Task 4 : Accueil et états vides

**Files :**
- Create : `MacMoney/Views/Banknotes/EmptyStateView.swift`
- Modify : `MacMoney/Views/Home/HomeView.swift`, `MacMoney/Views/Register/AccountDetailView.swift`
- Test : `MacMoneyTests/ScreenSmokeTests.swift` (ajout)

- [ ] **Step 1 : écrire le test**

```swift
    func testEmptyStatesAndHomeRender() throws {
        renderInEveryTheme({ EmptyStateView(title: "Aucune opération", message: "⌘N pour saisir la première.", value: 10) },
                           size: CGSize(width: 500, height: 300))
        renderInEveryTheme({ HomeView(onOpenAccount: { _ in }) })
        let ctx = container.mainContext
        let empty = Account(name: "Vide fictif", kind: .checking, order: 9); ctx.insert(empty)
        try ctx.save()
        renderInEveryTheme({ AccountDetailView(account: empty, commands: RegisterCommands()) })
        for a in try ctx.fetch(FetchDescriptor<Account>()) { ctx.delete(a) }
        try ctx.save()
        renderInEveryTheme({ HomeView(onOpenAccount: { _ in }) })   // aucun compte
    }
```

- [ ] **Step 2 : vérifier l'échec**

Run : `scripts/test.sh -only-testing:MacMoneyTests/ScreenSmokeTests` → échec de compilation (`EmptyStateView`).

- [ ] **Step 3 : l'état vide**

`MacMoney/Views/Banknotes/EmptyStateView.swift` :

```swift
import SwiftUI

/// État vide illustré d'un billet.
struct EmptyStateView: View {
    var title: String
    var message: String
    var value: Int = 10
    @Environment(\.theme) private var theme

    var body: some View {
        VStack(spacing: 12) {
            BanknoteView(value: value, width: 150)
                .rotationEffect(.degrees(-6))
                .shadow(color: .black.opacity(0.15), radius: 3, y: 2)
                .accessibilityHidden(true)
            Text(title).font(theme.font(15, weight: .semibold)).foregroundStyle(theme.palette.registerText.color)
            Text(message).font(theme.font(12)).multilineTextAlignment(.center)
                .foregroundStyle(theme.palette.registerSecondaryText.color)
                .frame(maxWidth: 320)
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
```

- [ ] **Step 4 : l'accueil**

Dans `MacMoney/Views/Home/HomeView.swift`, remplacer `ThemedTitle(text: "Soldes au \(Day.format(Date()))")` par :

```swift
                if visible.isEmpty {
                    EmptyStateView(title: "Aucun compte",
                                   message: "Clic droit dans la barre latérale, « Nouveau compte… », ou importez vos données d'iCompta.",
                                   value: 20)
                        .frame(minHeight: 320)
                } else {
                    HStack(alignment: .center, spacing: 24) {
                        BanknoteStackView(tier: Banknotes.tier(totalCents: total), width: 150)
                        VStack(alignment: .leading, spacing: 4) {
                            ThemedTitle(text: "Soldes au \(Day.format(Date()))")
                            Text(Money.format(total, currency: true))
                                .font(theme.font(28, weight: .semibold)).monospacedDigit()
                                .foregroundStyle((total < 0 ? p.debit : p.registerText).color)
                            Text("Total des comptes inclus").font(theme.font(11)).foregroundStyle(p.registerSecondaryText.color)
                        }
                    }
                    .padding(.bottom, 4)
                }
```

et entourer le bloc de la liste des comptes (le `VStack(spacing: 0) { ForEach … Total … }` avec ses modificateurs jusqu'à `.frame(maxWidth: 560)`) et le texte « Cliquez sur un compte… » d'un `if !visible.isEmpty { … }`.

- [ ] **Step 5 : le registre vide**

Dans `MacMoney/Views/Register/AccountDetailView.swift`, dans `registerContent`, ajouter à `RegisterTable(...)` :

```swift
                .overlay {
                    if model.rows.isEmpty {
                        EmptyStateView(title: "Aucune opération",
                                       message: "⌘N (menu « Opérations ») pour saisir la première.",
                                       value: account.kind == .cash ? 5 : 10)
                            .allowsHitTesting(false)
                    }
                }
```

- [ ] **Step 6 : vérifier le succès**

Run : `scripts/test.sh -only-testing:MacMoneyTests/ScreenSmokeTests`, puis `scripts/test.sh` → `TESTS OK`.

- [ ] **Step 7 : commit**

```bash
git add MacMoney/Views/Banknotes/EmptyStateView.swift MacMoney/Views/Home/HomeView.swift MacMoney/Views/Register/AccountDetailView.swift MacMoneyTests/ScreenSmokeTests.swift
git commit -m "Billets : liasse sur l'accueil selon le total, états vides illustrés

Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>"
```

---

### Task 5 : Comptes Espèces : en-tête et comptage

**Files :**
- Create : `MacMoney/Views/Banknotes/CashViews.swift`
- Modify : `MacMoney/Views/Register/AccountDetailView.swift`
- Test : `MacMoneyTests/ScreenSmokeTests.swift` (ajout)

- [ ] **Step 1 : écrire le test**

```swift
    func testCashViewsRender() throws {
        let ctx = container.mainContext
        let cash = Account(name: "Portefeuille fictif", kind: .cash, order: 7); ctx.insert(cash)
        try ctx.save()
        renderInEveryTheme({ CashHeaderView(account: cash, onCount: {}) }, size: CGSize(width: 900, height: 110))
        renderInEveryTheme({ WalletCountSheet(account: cash) }, size: CGSize(width: 620, height: 720))
        ctx.insert(CashCount(account: cash, date: Day.make(2026, 12, 1), counts: [2_000: 1, 200: 2], balanceCents: 2_500))
        try ctx.save()
        renderInEveryTheme({ CashHeaderView(account: cash, onCount: {}) }, size: CGSize(width: 900, height: 110))
        renderInEveryTheme({ AccountDetailView(account: cash, commands: RegisterCommands()) })
        renderInEveryTheme({ CoinView(cents: 50, size: 34) }, size: CGSize(width: 40, height: 40))
    }
```

- [ ] **Step 2 : vérifier l'échec**

Run : `scripts/test.sh -only-testing:MacMoneyTests/ScreenSmokeTests` → échec de compilation.

- [ ] **Step 3 : les vues**

`MacMoney/Views/Banknotes/CashViews.swift` :

```swift
import SwiftData
import SwiftUI

/// Pièce : dorée de 10 centimes à 2 €, cuivrée en dessous.
struct CoinView: View {
    var cents: Int
    var size: CGFloat = 34

    var body: some View {
        let gold = cents >= 10
        ZStack {
            Circle().fill(RadialGradient(colors: gold ? [Color(hex: 0xFFF0B8), Color(hex: 0xD9A62E)] : [Color(hex: 0xF2C29B), Color(hex: 0xA8603A)],
                                         center: UnitPoint(x: 0.35, y: 0.3), startRadius: 1, endRadius: size * 0.7))
            Circle().strokeBorder(Color(hex: gold ? 0xA9741A : 0x7E4428), lineWidth: max(1, size * 0.06))
            Text(cents >= 100 ? "\(cents / 100)" : "\(cents)")
                .font(.system(size: size * 0.36, weight: .bold, design: .rounded))
                .foregroundStyle(Color(hex: gold ? 0x7A520E : 0x5C2E17))
        }
        .frame(width: size, height: size)
        .accessibilityElement()
        .accessibilityLabel("Pièce de \(WalletCount.label(cents))")
    }
}

/// En-tête du registre d'un compte Espèces : illustration, dernier comptage, bouton de comptage.
struct CashHeaderView: View {
    var account: Account
    var onCount: () -> Void
    @Environment(\.theme) private var theme

    var body: some View {
        let p = theme.palette
        HStack(spacing: 16) {
            ZStack(alignment: .bottomTrailing) {
                BanknoteStackView(tier: 2, width: 110)
                HStack(spacing: -8) { CoinView(cents: 200, size: 28); CoinView(cents: 50, size: 24) }.offset(x: 6, y: 4)
            }
            .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text("Espèces").font(theme.font(15, weight: .semibold))
                if let last = account.latestCashCount {
                    Text("Dernier comptage le \(Day.format(last.date)) : \(Money.format(last.totalCents, currency: true))")
                    Text(last.differenceCents == 0 ? "Conforme au solde de ce jour-là."
                         : "Écart avec le solde de ce jour-là : \(Money.format(last.differenceCents, currency: true))")
                        .foregroundStyle((last.differenceCents == 0 ? p.credit : p.debit).color)
                } else {
                    Text("Pas encore de comptage du portefeuille.").foregroundStyle(p.registerSecondaryText.color)
                }
            }
            .font(theme.font(12))
            Spacer()
            Button("Compter le portefeuille…", action: onCount).buttonStyle(ThemedButtonStyle(prominent: true))
        }
        .foregroundStyle(p.registerText.color)
        .padding(.horizontal, 16).padding(.vertical, 10)
        .background(p.paperAlt.color)
    }
}

/// Comptage des billets et pièces : total, écart avec le solde, mémorisé avec sa date. Aucune opération créée.
struct WalletCountSheet: View {
    var account: Account
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Environment(\.theme) private var theme
    @State private var counts: [Int: Int] = [:]
    @State private var error: String?

    var body: some View {
        let p = theme.palette
        let total = WalletCount.total(counts)
        let balance = AccountBalance.current(account)
        let diff = total - balance
        VStack(alignment: .leading, spacing: 10) {
            ThemedTitle(text: "Compter le portefeuille — \(account.name)")
            HStack(alignment: .top, spacing: 24) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Billets").font(theme.font(12, weight: .semibold))
                    ForEach(WalletCount.notes, id: \.self) { d in
                        row(d) { BanknoteView(value: d / 100, width: 64) }
                    }
                }
                VStack(alignment: .leading, spacing: 6) {
                    Text("Pièces").font(theme.font(12, weight: .semibold))
                    ForEach(WalletCount.coins, id: \.self) { d in
                        row(d) { CoinView(cents: d, size: 28).frame(width: 64) }
                    }
                }
            }
            Divider()
            Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 4) {
                GridRow { Text("Compté"); Text(Money.format(total, currency: true)).monospacedDigit().fontWeight(.semibold) }
                GridRow { Text("Solde du compte"); Text(Money.format(balance, currency: true)).monospacedDigit() }
                GridRow {
                    Text("Écart")
                    Text(diff == 0 ? "aucun" : Money.format(diff, currency: true)).monospacedDigit()
                        .foregroundStyle((diff == 0 ? p.credit : p.debit).color)
                }
            }
            Text("Contrôle seulement : aucune opération n'est créée.").font(theme.font(11)).foregroundStyle(p.registerSecondaryText.color)
            if let error { Text(error).foregroundStyle(p.debit.color) }
            HStack {
                Button("Tout remettre à zéro") { counts = [:] }.buttonStyle(ThemedButtonStyle())
                Spacer()
                Button("Annuler") { dismiss() }.keyboardShortcut(.cancelAction).buttonStyle(ThemedButtonStyle())
                Button("Enregistrer le comptage", action: save).keyboardShortcut(.defaultAction)
                    .buttonStyle(ThemedButtonStyle(prominent: true))
            }
        }
        .font(theme.bodyFont)
        .foregroundStyle(p.registerText.color)
        .padding(16).frame(width: 600)
        .themedSurface(.inspector)
        .onAppear { counts = account.latestCashCount?.counts ?? [:] }
    }

    private func row(_ d: Int, @ViewBuilder picture: () -> some View) -> some View {
        HStack(spacing: 8) {
            picture()
            Text(WalletCount.label(d)).frame(width: 56, alignment: .trailing).monospacedDigit()
            Stepper(value: Binding(get: { counts[d] ?? 0 }, set: { counts[d] = max(0, $0) }), in: 0...9_999) {
                Text("× \(counts[d] ?? 0)").monospacedDigit().frame(width: 52, alignment: .leading)
            }
        }
    }

    private func save() {
        context.insert(CashCount(account: account, date: Date(), counts: counts, balanceCents: AccountBalance.current(account)))
        do { try context.save(); dismiss() } catch { context.rollback(); self.error = "Enregistrement impossible : \(error.localizedDescription)" }
    }
}
```

- [ ] **Step 4 : brancher dans le registre**

Dans `MacMoney/Views/Register/AccountDetailView.swift` :
- état : `@State private var countingCash = false` ;
- dans `content`, en tête du `VStack(spacing: 0)` (avant le sélecteur des prêts) :

```swift
            if account.kind == .cash {
                CashHeaderView(account: account, onCount: { countingCash = true })
            }
```

- dans `dialogs(_:)`, ajouter : `.sheet(isPresented: $countingCash) { WalletCountSheet(account: account) }`.

- [ ] **Step 5 : vérifier le succès**

Run : `scripts/test.sh -only-testing:MacMoneyTests/ScreenSmokeTests`, puis `scripts/test.sh` → `TESTS OK`.

- [ ] **Step 6 : commit**

```bash
git add MacMoney/Views/Banknotes/CashViews.swift MacMoney/Views/Register/AccountDetailView.swift MacMoneyTests/ScreenSmokeTests.swift
git commit -m "Espèces : en-tête illustré du registre, comptage des billets et pièces

Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>"
```

---

### Task 6 : Icône de l'application

**Files :**
- Create : `MacMoney/Views/AppIcon/AppIconArt.swift`, `scripts/make-icon.sh`
- Generate : `MacMoney/Assets.xcassets/AppIcon.appiconset/` (10 PNG + `Contents.json`)
- Test : `MacMoneyTests/AppIconExportTests.swift`

- [ ] **Step 1 : écrire les tests**

`MacMoneyTests/AppIconExportTests.swift` :

```swift
import AppKit
import XCTest
@testable import MacMoney

@MainActor
final class AppIconExportTests: XCTestCase {
    func testPNGSizes() throws {
        for size in [16, 32, 128, 1024] {
            let data = try XCTUnwrap(AppIconExport.png(size: size), "\(size)")
            let rep = try XCTUnwrap(NSBitmapImageRep(data: data))
            XCTAssertEqual(rep.pixelsWide, size)
            XCTAssertEqual(rep.pixelsHigh, size)
        }
    }

    func testSlotsCoverTheMacSet() {
        XCTAssertEqual(AppIconExport.slots.count, 10)
        XCTAssertEqual(Set(AppIconExport.slots.map(\.file)).count, 10)
        XCTAssertEqual(AppIconExport.slots.map(\.pixels).max(), 1024)
    }

    /// Lancé par scripts/make-icon.sh (variable MM_ICON_OUT) ; ignoré sinon.
    func testExport() throws {
        guard let out = ProcessInfo.processInfo.environment["MM_ICON_OUT"] else { throw XCTSkip("MM_ICON_OUT non défini") }
        try AppIconExport.write(to: URL(fileURLWithPath: out))
    }
}
```

- [ ] **Step 2 : vérifier l'échec**

Run : `scripts/test.sh -only-testing:MacMoneyTests/AppIconExportTests` → échec de compilation.

- [ ] **Step 3 : le dessin et l'export**

`MacMoney/Views/AppIcon/AppIconArt.swift` :

```swift
import AppKit
import SwiftUI

/// Icône « Registre et trésor », dessinée sur 1024 × 1024 : registre relié cuir, billet glissé dedans,
/// pile de pièces d'or. `simplified` (16 et 32 px) : sans filets ni lettres, formes plus franches.
struct AppIconArt: View {
    var simplified = false

    var body: some View {
        ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: 185, style: .continuous)
                .fill(LinearGradient(colors: [Color(hex: 0xFFF4DC), Color(hex: 0xEBCB92)], startPoint: .top, endPoint: .bottom))
                .frame(width: 824, height: 824).offset(x: 100, y: 100)
            ZStack(alignment: .topLeading) {
                note
                book
                coins
            }
            .compositingGroup()
            .shadow(color: Color(hex: 0x3B1E0E).opacity(0.35), radius: simplified ? 8 : 16, y: simplified ? 8 : 14)
        }
        .frame(width: 1024, height: 1024, alignment: .topLeading)
    }

    private var note: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 14).fill(Color(hex: 0x3F6B4E))
            if !simplified {
                RoundedRectangle(cornerRadius: 8).strokeBorder(Color(hex: 0xCFE3D3), lineWidth: 5).padding(16)
                Circle().strokeBorder(Color(hex: 0xCFE3D3), lineWidth: 6).frame(width: 88, height: 88).offset(x: -75)
                Text("50").font(.system(size: 96, weight: .bold, design: .serif)).foregroundStyle(Color(hex: 0xE6F1E8)).offset(x: 95, y: 6)
            }
        }
        .frame(width: 330, height: simplified ? 220 : 200)
        .rotationEffect(.degrees(-9))
        .offset(x: 380, y: simplified ? 150 : 170)
    }

    private var book: some View {
        ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: 40)
                .fill(LinearGradient(colors: [Color(hex: 0x9A3B26), Color(hex: 0x5E2014)], startPoint: .topLeading, endPoint: .bottomTrailing))
                .frame(width: 540, height: 560)
            RoundedRectangle(cornerRadius: 30).fill(Color(hex: 0x4A160D)).frame(width: 76, height: 560)
            RoundedRectangle(cornerRadius: 6).fill(Color(hex: 0xF6E8C8)).frame(width: 22, height: 500).offset(x: 540, y: 30)
            if simplified {
                RoundedRectangle(cornerRadius: 18).strokeBorder(Color(hex: 0xE8C064), lineWidth: 26)
                    .frame(width: 300, height: 140).offset(x: 142, y: 150)
            } else {
                Rectangle().fill(Color(hex: 0xE8C064)).frame(width: 420, height: 8).offset(x: 102, y: 26)
                Rectangle().fill(Color(hex: 0xE8C064)).frame(width: 420, height: 8).offset(x: 102, y: 526)
                RoundedRectangle(cornerRadius: 16).strokeBorder(Color(hex: 0xE8C064), lineWidth: 10)
                    .frame(width: 300, height: 130).offset(x: 142, y: 150)
                Text("MM").font(.system(size: 96, weight: .bold, design: .serif)).foregroundStyle(Color(hex: 0xE8C064))
                    .frame(width: 300, height: 130).offset(x: 142, y: 150)
            }
        }
        .offset(x: 228, y: 270)
    }

    private var coins: some View {
        let gold = LinearGradient(colors: [Color(hex: 0xFFE9A0), Color(hex: 0xD59A28)], startPoint: .topLeading, endPoint: .bottomTrailing)
        let faces: [CGFloat] = simplified ? [811, 760] : [811, 773, 735]
        return ZStack(alignment: .topLeading) {
            Ellipse().fill(Color(hex: 0xA26A14)).frame(width: 280, height: 88).offset(x: 550, y: 801)
            ForEach(Array(faces.enumerated()), id: \.offset) { i, y in
                let below: CGFloat = i == 0 ? 845 : faces[i - 1]
                Rectangle().fill(Color(hex: i == 0 ? 0xA26A14 : 0xB7801C)).frame(width: 280, height: below - y).offset(x: 550, y: y)
                Ellipse().fill(gold).frame(width: 280, height: 88).offset(x: 550, y: y - 44)
            }
            if !simplified {
                Ellipse().strokeBorder(Color(hex: 0xF9DC7C), lineWidth: 4).frame(width: 280, height: 88).offset(x: 550, y: 691)
                Ellipse().strokeBorder(Color(hex: 0xB7801C), lineWidth: 6).frame(width: 192, height: 56).offset(x: 594, y: 707)
            }
        }
    }
}

@MainActor
enum AppIconExport {
    struct Slot { var pixels: Int; var file: String; var points: String; var scale: String }

    /// Jeu d'icônes macOS (16 à 512 points, 1x et 2x).
    static let slots: [Slot] = [
        .init(pixels: 16, file: "icon_16x16.png", points: "16x16", scale: "1x"),
        .init(pixels: 32, file: "icon_16x16@2x.png", points: "16x16", scale: "2x"),
        .init(pixels: 32, file: "icon_32x32.png", points: "32x32", scale: "1x"),
        .init(pixels: 64, file: "icon_32x32@2x.png", points: "32x32", scale: "2x"),
        .init(pixels: 128, file: "icon_128x128.png", points: "128x128", scale: "1x"),
        .init(pixels: 256, file: "icon_128x128@2x.png", points: "128x128", scale: "2x"),
        .init(pixels: 256, file: "icon_256x256.png", points: "256x256", scale: "1x"),
        .init(pixels: 512, file: "icon_256x256@2x.png", points: "256x256", scale: "2x"),
        .init(pixels: 512, file: "icon_512x512.png", points: "512x512", scale: "1x"),
        .init(pixels: 1024, file: "icon_512x512@2x.png", points: "512x512", scale: "2x"),
    ]

    static func png(size: Int) -> Data? {
        let s = CGFloat(size)
        let art = AppIconArt(simplified: size <= 32)
            .scaleEffect(s / 1024, anchor: .topLeading)
            .frame(width: s, height: s, alignment: .topLeading)
        let renderer = ImageRenderer(content: art)
        renderer.scale = 1
        renderer.proposedSize = ProposedViewSize(width: s, height: s)
        guard let cg = renderer.cgImage else { return nil }
        return NSBitmapImageRep(cgImage: cg).representation(using: .png, properties: [:])
    }

    static func write(to folder: URL) throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        for slot in slots {
            guard let data = png(size: slot.pixels) else { throw CocoaError(.fileWriteUnknown) }
            try data.write(to: folder.appendingPathComponent(slot.file), options: .atomic)
        }
        let images = slots.map { ["filename": $0.file, "idiom": "mac", "scale": $0.scale, "size": $0.points] }
        let json: [String: Any] = ["images": images, "info": ["author": "xcode", "version": 1]]
        let data = try JSONSerialization.data(withJSONObject: json, options: [.prettyPrinted, .sortedKeys])
        try data.write(to: folder.appendingPathComponent("Contents.json"), options: .atomic)
    }
}
```

`scripts/make-icon.sh` (exécutable : `chmod +x`) :

```zsh
#!/bin/zsh
# Régénère l'icône de l'application (PNG + Contents.json) depuis AppIconArt.
set -euo pipefail
cd "$(dirname "$0")/.."
OUT="$PWD/MacMoney/Assets.xcassets/AppIcon.appiconset"
xcodegen generate --quiet
TEST_RUNNER_MM_ICON_OUT="$OUT" xcodebuild test \
  -project MacMoney.xcodeproj -scheme MacMoney -destination 'platform=macOS' \
  -derivedDataPath "$HOME/Library/Developer/Xcode/DerivedData/MacMoney-cli" \
  -quiet -only-testing:MacMoneyTests/AppIconExportTests/testExport
ls -l "$OUT"
echo "ICÔNE OK"
```

- [ ] **Step 4 : vérifier, générer, regarder**

Run : `scripts/test.sh -only-testing:MacMoneyTests/AppIconExportTests` → `TESTS OK` (testExport ignoré).
Run : `scripts/make-icon.sh` → 10 PNG et `Contents.json` dans `AppIcon.appiconset`, `ICÔNE OK`.
Regarder `icon_512x512@2x.png`, `icon_32x32.png` et `icon_16x16.png` (outil Read) : registre, billet et pièces reconnaissables ; à 16 px, les formes restent distinctes. Corriger le dessin si besoin et régénérer.
Run : `scripts/test.sh` → `TESTS OK` ; `scripts/build.sh` doit compiler l'app avec l'icône.

- [ ] **Step 5 : commit**

```bash
git add MacMoney/Views/AppIcon/AppIconArt.swift scripts/make-icon.sh MacMoney/Assets.xcassets/AppIcon.appiconset MacMoneyTests/AppIconExportTests.swift
git commit -m "Icône de l'application « Registre et trésor » (registre cuir, billet, pièces), variante simplifiée en petit

Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>"
```

---

### Task 7 : Documentation, version, essai

**Files :**
- Modify : `project.yml`, `CHANGELOG.md`, `README.md`, `docs/GUIDE-UTILISATEUR.md`, `docs/ARCHITECTURE.md`, `scripts/LISEZ-MOI.txt` (si les scripts y sont listés)

- [ ] **Step 1 : version et documentation**

- `project.yml` : `MARKETING_VERSION: "2.3"`, `CURRENT_PROJECT_VERSION: "4"`.
- `CHANGELOG.md`, en tête sous `# Journal des versions` :

```markdown
## 2.3 — décembre 2026 — Billets et nouvelle icône

- nouvelle icône : un registre relié cuir, un billet glissé dedans et une pile de pièces d'or ;
- série de billets originaux « Mac Money » (5 à 500 unités), teintés selon le thème ;
- accueil : une liasse dont l'épaisseur suit le total des comptes (billet froissé « à découvert »
  si le total est négatif) ;
- registre sans opération et accueil sans compte illustrés ;
- comptes Espèces : symbole billet, en-tête illustré, **comptage du portefeuille** (billets et
  pièces → total et écart avec le solde, mémorisé avec sa date ; aucune opération créée).
```

- `README.md` : après la phrase sur les catégories : « Billets originaux sur l'accueil et dans les comptes Espèces (comptage du portefeuille). »
- `docs/GUIDE-UTILISATEUR.md` : dans « Accueil », ajouter « En tête, une liasse de billets dont l'épaisseur suit le total (cinq paliers : moins de 1 000 €, 5 000 €, 20 000 €, 100 000 €, au-delà) ; si le total est négatif, un billet froissé « à découvert ». » ; puis une section `## Comptes Espèces`, avant `## Catégories` :

```markdown
## Comptes Espèces

Un compte de type **Espèces** affiche en haut de son registre un en-tête illustré avec le dernier
comptage. **Compter le portefeuille…** ouvre la liste des billets (500 € à 5 €) et des pièces (2 € à
1 centime) : indiquez le nombre de chacun ; le total compté, le solde du compte et l'écart s'affichent.
« Enregistrer le comptage » le mémorise avec sa date (le comptage suivant repart de celui-ci). C'est un
contrôle : aucune opération n'est créée ; s'il y a un écart, saisissez vous-même l'opération qui
l'explique.
```

- `docs/ARCHITECTURE.md` : sous `Logic/` ajouter `Banknotes.swift  billets : couleurs, paliers` et `WalletCount.swift  comptage des espèces` ; sous `Views/` ajouter `Banknotes/  billet, liasse, états vides, Espèces` et `AppIcon/  dessin et export de l'icône (scripts/make-icon.sh)` ; dans `scripts/` ajouter `make-icon.sh`.

- [ ] **Step 2 : essai visuel sur données fictives**

Test temporaire **non commité** `MacMoneyTests/ZZEssaiRenduTests.swift` (extension de `ScreenSmokeTests`) : rendus PNG dans `<scratchpad>/rendus/` de `HomeView` (total positif, puis avec un compte très négatif), `BanknoteView` pour les 7 valeurs côte à côte, `CashHeaderView` et `WalletCountSheet` d'un compte Espèces fictif avec un comptage, `EmptyStateView`, dans les six thèmes pour le billet de 50 et en Livre coloré clair et sombre pour le reste. Regarder les images (chiffres lisibles, rien ne déborde du billet, teintes), corriger, puis **supprimer le fichier**.

- [ ] **Step 3 : tests complets et commit**

Run : `scripts/test.sh` → `TESTS OK` ; `git status --short` ne montre pas `ZZEssaiRenduTests.swift`.

```bash
git add project.yml CHANGELOG.md README.md docs/GUIDE-UTILISATEUR.md docs/ARCHITECTURE.md scripts/LISEZ-MOI.txt
git commit -m "Billets et icône : documentation, version 2.3

Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>"
```

- [ ] **Step 4 : installation — seulement avec l'accord de l'utilisateur.**
