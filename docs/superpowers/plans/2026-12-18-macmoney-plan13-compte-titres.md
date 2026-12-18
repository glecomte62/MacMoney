# Compte titres (2.38) Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Suivre les lignes d'un compte Placements (titres EUR/USD) : achats, ventes, dividendes attachés aux
opérations du registre, panneau Portefeuille (quantité, prix de revient moyen, cours, valeur, plus-values), valeur
du compte = espèces + titres.

**Architecture:** Trois modèles SwiftData (`Security`, `SecurityTrade`, `CurrencyRate` — nouvelles tables, migration
légère), calculs purs dans `PortfolioMath`, saisie de la fiche dans `TradeEntry` (pur), accès base dans
`PortfolioStore`. `AccountBalance.current` ajoute la valeur des titres. Vues : `TradeFields` (fiche),
`PortfolioView`, `PortfolioHeaderView`, `SecurityEditorSheet`.

**Tech Stack:** Swift 6, SwiftUI, SwiftData, XCTest ; `scripts/test.sh` (xcodegen + xcodebuild).

Spec : `docs/superpowers/specs/2026-12-18-macmoney-compte-titres-design.md`. Écarts assumés :
1. Le taux actuel EUR→USD est stocké **dans la base** (`CurrencyRate`) et non dans `AppPreferences` : il suit
   les sauvegardes et la base de test (les préférences sont partagées avec l'app installée).
2. Repasser une opération titre en Dépense/Revenu/Virement : pas de boîte de confirmation, un avertissement dans
   la fiche (« Le détail titre sera retiré à l'enregistrement. ») ; « Annuler les modifications » rétablit.
3. Copier/coller une opération titre colle une opération simple (sans détail titre).

Règles du dépôt : données fictives seulement ; projet dans iCloud Drive (chercher les doublons « X 2.swift » après
un gros checkout) ; tests : `scripts/test.sh` (option `-only-testing:MacMoneyTests/<Classe>`).

---

### Task 1: Modèles et schéma

**Files:**
- Modify: `MacMoney/Models/Models.swift` (Account, Transaction, nouvelles classes avant `SchemaModels`, `SchemaModels.all`)
- Test: `MacMoneyTests/PortfolioStoreTests.swift` (créé ici)

- [ ] Test qui échoue : `testModelsPersistAndCascade` — un compte Placements, un `Security` (AAPL, USD), une
  opération avec `SecurityTrade` ; supprimer l'opération supprime le détail ; supprimer le compte supprime le titre.
- [ ] Lancer → échec de compilation.
- [ ] Implémenter :

```swift
enum SecurityTradeKind: String, Codable, CaseIterable { case buy, sell, dividend }

/// Titre (action, ETF) d'un compte Placements ; cours saisi à la main, dans la devise du titre.
@Model final class Security {
    var uid: UUID = UUID()
    var name: String = ""
    var symbol: String = ""
    var isin: String = ""
    /// « EUR » ou « USD ».
    var currency: String = "EUR"
    /// Dernier cours saisi × 1 000 000, devise du titre.
    var priceMicros: Int?
    var priceDate: Date?
    var account: Account?
    @Relationship(deleteRule: .nullify, inverse: \SecurityTrade.security) var trades: [SecurityTrade] = []
    init(name: String, symbol: String, currency: String) { … }
    var label: String { symbol.isEmpty ? name : symbol }
}

/// Détail titre d'une opération du registre (achat, vente, dividende).
@Model final class SecurityTrade {
    var kindRaw: String = SecurityTradeKind.buy.rawValue
    var transaction: Transaction?
    var security: Security?
    var quantityE8: Int = 0          // quantité × 10⁸ ; 0 pour un dividende
    var unitPriceMicros: Int = 0     // prix unitaire × 10⁶ ; dividende : brut total
    var feesMicros: Int = 0          // frais, ou retenue à la source (dividende)
    var fxRateMicros: Int = 1_000_000 // 1 € = x devise, × 10⁶
    var kind: SecurityTradeKind { get set }
    init(kind: SecurityTradeKind) { … }
}

/// Taux de change actuel saisi : 1 € = `ratePerEurMicros` / 10⁶ unités de `currency`.
@Model final class CurrencyRate {
    var currency: String = "USD"
    var ratePerEurMicros: Int = 1_000_000
    var date: Date = Date(timeIntervalSince1970: 0)
    init(currency: String, ratePerEurMicros: Int, date: Date) { … }
}
```

`Account` : `@Relationship(deleteRule: .cascade, inverse: \Security.account) var securities: [Security] = []`.
`Transaction` : `@Relationship(deleteRule: .cascade, inverse: \SecurityTrade.transaction) var securityTrade: SecurityTrade?`.
`SchemaModels.all` : + `Security.self, SecurityTrade.self, CurrencyRate.self`.

- [ ] Tests → OK. Commit « 2.38 : modèles du compte titres ».

### Task 2: `PortfolioMath` (pur)

**Files:** Create `MacMoney/Logic/PortfolioMath.swift`, Test `MacMoneyTests/PortfolioMathTests.swift`.

API :

```swift
enum PortfolioMath {
    struct Trade { var kind: SecurityTradeKind; var date: Date; var order: Int; var quantityE8: Int; var amountCents: Int }
    struct Position: Equatable {
        var quantityE8 = 0, costCents = 0, realizedCents = 0, dividendsCents = 0
        /// Prix de revient moyen par titre, en centimes ; nil si quantité nulle.
        var averageCostCents: Int? { quantityE8 > 0 ? Int((Double(costCents) * 1e8 / Double(quantityE8)).rounded()) : nil }
    }
    static func position(_ trades: [Trade]) -> Position
    /// Quantité détenue juste avant (date, order) : contrôle d'une vente.
    static func quantity(_ trades: [Trade], before date: Date, order: Int) -> Int
    static func valueCents(quantityE8: Int, priceMicros: Int, ratePerEurMicros: Int) -> Int
    static func proposedAmountCents(kind:quantityE8:unitPriceMicros:feesMicros:fxRateMicros:) -> Int
    static func parse(_ text: String, scale: Int) -> Int?     // « 1,5 » scale 8 → 150 000 000
    static func format(_ value: Int, scale: Int, maxFraction: Int) -> String   // séparateur virgule
}
```

Règles : achat → quantité += q, coût += |montant| ; vente → coût vendu = coût × q / quantité avant (tout le coût si
tout vendu), réalisé += montant − coût vendu ; dividende → dividendes += montant. Tri par (date, order).
Montants en `Double` arrondis au centime (`.rounded()`), pour éviter les dépassements d'`Int`.

Tests (`PortfolioMathTests`) : deux achats → prix moyen ; vente partielle → prix moyen inchangé, réalisé ; vente
totale → quantité 0, coût 0 ; dividende ; `valueCents` USD (10 × 200 $ ÷ 1,08 = 1 851,85 €) ; `proposedAmountCents`
achat/vente/dividende avec frais ; `parse`/`format` (virgule, point, « 0,00012345 », refus de « abc » et négatifs).

- [ ] Test qui échoue → implémenter → OK → commit.

### Task 3: `PortfolioStore` (accès base) et valeur du compte

**Files:** Create `MacMoney/Services/PortfolioStore.swift` ; Modify `MacMoney/Logic/AccountBalance.swift` ;
Test `MacMoneyTests/PortfolioStoreTests.swift`.

```swift
@MainActor enum PortfolioStore {
    enum StoreError: LocalizedError { case oversold(available: String), missingSecurity, invalid(String), securityInUse }
    struct Line: Identifiable { id = security uid ; security ; position ; valueCents: Int? ; unrealizedCents: Int? ; priceStale: Bool }
    struct Summary { lines ; securitiesCents (valeur, ou coût si cours manquant) ; unrealizedCents ; missingPrice ; stale }
    static func trades(of: Security) -> [PortfolioMath.Trade]   // opérations réelles seulement
    static func rate(_ currency: String, context: ModelContext?) -> CurrencyRate?   // EUR : nil (taux 1)
    static func rateMicros(_ currency: String, context: ModelContext?) -> Int?
    static func setRate(_ currency: String, micros: Int, date: Date, context: ModelContext) throws
    static func summary(_ account: Account, today: Date = Date()) -> Summary
    static func createSecurity(in account: Account, name:symbol:isin:currency:, context:) throws -> Security
    static func setPrice(_ s: Security, micros: Int, date: Date, context: ModelContext) throws
    static func deleteSecurity(_ s: Security, context: ModelContext) throws   // securityInUse si trades non vide
    static func validate(_ draft: TradeDraft, date: Date, excluding uid: UUID?) throws
    static func apply(_ draft: TradeDraft?, to t: Transaction, context: ModelContext) throws   // nil = retirer
    static func dividendCategory(context: ModelContext) throws -> Category   // « Placements › Dividendes », revenu
}
struct TradeDraft: Equatable { var kind; var security: Security; var quantityE8; var unitPriceMicros; var feesMicros; var fxRateMicros }
```

Cours « périmé » : `priceDate` (ou date du taux USD) de plus de 7 jours.
`AccountBalance.current` : compte `.investment` avec au moins un titre → `fromTransactions + summary.securitiesCents`.
`cleared` inchangé (espèces).

Tests : achat 10 AAPL + cours + taux → `AccountBalance.current` = espèces + valeur ; vente de plus que détenu →
`oversold` ; `apply(nil)` retire le détail ; `deleteSecurity` refusé si utilisé ; `dividendCategory` crée une
catégorie revenu une seule fois ; opération prévue ignorée ; titre sans cours compté à son coût.

- [ ] Test qui échoue → implémenter → OK → commit.

### Task 4: `TradeEntry` (saisie de la fiche, pur)

**Files:** Create `MacMoney/Logic/TradeEntry.swift`, Test `MacMoneyTests/TradeEntryTests.swift`.

```swift
struct TradeEntry: Equatable {
    var kind: SecurityTradeKind
    var securityUID: UUID?
    var quantity = "", price = "", fees = "", rate = ""
    static func from(_ t: SecurityTrade) -> TradeEntry
    func values(currency: String) throws -> (quantityE8: Int, unitPriceMicros: Int, feesMicros: Int, fxRateMicros: Int)
    func proposedAmountCents(currency: String) -> Int?     // nil tant que la saisie est incomplète
    func autoPayee(symbol: String) -> String                // « Achat 3 AAPL », « Vente 1,5 AAPL », « Dividende AAPL »
}
```
Taux ignoré (1) pour un titre en EUR. Erreurs : titre manquant, quantité nulle (achat/vente), prix nul, taux nul.

- [ ] Test qui échoue → implémenter → OK → commit.

### Task 5: Fiche de l'opération

**Files:** Modify `MacMoney/Views/Register/TransactionInspector.swift` ; Create `MacMoney/Views/Portfolio/TradeFields.swift`,
`MacMoney/Views/Portfolio/SecurityEditorSheet.swift`.

- `EntryKind` + `.buy, .sell, .dividend` ; sur un compte Placements, `KindToggle` montre une 2ᵉ rangée « Achat
  titre / Vente titre / Dividende ».
- État `trade: TradeEntry?` / `originalTrade` ; `dirty` tient compte de `trade != originalTrade`.
- Mode titre : la rangée « Catégorie » est remplacée par `TradeFields` (Titre + « Nouveau titre… », Quantité,
  Prix / Brut, Taux si USD, Frais / Retenue). Tout changement recalcule le montant (`proposedAmountCents`) et le
  libellé s'il est vide ou encore celui proposé. Achat/vente : catégorie vide, `countsInReports = false` ;
  dividende : catégorie « Placements › Dividendes », `countsInReports = nil`.
- Enregistrement : `PortfolioStore.validate` avant `TransactionStore.create/update`, puis `PortfolioStore.apply`
  (ou `apply(nil)` si l'opération avait un détail et n'est plus en mode titre).
- `load` : détail présent → mode titre et `TradeEntry.from`.

- [ ] Build + tests existants OK → commit.

### Task 6: Panneau Portefeuille, en-tête, Accueil, garde-fous

**Files:** Create `MacMoney/Views/Portfolio/PortfolioView.swift`, `PortfolioHeaderView.swift` ; Modify
`AccountDetailView.swift`, `HomeView.swift`, `AccountEditorSheet.swift`.

- `AccountDetailView` : compte Placements → `PortfolioHeaderView` (Espèces, Titres, Valeur totale, Plus-value
  latente) + sélecteur « Registre | Portefeuille ».
- `PortfolioView` : champ « 1 € = … $ » + date ; tableau (Titre, Quantité, PRU €, Cours modifiable + date, Devise,
  Valeur €, +/− value € et %, Dividendes €) ; Total + Espèces ; « Titres soldés » repliable avec réalisé ;
  « Nouveau titre… » ; double-clic → feuille des opérations du titre → double-clic → registre (`commands.reveal`).
- Accueil : sous le nom d'un compte Placements, « Titres … · +/− … » et « cours à mettre à jour » si périmé.
- `AccountEditorSheet.save` : refuse de changer le type d'un compte qui a des titres.

- [ ] Aperçu fictif `PortfolioPreviewExportTests` (MM_PREVIEW_OUT, clair/sombre) → images vérifiées → commit.

### Task 7: Version, migration, livraison

- [ ] `project.yml` : `MARKETING_VERSION: "2.38"`, `CURRENT_PROJECT_VERSION` + 1 ; CHANGELOG.
- [ ] Suite complète `scripts/test.sh` OK.
- [ ] Migration : lancer le binaire sur une **copie** de la base (`-dataFolderPath`), vérifier ouverture et
  soldes inchangés. Jamais la vraie base.
- [ ] Commit ; installation / push / release seulement avec l'accord de l'utilisateur.
