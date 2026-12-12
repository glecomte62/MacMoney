# Mac Money 2026 — Plan 2 : comptes de crédit — Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal :** donner aux comptes de type « Prêt » des conditions de prêt (taux fixe, mensualités constantes, assurance), un tableau d'amortissement informatif (onglet, export CSV, impression) et un solde égal à − capital restant dû.

**Architecture :** un module de calcul pur (`Logic/Amortization.swift`, entiers en centimes, taux en millièmes de pour cent) sans SwiftData ni SwiftUI, entièrement testé ; un modèle SwiftData `LoanTerms` relié 1–1 à `Account` (rien d'autre stocké, le tableau est recalculé) ; un point unique de calcul du solde (`Logic/AccountBalance.swift`) que `SidebarModel.balance` délègue, donc barre latérale, accueil et total suivent sans autre changement ; des vues `Views/Loans/` branchées dans `AccountDetailView` et `AccountEditorSheet`.

**Tech Stack :** Swift 5, SwiftUI, SwiftData, AppKit (NSSavePanel, NSPrintOperation), XCTest, XcodeGen. macOS 27, Xcode 27.2.

**Spec :** `docs/superpowers/specs/2026-12-12-macmoney-credits-categories-billets-design.md`, partie A.

**Écart assumé avec la spec :** taux et pourcentages d'assurance stockés en **entiers, millièmes de pour cent** (3,45 % → 3450 ; 0,36 % → 360) au lieu de `Decimal` : calcul exact en entiers, stockage SwiftData sans surprise. Trois décimales maximum à la saisie.

---

## Règles constantes (à respecter à chaque tâche)

- Dépôt (chemin iCloud, toujours entre guillemets) : `"/Users/guillaumelecomte/Library/Mobile Documents/com~apple~CloudDocs/Documents/XCODE/COMPTES95"`.
- Tests : `scripts/test.sh` (XcodeGen + `xcodebuild test -quiet`, affiche `TESTS OK`) ; une classe : `scripts/test.sh -only-testing:MacMoneyTests/NomDeLaClasse`. Délai Bash 600000 ms.
- TDD : test d'abord, le voir échouer, coder, le voir passer, puis la suite complète.
- Données de test **toujours fictives**. Ne jamais lire, ouvrir ni écrire sous `Documents/COMPTES` (données réelles).
- Commits en français, terminés par `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>`. Jamais de push.
- Un seul agent compile à la fois (DerivedData partagé).

## Fichiers

| Fichier | Rôle |
|---|---|
| `MacMoney/Logic/Amortization.swift` (créé) | `Rate`, `InsuranceMode`, `LoanParameters`, `Installment`, `Amortization` (tableau, contrôles, résumé, capital restant dû) |
| `MacMoney/Logic/LoanExport.swift` (créé) | texte CSV du tableau |
| `MacMoney/Logic/LoanTermsForm.swift` (créé) | champs texte de la feuille ↔ `LoanParameters`, messages d'erreur |
| `MacMoney/Logic/AccountBalance.swift` (créé) | solde affiché d'un compte (prêt → − capital restant dû) |
| `MacMoney/Models/Models.swift` (modifié) | modèle `LoanTerms`, relation `Account.loanTerms`, `SchemaModels` |
| `MacMoney/Logic/SidebarModel.swift` (modifié) | `balance` délègue à `AccountBalance.current` |
| `MacMoney/Views/Loans/LoanTermsSheet.swift` (créé) | feuille « Conditions du prêt » |
| `MacMoney/Views/Loans/AmortizationView.swift` (créé) | onglet Amortissement + impression |
| `MacMoney/Views/Register/AccountDetailView.swift` (modifié) | sélecteur « Opérations / Amortissement », cellule capital restant dû |
| `MacMoney/Views/Accounts/AccountEditorSheet.swift` (modifié) | lien « Conditions du prêt… » |
| Tests | `AmortizationTests`, `LoanTermsTests`, `AccountBalanceTests`, `LoanExportTests`, `LoanTermsFormTests`, `ScreenSmokeTests` |

---

### Task 1 : Calcul de l'amortissement

**Files :**
- Create : `MacMoney/Logic/Amortization.swift`
- Test : `MacMoneyTests/AmortizationTests.swift`

Valeurs de référence (calculées hors app, en entiers, arrondi « demi vers le haut » au centime) :
- **Cas vérifiable à la main** : 3 000,00 € à 12 % sur 3 mois, mensualité 1 020,07 € (théorique 1 020,066…). Échéance 1 : intérêts 30,00 (3 000 × 1 %), capital 990,07, reste 2 009,93. Échéance 2 : intérêts 20,10 (2 009,93 × 1 % = 20,0993), capital 999,97, reste 1 009,96. Échéance 3 (dernière, solde) : intérêts 10,10, capital 1 009,96, mensualité 1 020,06, reste 0.
- **Cas immobilier** : 200 000 € à 3,45 % sur 240 mois, mensualité 1 154,79 € (théorique 1 154,787…). Échéance 1 : intérêts 575,00, capital 579,79, reste 199 420,21 ; échéance 2 : intérêts 573,33 ; dernière : mensualité 1 153,92, capital 1 150,61, intérêts 3,31 ; total des intérêts 77 148,73 ; reste après 12 échéances 192 931,43. Assurance 0,36 %/an du capital emprunté : 60,00 par mois, 14 400,00 au total ; 0,36 %/an du capital restant dû : 60,00 puis 59,83, 8 050,34 au total.

- [ ] **Step 1 : écrire les tests**

`MacMoneyTests/AmortizationTests.swift` :

```swift
import XCTest
@testable import MacMoney

final class AmortizationTests: XCTestCase {
    let jan15 = Day.make(2027, 1, 15)

    func params(_ principal: Int, _ rate: Int, _ months: Int, _ pay: Int,
                _ mode: InsuranceMode = .none, _ ins: Int = 0, first: Date? = nil) -> LoanParameters {
        LoanParameters(principalCents: principal, annualRateMillis: rate, months: months,
                       firstDueDate: first ?? jan15, offerPaymentCents: pay, insuranceMode: mode, insuranceValue: ins)
    }

    // MARK: taux

    func testRateParsing() {
        XCTAssertEqual(Rate.parseMillis("3,45"), 3450)
        XCTAssertEqual(Rate.parseMillis(" 3.45 % "), 3450)
        XCTAssertEqual(Rate.parseMillis("0"), 0)
        XCTAssertEqual(Rate.parseMillis("0,36"), 360)
        XCTAssertEqual(Rate.parseMillis("12"), 12000)
        XCTAssertNil(Rate.parseMillis(""))
        XCTAssertNil(Rate.parseMillis("abc"))
        XCTAssertNil(Rate.parseMillis("-1"))
        XCTAssertNil(Rate.parseMillis("3,4567"))
        XCTAssertNil(Rate.parseMillis("3,4,5"))
    }

    func testRateFormatting() {
        XCTAssertEqual(Rate.format(3450), "3,45 %")
        XCTAssertEqual(Rate.format(3000), "3 %")
        XCTAssertEqual(Rate.format(360), "0,36 %")
        XCTAssertEqual(Rate.format(1), "0,001 %")
    }

    // MARK: tableau

    func testHandCheckedThreeMonthLoan() {
        let r = Amortization.schedule(params(300_000, 12_000, 3, 102_007))
        XCTAssertTrue(r.problems.isEmpty)
        XCTAssertEqual(r.installments, [
            Installment(number: 1, date: Day.make(2027, 1, 15), paymentCents: 102_007, principalCents: 99_007,
                        interestCents: 3_000, insuranceCents: 0, remainingCents: 200_993),
            Installment(number: 2, date: Day.make(2027, 2, 15), paymentCents: 102_007, principalCents: 99_997,
                        interestCents: 2_010, insuranceCents: 0, remainingCents: 100_996),
            Installment(number: 3, date: Day.make(2027, 3, 15), paymentCents: 102_006, principalCents: 100_996,
                        interestCents: 1_010, insuranceCents: 0, remainingCents: 0),
        ])
        let s = Amortization.summary(r.installments)
        XCTAssertEqual(s.totalInterestCents, 6_020)
        XCTAssertEqual(s.totalInsuranceCents, 0)
        XCTAssertEqual(s.totalCostCents, 6_020)
        XCTAssertEqual(s.endDate, Day.make(2027, 3, 15))
        XCTAssertEqual(s.firstTotalPaymentCents, 102_007)
    }

    func testMortgageReferenceCase() {
        XCTAssertEqual(Amortization.theoreticalPaymentCents(principalCents: 20_000_000, annualRateMillis: 3_450, months: 240), 115_479)
        let r = Amortization.schedule(params(20_000_000, 3_450, 240, 115_479))
        XCTAssertTrue(r.problems.isEmpty)
        XCTAssertEqual(r.installments.count, 240)
        XCTAssertEqual(r.installments[0].interestCents, 57_500)
        XCTAssertEqual(r.installments[0].principalCents, 57_979)
        XCTAssertEqual(r.installments[0].remainingCents, 19_942_021)
        XCTAssertEqual(r.installments[1].interestCents, 57_333)
        XCTAssertEqual(r.installments[11].remainingCents, 19_293_143)
        let last = r.installments[239]
        XCTAssertEqual(last.paymentCents, 115_392)
        XCTAssertEqual(last.principalCents, 115_061)
        XCTAssertEqual(last.interestCents, 331)
        XCTAssertEqual(last.remainingCents, 0)
        XCTAssertEqual(Amortization.summary(r.installments).totalInterestCents, 7_714_873)
    }

    func testInsuranceModes() {
        let fixed = Amortization.schedule(params(300_000, 12_000, 3, 102_007, .fixed, 2_500)).installments
        XCTAssertEqual(fixed.map(\.insuranceCents), [2_500, 2_500, 2_500])
        XCTAssertEqual(fixed[0].totalCents, 104_507)

        let initial = Amortization.schedule(params(20_000_000, 3_450, 240, 115_479, .percentOfPrincipal, 360)).installments
        XCTAssertEqual(initial[0].insuranceCents, 6_000)
        XCTAssertEqual(Amortization.summary(initial).totalInsuranceCents, 1_440_000)

        let remaining = Amortization.schedule(params(20_000_000, 3_450, 240, 115_479, .percentOfRemaining, 360)).installments
        XCTAssertEqual(remaining[0].insuranceCents, 6_000)
        XCTAssertEqual(remaining[1].insuranceCents, 5_983)
        XCTAssertEqual(Amortization.summary(remaining).totalInsuranceCents, 805_034)
    }

    func testZeroRate() {
        let r = Amortization.schedule(params(1_200_000, 0, 12, 100_000))
        XCTAssertTrue(r.problems.isEmpty)
        XCTAssertEqual(r.installments.count, 12)
        XCTAssertTrue(r.installments.allSatisfy { $0.interestCents == 0 && $0.principalCents == 100_000 })
        XCTAssertEqual(r.installments.last?.remainingCents, 0)
    }

    func testSingleMonth() {
        let r = Amortization.schedule(params(100_000, 0, 1, 100_000))
        XCTAssertEqual(r.installments.count, 1)
        XCTAssertEqual(r.installments[0].remainingCents, 0)
    }

    func testEndOfMonthIsKept() {
        let r = Amortization.schedule(params(300_000, 0, 3, 100_000, first: Day.make(2027, 1, 31)))
        XCTAssertEqual(r.installments.map(\.date), [Day.make(2027, 1, 31), Day.make(2027, 2, 28), Day.make(2027, 3, 31)])
    }

    // MARK: contrôles

    func testPaymentMismatchIsAWarning() {
        let r = Amortization.schedule(params(20_000_000, 3_450, 240, 120_000))
        XCTAssertTrue(r.problems.contains(.paymentMismatch(theoreticalCents: 115_479)))
        XCTAssertTrue(r.isUsable)
        XCTAssertFalse(r.installments.isEmpty)
    }

    func testSmallDifferenceIsAccepted() {
        XCTAssertTrue(Amortization.schedule(params(20_000_000, 3_450, 240, 115_550)).problems.isEmpty)
    }

    func testPaymentNotCoveringInterestIsBlocking() {
        let r = Amortization.schedule(params(20_000_000, 3_450, 240, 57_500))
        XCTAssertEqual(r.problems, [.paymentDoesNotCoverInterest])
        XCTAssertFalse(r.isUsable)
        XCTAssertTrue(r.installments.isEmpty)
    }

    func testInvalidParametersAreBlocking() {
        XCTAssertFalse(Amortization.schedule(params(0, 3_450, 240, 115_479)).isUsable)
        XCTAssertFalse(Amortization.schedule(params(20_000_000, 3_450, 0, 115_479)).isUsable)
        XCTAssertFalse(Amortization.schedule(params(20_000_000, 3_450, 601, 115_479)).isUsable)
        XCTAssertFalse(Amortization.schedule(params(20_000_000, 30_001, 240, 115_479)).isUsable)
        XCTAssertFalse(Amortization.schedule(params(20_000_000, 3_450, 240, 0)).isUsable)
        XCTAssertFalse(Amortization.schedule(params(300_000, 0, 3, 100_000, .fixed, -1)).isUsable)
    }

    func testLoanEndingEarlyIsReported() {
        let r = Amortization.schedule(params(300_000, 0, 3, 200_000))
        XCTAssertEqual(r.installments.map(\.principalCents), [200_000, 100_000])
        XCTAssertEqual(r.installments.last?.remainingCents, 0)
        XCTAssertTrue(r.problems.contains(.endsEarly(months: 2)))
        XCTAssertTrue(r.isUsable)
    }

    func testEveryProblemHasAFrenchMessage() {
        let all: [Amortization.Problem] = [.invalid("x"), .paymentDoesNotCoverInterest,
                                           .paymentMismatch(theoreticalCents: 115_479), .endsEarly(months: 2)]
        XCTAssertTrue(all.allSatisfy { !$0.message.isEmpty })
        XCTAssertTrue(Amortization.Problem.paymentMismatch(theoreticalCents: 115_479).message.contains("1\u{00A0}154,79"))
    }

    // MARK: capital restant dû

    func testRemainingAtDate() {
        let rows = Amortization.schedule(params(20_000_000, 3_450, 240, 115_479)).installments
        XCTAssertEqual(Amortization.remaining(rows, principalCents: 20_000_000, at: Day.make(2027, 1, 14)), 20_000_000)
        XCTAssertEqual(Amortization.remaining(rows, principalCents: 20_000_000, at: Day.make(2027, 1, 15)), 19_942_021)
        XCTAssertEqual(Amortization.remaining(rows, principalCents: 20_000_000, at: Day.make(2027, 12, 20)), 19_293_143)
        XCTAssertEqual(Amortization.remaining(rows, principalCents: 20_000_000, at: Day.make(2047, 1, 1)), 0)
    }

    func testRemainingCountAndCurrentInstallment() {
        let rows = Amortization.schedule(params(300_000, 12_000, 3, 102_007)).installments
        XCTAssertEqual(Amortization.remainingCount(rows, at: Day.make(2027, 1, 1)), 3)
        XCTAssertEqual(Amortization.remainingCount(rows, at: Day.make(2027, 2, 15)), 1)
        XCTAssertEqual(Amortization.currentNumber(rows, at: Day.make(2027, 2, 3)), 2)   // échéance du mois
        XCTAssertEqual(Amortization.currentNumber(rows, at: Day.make(2026, 11, 3)), 1)  // prochaine
        XCTAssertNil(Amortization.currentNumber(rows, at: Day.make(2027, 5, 1)))        // terminé
    }
}
```

- [ ] **Step 2 : vérifier l'échec**

Run : `scripts/test.sh -only-testing:MacMoneyTests/AmortizationTests`
Expected : échec de compilation (`cannot find 'LoanParameters' in scope`).

- [ ] **Step 3 : implémenter**

`MacMoney/Logic/Amortization.swift` :

```swift
import Foundation

/// Taux et pourcentages en millièmes de pour cent : 3,45 % → 3450.
enum Rate {
    static func parseMillis(_ text: String) -> Int? {
        let t = text.replacingOccurrences(of: "%", with: "")
            .filter { !$0.isWhitespace }
            .replacingOccurrences(of: ",", with: ".")
        let parts = t.split(separator: ".", omittingEmptySubsequences: false)
        guard !t.isEmpty, parts.count <= 2,
              parts.allSatisfy({ !$0.isEmpty && $0.allSatisfy { ("0"..."9").contains($0) } }),
              let whole = Int(parts[0]) else { return nil }
        let fraction = parts.count == 2 ? String(parts[1]) : ""
        guard fraction.count <= 3 else { return nil }
        let millis = Int((fraction + String(repeating: "0", count: 3 - fraction.count))) ?? 0
        return whole * 1000 + millis
    }

    static func format(_ millis: Int) -> String {
        var text = "\(millis / 1000)"
        let fraction = millis % 1000
        if fraction != 0 {
            var f = String(format: "%03d", fraction)
            while f.hasSuffix("0") { f.removeLast() }
            text += "," + f
        }
        return text + Money.nbsp + "%"
    }
}

enum InsuranceMode: String, CaseIterable, Codable, Identifiable {
    case none, fixed, percentOfPrincipal, percentOfRemaining
    var id: String { rawValue }
    var label: String {
        switch self {
        case .none: "Aucune"
        case .fixed: "Montant fixe par mois"
        case .percentOfPrincipal: "% par an du capital emprunté"
        case .percentOfRemaining: "% par an du capital restant dû"
        }
    }
}

struct LoanParameters: Equatable {
    var principalCents: Int
    var annualRateMillis: Int
    var months: Int
    var firstDueDate: Date
    /// Mensualité hors assurance indiquée par l'offre de prêt.
    var offerPaymentCents: Int
    var insuranceMode: InsuranceMode = .none
    /// Centimes (montant fixe) ou millièmes de pour cent (pourcentages annuels).
    var insuranceValue: Int = 0
}

struct Installment: Equatable, Identifiable {
    var number: Int
    var date: Date
    /// Mensualité hors assurance (capital + intérêts).
    var paymentCents: Int
    var principalCents: Int
    var interestCents: Int
    var insuranceCents: Int
    /// Capital restant dû après cette échéance.
    var remainingCents: Int
    var id: Int { number }
    var totalCents: Int { paymentCents + insuranceCents }
}

enum Amortization {
    enum Problem: Equatable {
        case invalid(String)
        case paymentDoesNotCoverInterest
        case paymentMismatch(theoreticalCents: Int)
        case endsEarly(months: Int)

        var isBlocking: Bool {
            switch self {
            case .invalid, .paymentDoesNotCoverInterest: true
            case .paymentMismatch, .endsEarly: false
            }
        }

        var message: String {
            switch self {
            case .invalid(let text): text
            case .paymentDoesNotCoverInterest: "La mensualité ne couvre pas les intérêts du premier mois."
            case .paymentMismatch(let t):
                "La mensualité saisie ne correspond pas au taux et à la durée (mensualité théorique : \(Money.format(t, currency: true)))."
            case .endsEarly(let m): "Avec cette mensualité, le prêt est remboursé en \(m) mois."
            }
        }
    }

    struct Result: Equatable {
        var installments: [Installment]
        var problems: [Problem]
        var isUsable: Bool { !problems.contains(where: \.isBlocking) }
    }

    struct Summary: Equatable {
        var totalInterestCents: Int
        var totalInsuranceCents: Int
        var endDate: Date?
        var firstTotalPaymentCents: Int
        var totalCostCents: Int { totalInterestCents + totalInsuranceCents }
    }

    /// Montant × taux annuel (millièmes de %) / 12, arrondi au centime, demi vers le haut. `amount` ≥ 0.
    static func monthly(_ amountCents: Int, rateMillis: Int) -> Int {
        let numerator = amountCents * rateMillis
        let denominator = 1_200_000
        return (2 * numerator + denominator) / (2 * denominator)
    }

    static func theoreticalPaymentCents(principalCents: Int, annualRateMillis: Int, months: Int) -> Int {
        guard months > 0 else { return 0 }
        guard annualRateMillis > 0 else { return Int((Double(principalCents) / Double(months)).rounded()) }
        let r = Double(annualRateMillis) / 1_200_000
        return Int((Double(principalCents) * r / (1 - pow(1 + r, Double(-months)))).rounded())
    }

    static func dueDate(first: Date, number: Int) -> Date {
        Day.normalize(Day.calendar.date(byAdding: .month, value: number - 1, to: Day.normalize(first))!)
    }

    static func schedule(_ p: LoanParameters) -> Result {
        var problems: [Problem] = []
        if p.principalCents <= 0 { problems.append(.invalid("Le capital emprunté doit être positif.")) }
        if !(1...600).contains(p.months) { problems.append(.invalid("La durée doit être comprise entre 1 et 600 mois.")) }
        if !(0...30_000).contains(p.annualRateMillis) { problems.append(.invalid("Le taux doit être compris entre 0 et 30 %.")) }
        if p.offerPaymentCents <= 0 { problems.append(.invalid("La mensualité doit être positive.")) }
        if p.insuranceValue < 0 { problems.append(.invalid("L'assurance ne peut pas être négative.")) }
        guard problems.isEmpty else { return Result(installments: [], problems: problems) }

        if p.months > 1, p.offerPaymentCents <= monthly(p.principalCents, rateMillis: p.annualRateMillis) {
            return Result(installments: [], problems: [.paymentDoesNotCoverInterest])
        }
        let theoretical = theoreticalPaymentCents(principalCents: p.principalCents, annualRateMillis: p.annualRateMillis, months: p.months)
        if abs(theoretical - p.offerPaymentCents) > 100 { problems.append(.paymentMismatch(theoreticalCents: theoretical)) }

        var rows: [Installment] = []
        var remaining = p.principalCents
        for k in 1...p.months {
            let interest = monthly(remaining, rateMillis: p.annualRateMillis)
            let insurance: Int = switch p.insuranceMode {
            case .none: 0
            case .fixed: p.insuranceValue
            case .percentOfPrincipal: monthly(p.principalCents, rateMillis: p.insuranceValue)
            case .percentOfRemaining: monthly(remaining, rateMillis: p.insuranceValue)
            }
            var principal = p.offerPaymentCents - interest
            let isLast = k == p.months || principal >= remaining
            if isLast { principal = remaining }
            remaining -= principal
            rows.append(Installment(number: k, date: dueDate(first: p.firstDueDate, number: k),
                                    paymentCents: principal + interest, principalCents: principal,
                                    interestCents: interest, insuranceCents: insurance, remainingCents: remaining))
            if isLast {
                if k < p.months { problems.append(.endsEarly(months: k)) }
                break
            }
        }
        return Result(installments: rows, problems: problems)
    }

    static func summary(_ rows: [Installment]) -> Summary {
        Summary(totalInterestCents: rows.reduce(0) { $0 + $1.interestCents },
                totalInsuranceCents: rows.reduce(0) { $0 + $1.insuranceCents },
                endDate: rows.last?.date,
                firstTotalPaymentCents: rows.first?.totalCents ?? 0)
    }

    /// Capital restant dû après la dernière échéance passée (date ≤ `date`).
    static func remaining(_ rows: [Installment], principalCents: Int, at date: Date) -> Int {
        let limit = Day.normalize(date)
        return rows.last(where: { $0.date <= limit })?.remainingCents ?? principalCents
    }

    static func remainingCount(_ rows: [Installment], at date: Date) -> Int {
        let limit = Day.normalize(date)
        return rows.filter { $0.date > limit }.count
    }

    /// Échéance du mois de `date`, sinon la prochaine ; nil si le prêt est terminé.
    static func currentNumber(_ rows: [Installment], at date: Date) -> Int? {
        let cal = Day.calendar
        let today = Day.normalize(date)
        if let same = rows.first(where: { cal.isDate($0.date, equalTo: today, toGranularity: .month) }) { return same.number }
        return rows.first(where: { $0.date > today })?.number
    }
}
```

- [ ] **Step 4 : vérifier le succès**

Run : `scripts/test.sh -only-testing:MacMoneyTests/AmortizationTests` → `TESTS OK`, puis `scripts/test.sh` → `TESTS OK`.

- [ ] **Step 5 : commit**

```bash
git add MacMoney/Logic/Amortization.swift MacMoneyTests/AmortizationTests.swift
git commit -m "Crédits : calcul du tableau d'amortissement (taux fixe, mensualité de l'offre, assurance)

Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>"
```

---

### Task 2 : Modèle `LoanTerms`

**Files :**
- Modify : `MacMoney/Models/Models.swift` (classe `Account`, nouvelle classe, `SchemaModels`)
- Test : `MacMoneyTests/LoanTermsTests.swift`

- [ ] **Step 1 : écrire les tests**

```swift
import SwiftData
import XCTest
@testable import MacMoney

@MainActor
final class LoanTermsTests: XCTestCase {
    var ctx: ModelContext!

    override func setUp() async throws {
        let container = try ModelContainer(for: Schema(SchemaModels.all),
                                           configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        ctx = ModelContext(container)
    }

    let sample = LoanParameters(principalCents: 300_000, annualRateMillis: 12_000, months: 3,
                                firstDueDate: Day.make(2027, 1, 15), offerPaymentCents: 102_007,
                                insuranceMode: .percentOfRemaining, insuranceValue: 360)

    func testParametersRoundTrip() throws {
        let loan = Account(name: "Prêt fictif", kind: .loan); ctx.insert(loan)
        let terms = LoanTerms(account: loan, parameters: sample); ctx.insert(terms)
        try ctx.save()
        let fetched = try XCTUnwrap(try ctx.fetch(FetchDescriptor<Account>()).first)
        XCTAssertEqual(fetched.loanTerms?.parameters, sample)
        XCTAssertTrue(fetched.hasLoanSchedule)
    }

    func testUpdatingParameters() throws {
        let loan = Account(name: "Prêt fictif", kind: .loan); ctx.insert(loan)
        let terms = LoanTerms(account: loan, parameters: sample); ctx.insert(terms)
        var changed = sample
        changed.months = 24
        changed.insuranceMode = .none
        terms.parameters = changed
        try ctx.save()
        XCTAssertEqual(loan.loanTerms?.parameters, changed)
    }

    func testDeletingAccountDeletesTerms() throws {
        let loan = Account(name: "Prêt fictif", kind: .loan); ctx.insert(loan)
        ctx.insert(LoanTerms(account: loan, parameters: sample))
        try ctx.save()
        ctx.delete(loan)
        try ctx.save()
        XCTAssertEqual(try ctx.fetchCount(FetchDescriptor<LoanTerms>()), 0)
    }

    func testScheduleOnlyForLoanAccounts() throws {
        let other = Account(name: "Courant fictif", kind: .checking); ctx.insert(other)
        ctx.insert(LoanTerms(account: other, parameters: sample))
        try ctx.save()
        XCTAssertFalse(other.hasLoanSchedule)
        let plain = Account(name: "Prêt sans conditions", kind: .loan); ctx.insert(plain)
        XCTAssertFalse(plain.hasLoanSchedule)
    }
}
```

- [ ] **Step 2 : vérifier l'échec**

Run : `scripts/test.sh -only-testing:MacMoneyTests/LoanTermsTests` → échec de compilation (`cannot find 'LoanTerms'`).

- [ ] **Step 3 : implémenter**

Dans `MacMoney/Models/Models.swift`, dans `Account`, sous `incomingTransferSplits` :

```swift
    /// Conditions de prêt (comptes de type « Prêt ») ; supprimées avec le compte.
    @Relationship(deleteRule: .cascade, inverse: \LoanTerms.account) var loanTerms: LoanTerms?

    /// Vrai si le compte est un prêt dont le tableau d'amortissement est connu.
    var hasLoanSchedule: Bool { kind == .loan && loanTerms != nil }
```

Ajouter la classe (après `Account`) :

```swift
/// Conditions d'un prêt amortissable à taux fixe. Rien d'autre n'est stocké : le tableau est recalculé.
@Model final class LoanTerms {
    var account: Account?
    var principalCents: Int = 0
    /// Millièmes de pour cent : 3,45 % → 3450.
    var annualRateMillis: Int = 0
    var months: Int = 1
    var firstDueDate: Date = Date(timeIntervalSince1970: 0)
    var offerPaymentCents: Int = 0
    var insuranceModeRaw: String = InsuranceMode.none.rawValue
    /// Centimes (montant fixe) ou millièmes de pour cent.
    var insuranceValue: Int = 0

    init(account: Account?, parameters: LoanParameters) {
        self.account = account
        self.parameters = parameters
    }

    var parameters: LoanParameters {
        get {
            LoanParameters(principalCents: principalCents, annualRateMillis: annualRateMillis, months: months,
                           firstDueDate: firstDueDate, offerPaymentCents: offerPaymentCents,
                           insuranceMode: InsuranceMode(rawValue: insuranceModeRaw) ?? .none,
                           insuranceValue: insuranceValue)
        }
        set {
            principalCents = newValue.principalCents
            annualRateMillis = newValue.annualRateMillis
            months = newValue.months
            firstDueDate = Day.normalize(newValue.firstDueDate)
            offerPaymentCents = newValue.offerPaymentCents
            insuranceModeRaw = newValue.insuranceMode.rawValue
            insuranceValue = newValue.insuranceValue
        }
    }
}
```

Dans `SchemaModels.all`, ajouter `LoanTerms.self` en fin de liste.

(Ajout d'un modèle et d'une relation facultative : migration légère automatique de SwiftData, aucune action sur les bases existantes. Si l'initialiseur refuse d'appeler le setter `parameters` avant que toutes les propriétés soient initialisées, affecter les propriétés une par une dans `init`.)

- [ ] **Step 4 : vérifier le succès**

Run : `scripts/test.sh -only-testing:MacMoneyTests/LoanTermsTests` → `TESTS OK`, puis `scripts/test.sh` → `TESTS OK`.

- [ ] **Step 5 : commit**

```bash
git add MacMoney/Models/Models.swift MacMoneyTests/LoanTermsTests.swift
git commit -m "Crédits : conditions de prêt enregistrées avec le compte

Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>"
```

---

### Task 3 : Solde d'un compte de crédit

**Files :**
- Create : `MacMoney/Logic/AccountBalance.swift`
- Modify : `MacMoney/Logic/SidebarModel.swift` (fonction `balance`, lignes ~28-32)
- Test : `MacMoneyTests/AccountBalanceTests.swift`

- [ ] **Step 1 : écrire les tests**

```swift
import SwiftData
import XCTest
@testable import MacMoney

@MainActor
final class AccountBalanceTests: XCTestCase {
    var ctx: ModelContext!
    var food: MacMoney.Category!

    override func setUp() async throws {
        let container = try ModelContainer(for: Schema(SchemaModels.all),
                                           configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        ctx = ModelContext(container)
        food = MacMoney.Category(name: "Alimentation"); ctx.insert(food)
    }

    let terms = LoanParameters(principalCents: 300_000, annualRateMillis: 12_000, months: 3,
                               firstDueDate: Day.make(2027, 1, 15), offerPaymentCents: 102_007)

    func addTransaction(_ account: Account, _ cents: Int, _ date: Date) {
        let t = Transaction(account: account, date: date, payee: "Fictif"); ctx.insert(t)
        t.setSplits([(cents, food, "")])
    }

    func testOrdinaryAccountUsesTransactions() {
        let a = Account(name: "Courant fictif", kind: .checking); ctx.insert(a)
        a.openingBalanceCents = 10_000
        addTransaction(a, -2_500, Day.make(2027, 1, 10))
        addTransaction(a, -1_000, Day.make(2027, 3, 1))
        XCTAssertEqual(AccountBalance.current(a, today: Day.make(2027, 2, 1)), 7_500)
    }

    func testLoanWithoutTermsUsesTransactions() {
        let a = Account(name: "Prêt fictif", kind: .loan); ctx.insert(a)
        a.openingBalanceCents = -300_000
        XCTAssertEqual(AccountBalance.current(a, today: Day.make(2027, 2, 1)), -300_000)
    }

    func testLoanWithTermsShowsRemainingPrincipal() {
        let a = Account(name: "Prêt fictif", kind: .loan); ctx.insert(a)
        ctx.insert(LoanTerms(account: a, parameters: terms))
        addTransaction(a, 999_999, Day.make(2027, 1, 20))   // ignorée : le tableau fait foi
        XCTAssertEqual(AccountBalance.current(a, today: Day.make(2027, 1, 1)), -300_000)
        XCTAssertEqual(AccountBalance.current(a, today: Day.make(2027, 2, 20)), -100_996)
        XCTAssertEqual(AccountBalance.current(a, today: Day.make(2027, 4, 1)), 0)
    }

    func testUnusableTermsFallBackToTransactions() {
        let a = Account(name: "Prêt fictif", kind: .loan); ctx.insert(a)
        a.openingBalanceCents = -5_000
        var bad = terms
        bad.offerPaymentCents = 0
        ctx.insert(LoanTerms(account: a, parameters: bad))
        XCTAssertEqual(AccountBalance.current(a, today: Day.make(2027, 2, 1)), -5_000)
    }

    func testTermsOnNonLoanAccountAreIgnored() {
        let a = Account(name: "Courant fictif", kind: .checking); ctx.insert(a)
        ctx.insert(LoanTerms(account: a, parameters: terms))
        XCTAssertEqual(AccountBalance.current(a, today: Day.make(2027, 2, 1)), 0)
    }

    func testSidebarDelegates() {
        let a = Account(name: "Prêt fictif", kind: .loan); ctx.insert(a)
        ctx.insert(LoanTerms(account: a, parameters: terms))
        XCTAssertEqual(SidebarModel.balance(a, today: Day.make(2027, 2, 20)), -100_996)
    }

    func testRemainingPrincipalHelper() {
        let a = Account(name: "Prêt fictif", kind: .loan); ctx.insert(a)
        XCTAssertNil(AccountBalance.remainingPrincipal(a, today: Day.make(2027, 2, 20)))
        ctx.insert(LoanTerms(account: a, parameters: terms))
        XCTAssertEqual(AccountBalance.remainingPrincipal(a, today: Day.make(2027, 2, 20)), 100_996)
    }
}
```

- [ ] **Step 2 : vérifier l'échec**

Run : `scripts/test.sh -only-testing:MacMoneyTests/AccountBalanceTests` → échec de compilation (`cannot find 'AccountBalance'`).

- [ ] **Step 3 : implémenter**

`MacMoney/Logic/AccountBalance.swift` :

```swift
import Foundation

/// Solde affiché d'un compte : barre latérale, accueil, total.
enum AccountBalance {
    /// Solde initial + opérations jusqu'à aujourd'hui (opérations futures exclues).
    static func fromTransactions(_ account: Account, today: Date = Date()) -> Int {
        let limit = Day.normalize(today)
        return account.openingBalanceCents + account.transactions.reduce(0) { $1.date <= limit ? $0 + $1.amountCents : $0 }
    }

    /// Capital restant dû selon le tableau ; nil si le compte n'a pas de tableau utilisable.
    static func remainingPrincipal(_ account: Account, today: Date = Date()) -> Int? {
        guard account.hasLoanSchedule, let p = account.loanTerms?.parameters else { return nil }
        let result = Amortization.schedule(p)
        guard result.isUsable else { return nil }
        return Amortization.remaining(result.installments, principalCents: p.principalCents, at: today)
    }

    /// Prêt avec tableau : − capital restant dû ; sinon solde des opérations.
    static func current(_ account: Account, today: Date = Date()) -> Int {
        if let remaining = remainingPrincipal(account, today: today) { return -remaining }
        return fromTransactions(account, today: today)
    }
}
```

Dans `MacMoney/Logic/SidebarModel.swift`, remplacer le corps de `balance` :

```swift
    /// Solde affiché (prêts : − capital restant dû). Voir `AccountBalance`.
    static func balance(_ account: Account, today: Date = Date()) -> Int {
        AccountBalance.current(account, today: today)
    }
```

- [ ] **Step 4 : vérifier le succès**

Run : `scripts/test.sh -only-testing:MacMoneyTests/AccountBalanceTests` → `TESTS OK`, puis `scripts/test.sh` → `TESTS OK` (les tests existants de `SidebarModel` doivent passer sans changement).

- [ ] **Step 5 : commit**

```bash
git add MacMoney/Logic/AccountBalance.swift MacMoney/Logic/SidebarModel.swift MacMoneyTests/AccountBalanceTests.swift
git commit -m "Crédits : le solde d'un prêt est le capital restant dû selon le tableau

Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>"
```

---

### Task 4 : Export CSV

**Files :**
- Create : `MacMoney/Logic/LoanExport.swift`
- Test : `MacMoneyTests/LoanExportTests.swift`

Format : UTF-8 avec BOM (Excel et Numbers reconnaissent les accents), séparateur `;`, virgule décimale, pas de séparateur de milliers, dates `JJ/MM/AAAA`, fins de ligne `\n`.

- [ ] **Step 1 : écrire le test**

```swift
import XCTest
@testable import MacMoney

final class LoanExportTests: XCTestCase {
    func testCSV() {
        let p = LoanParameters(principalCents: 300_000, annualRateMillis: 12_000, months: 3,
                               firstDueDate: Day.make(2027, 1, 15), offerPaymentCents: 102_007,
                               insuranceMode: .fixed, insuranceValue: 2_500)
        let rows = Amortization.schedule(p).installments
        let expected = "\u{FEFF}N°;Date;Mensualité;Capital;Intérêts;Assurance;Total;Capital restant dû\n"
            + "1;15/01/2027;1020,07;990,07;30,00;25,00;1045,07;2009,93\n"
            + "2;15/02/2027;1020,07;999,97;20,10;25,00;1045,07;1009,96\n"
            + "3;15/03/2027;1020,06;1009,96;10,10;25,00;1045,06;0,00\n"
        XCTAssertEqual(LoanExport.csv(rows), expected)
    }

    func testPlainAmounts() {
        XCTAssertEqual(LoanExport.plain(0), "0,00")
        XCTAssertEqual(LoanExport.plain(5), "0,05")
        XCTAssertEqual(LoanExport.plain(123_456_789), "1234567,89")
        XCTAssertEqual(LoanExport.plain(-1_050), "-10,50")
    }
}
```

- [ ] **Step 2 : vérifier l'échec**

Run : `scripts/test.sh -only-testing:MacMoneyTests/LoanExportTests` → échec de compilation.

- [ ] **Step 3 : implémenter**

`MacMoney/Logic/LoanExport.swift` :

```swift
import Foundation

enum LoanExport {
    static func plain(_ cents: Int) -> String {
        let sign = cents < 0 ? "-" : ""
        let a = cents.magnitude
        return sign + "\(a / 100)," + String(format: "%02d", Int(a % 100))
    }

    static func date(_ d: Date) -> String {
        let c = Day.calendar.dateComponents([.year, .month, .day], from: d)
        return String(format: "%02d/%02d/%04d", c.day!, c.month!, c.year!)
    }

    static func csv(_ rows: [Installment]) -> String {
        var text = "\u{FEFF}N°;Date;Mensualité;Capital;Intérêts;Assurance;Total;Capital restant dû\n"
        for r in rows {
            text += [String(r.number), date(r.date), plain(r.paymentCents), plain(r.principalCents),
                     plain(r.interestCents), plain(r.insuranceCents), plain(r.totalCents), plain(r.remainingCents)]
                .joined(separator: ";") + "\n"
        }
        return text
    }
}
```

- [ ] **Step 4 : vérifier le succès**

Run : `scripts/test.sh -only-testing:MacMoneyTests/LoanExportTests` → `TESTS OK`.

- [ ] **Step 5 : commit**

```bash
git add MacMoney/Logic/LoanExport.swift MacMoneyTests/LoanExportTests.swift
git commit -m "Crédits : export CSV du tableau d'amortissement

Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>"
```

---

### Task 5 : Feuille « Conditions du prêt »

**Files :**
- Create : `MacMoney/Logic/LoanTermsForm.swift`, `MacMoney/Views/Loans/LoanTermsSheet.swift`
- Test : `MacMoneyTests/LoanTermsFormTests.swift`, `MacMoneyTests/ScreenSmokeTests.swift` (ajout)

- [ ] **Step 1 : écrire les tests**

`MacMoneyTests/LoanTermsFormTests.swift` :

```swift
import XCTest
@testable import MacMoney

final class LoanTermsFormTests: XCTestCase {
    func filled() -> LoanTermsForm {
        var f = LoanTermsForm()
        f.principal = "200 000"
        f.rate = "3,45"
        f.months = "240"
        f.firstDueDate = Day.make(2027, 1, 15)
        f.offerPayment = "1 154,79"
        return f
    }

    func testValidForm() {
        var f = filled()
        f.insuranceMode = .percentOfPrincipal
        f.insurance = "0,36"
        XCTAssertEqual(f.parameters(), .success(LoanParameters(
            principalCents: 20_000_000, annualRateMillis: 3_450, months: 240, firstDueDate: Day.make(2027, 1, 15),
            offerPaymentCents: 115_479, insuranceMode: .percentOfPrincipal, insuranceValue: 360)))
    }

    func testFixedInsuranceIsAnAmount() {
        var f = filled()
        f.insuranceMode = .fixed
        f.insurance = "25,50"
        guard case .success(let p) = f.parameters() else { return XCTFail() }
        XCTAssertEqual(p.insuranceValue, 2_550)
    }

    func testNoInsuranceIgnoresField() {
        var f = filled()
        f.insurance = "n'importe quoi"
        guard case .success(let p) = f.parameters() else { return XCTFail() }
        XCTAssertEqual(p.insuranceMode, .none)
        XCTAssertEqual(p.insuranceValue, 0)
    }

    func testErrorsNameTheField() {
        var f = filled(); f.principal = "abc"
        XCTAssertEqual(f.parameters(), .failure(.init(message: "Capital emprunté illisible.")))
        f = filled(); f.rate = "3,4567"
        XCTAssertEqual(f.parameters(), .failure(.init(message: "Taux illisible (3 décimales au plus).")))
        f = filled(); f.months = "dix"
        XCTAssertEqual(f.parameters(), .failure(.init(message: "Durée illisible (nombre de mois).")))
        f = filled(); f.offerPayment = ""
        XCTAssertEqual(f.parameters(), .failure(.init(message: "Mensualité illisible.")))
        f = filled(); f.insuranceMode = .percentOfRemaining; f.insurance = "x"
        XCTAssertEqual(f.parameters(), .failure(.init(message: "Assurance illisible.")))
    }

    func testRoundTripFromParameters() {
        let p = LoanParameters(principalCents: 20_000_000, annualRateMillis: 3_450, months: 240,
                               firstDueDate: Day.make(2027, 1, 15), offerPaymentCents: 115_479,
                               insuranceMode: .percentOfRemaining, insuranceValue: 360)
        XCTAssertEqual(LoanTermsForm(p).parameters(), .success(p))
        var fixed = p
        fixed.insuranceMode = .fixed
        fixed.insuranceValue = 2_550
        XCTAssertEqual(LoanTermsForm(fixed).parameters(), .success(fixed))
    }
}
```

Dans `MacMoneyTests/ScreenSmokeTests.swift`, ajouter :

```swift
    func testLoanTermsSheetRenders() {
        let ctx = container.mainContext
        let loan = Account(name: "Prêt fictif", kind: .loan, order: 2); ctx.insert(loan)
        try! ctx.save()
        renderInEveryTheme({ LoanTermsSheet(account: loan) }, size: CGSize(width: 520, height: 520))
        ctx.insert(LoanTerms(account: loan, parameters: LoanParameters(
            principalCents: 300_000, annualRateMillis: 12_000, months: 3, firstDueDate: Day.make(2027, 1, 15),
            offerPaymentCents: 102_007)))
        try! ctx.save()
        renderInEveryTheme({ LoanTermsSheet(account: loan) }, size: CGSize(width: 520, height: 520))
    }
```

- [ ] **Step 2 : vérifier l'échec**

Run : `scripts/test.sh -only-testing:MacMoneyTests/LoanTermsFormTests` → échec de compilation.

- [ ] **Step 3 : implémenter le formulaire**

`MacMoney/Logic/LoanTermsForm.swift` :

```swift
import Foundation

/// Champs texte de la feuille « Conditions du prêt ».
struct LoanTermsForm: Equatable {
    struct Failure: Error, Equatable { var message: String }

    var principal = ""
    var rate = ""
    var months = ""
    var firstDueDate = Day.normalize(Date())
    var offerPayment = ""
    var insuranceMode = InsuranceMode.none
    var insurance = ""

    init() {}

    init(_ p: LoanParameters) {
        principal = Money.format(p.principalCents)
        rate = Rate.format(p.annualRateMillis).replacingOccurrences(of: Money.nbsp + "%", with: "")
        months = String(p.months)
        firstDueDate = p.firstDueDate
        offerPayment = Money.format(p.offerPaymentCents)
        insuranceMode = p.insuranceMode
        switch p.insuranceMode {
        case .none: insurance = ""
        case .fixed: insurance = Money.format(p.insuranceValue)
        case .percentOfPrincipal, .percentOfRemaining:
            insurance = Rate.format(p.insuranceValue).replacingOccurrences(of: Money.nbsp + "%", with: "")
        }
    }

    func parameters() -> Result<LoanParameters, Failure> {
        guard let principalCents = Money.parse(principal) else { return .failure(.init(message: "Capital emprunté illisible.")) }
        guard let rateMillis = Rate.parseMillis(rate) else { return .failure(.init(message: "Taux illisible (3 décimales au plus).")) }
        guard let monthCount = Int(months.trimmingCharacters(in: .whitespaces)) else {
            return .failure(.init(message: "Durée illisible (nombre de mois)."))
        }
        guard let payment = Money.parse(offerPayment) else { return .failure(.init(message: "Mensualité illisible.")) }
        let insuranceValue: Int?
        switch insuranceMode {
        case .none: insuranceValue = 0
        case .fixed: insuranceValue = Money.parse(insurance)
        case .percentOfPrincipal, .percentOfRemaining: insuranceValue = Rate.parseMillis(insurance)
        }
        guard let insuranceValue else { return .failure(.init(message: "Assurance illisible.")) }
        return .success(LoanParameters(principalCents: principalCents, annualRateMillis: rateMillis, months: monthCount,
                                       firstDueDate: Day.normalize(firstDueDate), offerPaymentCents: payment,
                                       insuranceMode: insuranceMode, insuranceValue: insuranceValue))
    }
}
```

Run : `scripts/test.sh -only-testing:MacMoneyTests/LoanTermsFormTests` → `TESTS OK`.

- [ ] **Step 4 : implémenter la feuille**

`MacMoney/Views/Loans/LoanTermsSheet.swift` :

```swift
import SwiftData
import SwiftUI

struct LoanTermsSheet: View {
    var account: Account
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Environment(\.theme) private var theme
    @State private var form = LoanTermsForm()
    @State private var error: String?
    @State private var confirmRemove = false

    var body: some View {
        let p = theme.palette
        let parsed = form.parameters()
        let result: Amortization.Result? = (try? parsed.get()).map(Amortization.schedule)
        VStack(alignment: .leading, spacing: 10) {
            ThemedTitle(text: "Conditions du prêt — \(account.name)")
            Grid(alignment: .leading, horizontalSpacing: 10, verticalSpacing: 8) {
                GridRow { Text("Capital emprunté"); ThemedField(placeholder: "200 000,00", text: $form.principal, alignment: .trailing).frame(width: 160) }
                GridRow { Text("Taux nominal annuel (%)"); ThemedField(placeholder: "3,45", text: $form.rate, alignment: .trailing).frame(width: 160) }
                GridRow { Text("Durée (mois)"); ThemedField(placeholder: "240", text: $form.months, alignment: .trailing).frame(width: 160) }
                GridRow {
                    Text("Première échéance")
                    DatePicker("", selection: $form.firstDueDate, displayedComponents: .date).labelsHidden().frame(width: 160)
                }
                GridRow { Text("Mensualité de l'offre (hors assurance)"); ThemedField(placeholder: "1 154,79", text: $form.offerPayment, alignment: .trailing).frame(width: 160) }
                GridRow {
                    Text("Assurance")
                    Picker("", selection: $form.insuranceMode) { ForEach(InsuranceMode.allCases) { Text($0.label).tag($0) } }
                        .labelsHidden().frame(width: 260)
                }
                if form.insuranceMode != .none {
                    GridRow {
                        Text(form.insuranceMode == .fixed ? "Montant par mois" : "Taux annuel (%)")
                        ThemedField(placeholder: form.insuranceMode == .fixed ? "25,00" : "0,36", text: $form.insurance, alignment: .trailing).frame(width: 160)
                    }
                }
            }
            .foregroundStyle(p.registerText.color)

            preview(parsed: parsed, result: result)

            if let error { Text(error).foregroundStyle(p.debit.color) }
            HStack {
                if account.loanTerms != nil {
                    Button("Supprimer les conditions…", role: .destructive) { confirmRemove = true }.buttonStyle(ThemedButtonStyle())
                }
                Spacer()
                Button("Annuler") { dismiss() }.keyboardShortcut(.cancelAction).buttonStyle(ThemedButtonStyle())
                Button("Enregistrer", action: save).keyboardShortcut(.defaultAction)
                    .buttonStyle(ThemedButtonStyle(prominent: true))
                    .disabled(result?.isUsable != true)
            }
        }
        .padding(16)
        .frame(width: 520)
        .themedSurface(.window)
        .onAppear { if let t = account.loanTerms { form = LoanTermsForm(t.parameters) } }
        .confirmationDialog("Supprimer les conditions de ce prêt ?", isPresented: $confirmRemove) {
            Button("Supprimer", role: .destructive, action: remove)
        } message: {
            Text("Le compte reprendra le solde de ses opérations. Les opérations ne sont pas touchées.")
        }
    }

    @ViewBuilder private func preview(parsed: Result<LoanParameters, LoanTermsForm.Failure>, result: Amortization.Result?) -> some View {
        let p = theme.palette
        VStack(alignment: .leading, spacing: 4) {
            switch parsed {
            case .failure(let f):
                Text(f.message).foregroundStyle(p.registerSecondaryText.color)
            case .success(let params):
                let theoretical = Amortization.theoreticalPaymentCents(principalCents: params.principalCents,
                                                                       annualRateMillis: params.annualRateMillis, months: params.months)
                Text("Mensualité théorique : \(Money.format(theoretical, currency: true))")
                if let result {
                    ForEach(Array(result.problems.enumerated()), id: \.offset) { _, problem in
                        Text(problem.message).foregroundStyle((problem.isBlocking ? p.debit : p.registerText).color)
                    }
                    if result.isUsable {
                        let s = Amortization.summary(result.installments)
                        Text("Mensualité avec assurance : \(Money.format(s.firstTotalPaymentCents, currency: true))")
                        Text("Coût total : \(Money.format(s.totalCostCents, currency: true)) (intérêts \(Money.format(s.totalInterestCents, currency: true)), assurance \(Money.format(s.totalInsuranceCents, currency: true)))")
                        if let end = s.endDate { Text("Dernière échéance : \(LoanExport.date(end))") }
                    }
                }
            }
        }
        .font(theme.bodyFont)
        .foregroundStyle(p.registerText.color)
        .padding(8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(p.paperAlt.color)
    }

    private func save() {
        guard case .success(let params) = form.parameters(), Amortization.schedule(params).isUsable else { return }
        if let terms = account.loanTerms {
            terms.parameters = params
        } else {
            context.insert(LoanTerms(account: account, parameters: params))
        }
        do { try context.save(); dismiss() } catch { context.rollback(); self.error = "Enregistrement impossible : \(error.localizedDescription)" }
    }

    private func remove() {
        guard let terms = account.loanTerms else { return }
        context.delete(terms)
        do { try context.save(); dismiss() } catch { context.rollback(); self.error = "Suppression impossible : \(error.localizedDescription)" }
    }
}
```

(Si `themedSurface(.window)` ou `p.paperAlt` portent un autre nom dans `MacMoney/Theme/ThemedComponents.swift` / `ThemePalette.swift`, utiliser le nom existant.)

- [ ] **Step 5 : vérifier le succès**

Run : `scripts/test.sh -only-testing:MacMoneyTests/ScreenSmokeTests` → `TESTS OK`, puis `scripts/test.sh` → `TESTS OK`.

- [ ] **Step 6 : commit**

```bash
git add MacMoney/Logic/LoanTermsForm.swift MacMoney/Views/Loans/LoanTermsSheet.swift MacMoneyTests/LoanTermsFormTests.swift MacMoneyTests/ScreenSmokeTests.swift
git commit -m "Crédits : feuille « Conditions du prêt » avec aperçu de la mensualité et du coût

Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>"
```

---

### Task 6 : Onglet Amortissement

**Files :**
- Create : `MacMoney/Views/Loans/AmortizationView.swift`
- Modify : `MacMoney/Views/Register/AccountDetailView.swift`
- Test : `MacMoneyTests/ScreenSmokeTests.swift` (ajout)

- [ ] **Step 1 : écrire le test**

Dans `MacMoneyTests/ScreenSmokeTests.swift` :

```swift
    func testAmortizationViewRenders() {
        let ctx = container.mainContext
        let loan = Account(name: "Prêt fictif", kind: .loan, order: 3); ctx.insert(loan)
        try! ctx.save()
        renderInEveryTheme({ AmortizationView(account: loan, today: Day.make(2027, 2, 3)) })   // sans conditions
        ctx.insert(LoanTerms(account: loan, parameters: LoanParameters(
            principalCents: 20_000_000, annualRateMillis: 3_450, months: 240, firstDueDate: Day.make(2027, 1, 15),
            offerPaymentCents: 115_479, insuranceMode: .percentOfRemaining, insuranceValue: 360)))
        try! ctx.save()
        renderInEveryTheme({ AmortizationView(account: loan, today: Day.make(2027, 2, 3)) })
        renderInEveryTheme({ AccountDetailView(account: loan, commands: RegisterCommands()) })
        XCTAssertNotNil(ThemedComponentsTests.render(
            AmortizationPrintView(title: "Prêt fictif", rows: Amortization.schedule(loan.loanTerms!.parameters).installments),
            size: CGSize(width: 540, height: 800)))
    }
```

(Si `RegisterCommands()` demande des arguments, reprendre la construction utilisée par `testAccountDetailRenders`.)

- [ ] **Step 2 : vérifier l'échec**

Run : `scripts/test.sh -only-testing:MacMoneyTests/ScreenSmokeTests` → échec de compilation (`cannot find 'AmortizationView'`).

- [ ] **Step 3 : implémenter la vue**

`MacMoney/Views/Loans/AmortizationView.swift` :

```swift
import AppKit
import SwiftData
import SwiftUI
import UniformTypeIdentifiers

struct AmortizationView: View {
    var account: Account
    var today: Date = Date()
    @Environment(\.theme) private var theme
    @State private var editingTerms = false
    @State private var error: String?

    private static let widths: [CGFloat] = [44, 90, 100, 100, 90, 90, 100, 130]
    private static let titles = ["N°", "Date", "Mensualité", "Capital", "Intérêts", "Assurance", "Total", "Restant dû"]

    var body: some View {
        let p = theme.palette
        Group {
            if let terms = account.loanTerms {
                let params = terms.parameters
                let result = Amortization.schedule(params)
                content(params: params, result: result)
            } else {
                VStack(spacing: 12) {
                    Text("Aucune condition de prêt pour ce compte.").font(theme.font(15, weight: .semibold))
                    Text("Saisissez le capital, le taux, la durée et la mensualité de l'offre pour obtenir le tableau d'amortissement.")
                        .multilineTextAlignment(.center).foregroundStyle(p.registerSecondaryText.color)
                    Button("Saisir les conditions du prêt…") { editingTerms = true }.buttonStyle(ThemedButtonStyle(prominent: true))
                }
                .padding(40)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .foregroundStyle(p.registerText.color)
        .background(PaperBackground())
        .sheet(isPresented: $editingTerms) { LoanTermsSheet(account: account) }
        .alert("Erreur", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
            Button("OK") {}
        } message: { Text(error ?? "") }
    }

    @ViewBuilder private func content(params: LoanParameters, result: Amortization.Result) -> some View {
        let p = theme.palette
        let rows = result.installments
        let s = Amortization.summary(rows)
        let current = Amortization.currentNumber(rows, at: today)
        let limit = Day.normalize(today)
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 24) {
                    summaryCell("Mensualité", Money.format(s.firstTotalPaymentCents, currency: true))
                    summaryCell("Capital restant dû", Money.format(Amortization.remaining(rows, principalCents: params.principalCents, at: today), currency: true))
                    summaryCell("Échéances restantes", "\(Amortization.remainingCount(rows, at: today)) / \(rows.count)")
                    summaryCell("Fin", s.endDate.map(LoanExport.date) ?? "—")
                    summaryCell("Coût total", Money.format(s.totalCostCents, currency: true))
                }
                Text("Taux \(Rate.format(params.annualRateMillis)) · intérêts \(Money.format(s.totalInterestCents, currency: true)) · assurance \(Money.format(s.totalInsuranceCents, currency: true))")
                    .foregroundStyle(p.registerSecondaryText.color)
                ForEach(Array(result.problems.enumerated()), id: \.offset) { _, problem in
                    Text(problem.message).foregroundStyle((problem.isBlocking ? p.debit : p.registerText).color)
                }
                HStack {
                    Button("Conditions du prêt…") { editingTerms = true }.buttonStyle(ThemedButtonStyle())
                    Button("Exporter en CSV…") { export(rows) }.buttonStyle(ThemedButtonStyle()).disabled(rows.isEmpty)
                    Button("Imprimer…") { AmortizationPrintView.print(title: account.name, rows: rows) }
                        .buttonStyle(ThemedButtonStyle()).disabled(rows.isEmpty)
                }
            }
            .padding(12)

            header
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach(rows) { r in
                            row(r)
                                .opacity(r.date <= limit && r.number != current ? 0.55 : 1)
                                .background((r.number == current ? theme.accent.color.opacity(0.25)
                                             : (theme.alternatingRows && r.number % 2 == 0 ? p.paperAlt.color : Color.clear)))
                                .id(r.number)
                        }
                    }
                }
                .onAppear { if let current { proxy.scrollTo(current, anchor: .center) } }
            }
        }
    }

    private func summaryCell(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(theme.font(11)).foregroundStyle(theme.palette.registerSecondaryText.color)
            Text(value).font(theme.font(15, weight: .semibold)).monospacedDigit()
        }
    }

    private var header: some View {
        HStack(spacing: 0) {
            ForEach(Self.titles.indices, id: \.self) { i in
                Text(Self.titles[i]).font(theme.font(12, weight: .semibold))
                    .frame(width: Self.widths[i], alignment: i < 2 ? .leading : .trailing)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 12).padding(.vertical, 4)
        .background(theme.palette.paperAlt.color)
    }

    private func row(_ r: Installment) -> some View {
        let values = [String(r.number), LoanExport.date(r.date), Money.format(r.paymentCents), Money.format(r.principalCents),
                      Money.format(r.interestCents), Money.format(r.insuranceCents), Money.format(r.totalCents), Money.format(r.remainingCents)]
        return HStack(spacing: 0) {
            ForEach(values.indices, id: \.self) { i in
                Text(values[i]).monospacedDigit().frame(width: Self.widths[i], alignment: i < 2 ? .leading : .trailing)
            }
            Spacer(minLength: 0)
        }
        .font(theme.bodyFont)
        .padding(.horizontal, 12).padding(.vertical, 2 + theme.rowPadding)
    }

    private func export(_ rows: [Installment]) {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.commaSeparatedText]
        panel.nameFieldStringValue = "Amortissement \(account.name).csv"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do { try LoanExport.csv(rows).write(to: url, atomically: true, encoding: .utf8) }
        catch { self.error = "Export impossible : \(error.localizedDescription)" }
    }
}

/// Version imprimable : noir sur blanc, sans thème.
struct AmortizationPrintView: View {
    var title: String
    var rows: [Installment]

    var body: some View {
        let widths: [CGFloat] = [30, 66, 66, 66, 60, 60, 66, 76]
        let titles = ["N°", "Date", "Mensualité", "Capital", "Intérêts", "Assur.", "Total", "Restant dû"]
        VStack(alignment: .leading, spacing: 2) {
            Text("Tableau d'amortissement — \(title)").font(.system(size: 14, weight: .semibold)).padding(.bottom, 6)
            HStack(spacing: 0) {
                ForEach(titles.indices, id: \.self) { i in
                    Text(titles[i]).font(.system(size: 9, weight: .semibold)).frame(width: widths[i], alignment: i < 2 ? .leading : .trailing)
                }
            }
            ForEach(rows) { r in
                let values = [String(r.number), LoanExport.date(r.date), Money.format(r.paymentCents), Money.format(r.principalCents),
                              Money.format(r.interestCents), Money.format(r.insuranceCents), Money.format(r.totalCents), Money.format(r.remainingCents)]
                HStack(spacing: 0) {
                    ForEach(values.indices, id: \.self) { i in
                        Text(values[i]).font(.system(size: 9)).monospacedDigit().frame(width: widths[i], alignment: i < 2 ? .leading : .trailing)
                    }
                }
            }
        }
        .padding(20)
        .frame(width: 540, alignment: .leading)
        .foregroundStyle(.black)
        .background(.white)
    }

    @MainActor static func print(title: String, rows: [Installment]) {
        let host = NSHostingView(rootView: AmortizationPrintView(title: title, rows: rows))
        host.frame = NSRect(x: 0, y: 0, width: 540, height: 10)
        host.frame.size.height = host.fittingSize.height
        let info = (NSPrintInfo.shared.copy() as? NSPrintInfo) ?? NSPrintInfo()
        info.horizontalPagination = .fit
        info.verticalPagination = .automatic
        info.isVerticallyCentered = false
        NSPrintOperation(view: host, printInfo: info).run()
    }
}
```

- [ ] **Step 4 : brancher dans `AccountDetailView`**

Dans `MacMoney/Views/Register/AccountDetailView.swift` :

1. Ajouter l'état : `@State private var showsAmortization = false`.
2. Envelopper le contenu actuel de `body` : renommer le `VStack(spacing: 0) { … }` actuel en propriété `private var registerContent: some View` (garder tous ses modificateurs attachés au `body` comme aujourd'hui), et écrire le haut de `body` ainsi :

```swift
    var body: some View {
        VStack(spacing: 0) {
            if account.kind == .loan {
                Picker("", selection: $showsAmortization) {
                    Text("Opérations").tag(false)
                    Text("Amortissement").tag(true)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(width: 280)
                .padding(.vertical, 6)
            }
            if showsAmortization && account.kind == .loan {
                AmortizationView(account: account)
            } else {
                registerContent
            }
        }
        // … modificateurs existants inchangés (navigationTitle, searchable, onAppear, onChange, sheets, alerts)
    }
```

3. Dans la barre d'état (`ThemedStatusBar(cells: …)`), ajouter une cellule quand le tableau existe :

```swift
            ThemedStatusBar(cells: [
                "Pointé : \(Money.format(s.cleared, currency: true))",
                "\(s.unclearedCount) à pointer",
                "Aujourd'hui : \(Money.format(s.today, currency: true))",
                "Solde final : \(Money.format(s.final, currency: true))",
            ] + (AccountBalance.remainingPrincipal(account).map { ["Capital restant dû : \(Money.format($0, currency: true))"] } ?? []),
            trailing: …)   // trailing inchangé
```

(`let s = model.summary` passe dans `registerContent`.)

- [ ] **Step 5 : vérifier le succès**

Run : `scripts/test.sh -only-testing:MacMoneyTests/ScreenSmokeTests` → `TESTS OK`, puis `scripts/test.sh` → `TESTS OK`.

- [ ] **Step 6 : commit**

```bash
git add MacMoney/Views/Loans/AmortizationView.swift MacMoney/Views/Register/AccountDetailView.swift MacMoneyTests/ScreenSmokeTests.swift
git commit -m "Crédits : onglet Amortissement (résumé, tableau, export CSV, impression)

Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>"
```

---

### Task 7 : Lien depuis la fiche du compte, documentation, essai

**Files :**
- Modify : `MacMoney/Views/Accounts/AccountEditorSheet.swift`, `README.md`, `CHANGELOG.md`, `docs/GUIDE-UTILISATEUR.md`, `project.yml`

- [ ] **Step 1 : lien « Conditions du prêt… »**

Dans `AccountEditorSheet` :
- état `@State private var editingLoanTerms = false` ;
- dans la `Grid`, après la ligne « Seuil d'alerte » :

```swift
                if kind == .loan, let account {
                    GridRow {
                        Text("Crédit")
                        HStack {
                            Button("Conditions du prêt…") { editingLoanTerms = true }.buttonStyle(ThemedButtonStyle())
                            Text(account.loanTerms == nil ? "non saisies" : "saisies")
                                .foregroundStyle(theme.palette.registerSecondaryText.color)
                        }
                    }
                }
```

- sur la vue racine : `.sheet(isPresented: $editingLoanTerms) { if let account { LoanTermsSheet(account: account) } }`.

(Pour un compte en création, le lien n'apparaît pas : il faut d'abord enregistrer le compte.)

Run : `scripts/test.sh -only-testing:MacMoneyTests/ScreenSmokeTests` → `TESTS OK`.

- [ ] **Step 2 : version et documentation**

- `project.yml` : passer la version `2.0` à `2.1` (`grep -n "2\.0" project.yml` pour trouver la clé de version ; ne pas toucher au numéro de build s'il est séparé, sauf l'incrémenter de 1).
- `CHANGELOG.md`, en tête sous `# Journal des versions` :

```markdown
## 2.1 — décembre 2026 — Comptes de crédit

- conditions de prêt sur les comptes de type « Prêt » : capital, taux fixe, durée, première échéance,
  mensualité de l'offre, assurance (montant fixe ou pourcentage du capital emprunté ou restant dû) ;
- onglet « Amortissement » : résumé (mensualité, capital restant dû, échéances restantes, fin, coût
  total) et tableau complet, échéance du mois mise en évidence ; export CSV et impression ;
- le solde d'un prêt dont les conditions sont saisies est le capital restant dû à la date du jour
  (barre latérale, accueil, total).
```

- `README.md` : une phrase dans la description : « Comptes de crédit : tableau d'amortissement (taux fixe, assurance), solde égal au capital restant dû. »
- `docs/GUIDE-UTILISATEUR.md` : section « Comptes de crédit » (saisir les conditions depuis l'onglet Amortissement ou la fiche du compte ; mensualité de l'offre et arrondi reporté sur la dernière échéance ; avertissement si la mensualité ne correspond pas au taux ; solde = capital restant dû ; export et impression ; les prélèvements se saisissent comme avant dans le compte courant).

- [ ] **Step 3 : essai manuel sur données fictives**

```bash
ESSAI=/private/tmp/claude-501/s/427033927295/scratchpad/mm-credit
rm -rf "$ESSAI"; mkdir -p "$ESSAI"
```

Créer dans ce dossier une base fictive contenant un compte courant et un compte « Prêt immobilier fictif » (type Prêt), par un test temporaire non commité (même méthode que l'essai de la tâche 15 du plan 1 : `ModelContainer` sur `"$ESSAI/MacMoney.store"`), **ou** en créant les comptes à la main dans l'app. Puis :

```bash
defaults write fr.glecomte.MacMoney dataFolderPath "$ESSAI"
scripts/build.sh && open "$HOME/Library/Developer/Xcode/DerivedData/MacMoney-cli/Build/Products/Debug/MacMoney.app"
```

Vérifier : saisir 200 000 / 3,45 / 240 / première échéance / 1 154,79 / assurance 0,36 % du capital emprunté → aperçu « Mensualité avec assurance : 1 214,79 € » ; enregistrer → onglet Amortissement, 240 lignes, échéance du mois en évidence ; le solde du compte dans la barre latérale et l'accueil vaut − capital restant dû ; export CSV lisible dans Numbers ; impression (aperçu) paginée. Capture de la fenêtre seule dans le scratchpad.

Nettoyer : `osascript -e 'quit app "MacMoney"'`, `defaults delete fr.glecomte.MacMoney dataFolderPath`, `rm -rf "$ESSAI"`.

- [ ] **Step 4 : tests complets et commit**

Run : `scripts/test.sh` → `TESTS OK`.

```bash
git add MacMoney/Views/Accounts/AccountEditorSheet.swift README.md CHANGELOG.md docs/GUIDE-UTILISATEUR.md project.yml
git commit -m "Crédits : lien depuis la fiche du compte, documentation, version 2.1

Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>"
```

- [ ] **Step 5 : installation — seulement avec l'accord de l'utilisateur.**
