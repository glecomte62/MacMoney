# Plans de paiement (2.36) Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Module « Plans de paiement » : mensualités datées et modifiables, chacune une opération prévue dans le compte
choisi, répartition du reste, clôture anticipée, rapprochement des débits bancaires avec les opérations prévues.

**Architecture:** Deux modèles SwiftData (`PaymentPlan`, `PaymentPlanInstallment`, nouvelles tables = migration légère),
calculs purs dans `PaymentPlanMath`, actions en base dans `PaymentPlanStore` (sur `TransactionStore`), écran
`PaymentPlansView` + feuilles. L'import autorise les opérations prévues comme candidates au rapprochement proposé.

**Tech Stack:** Swift 6, SwiftUI, SwiftData, XCTest ; `scripts/test.sh` (xcodegen + xcodebuild).

Spec : `docs/superpowers/specs/2026-12-17-macmoney-plans-paiement-design.md`. Écart assumé : le compte du plan est
mémorisé par `Account.key` (`accountKey`), comme `BudgetSetup`, plutôt qu'une relation.

Règles du dépôt : données fictives seulement ; projet dans iCloud Drive (après un gros checkout, chercher les doublons
« X 2.swift ») ; tests : `scripts/test.sh` (option `-only-testing:MacMoneyTests/<Classe>`).

---

### Task 1: Modèles et schéma

**Files:**
- Modify: `MacMoney/Models/Models.swift` (après `BudgetMonth`, liste `SchemaModels.all`, `Category`)
- Test: `MacMoneyTests/PaymentPlanStoreTests.swift` (créé ici, complété ensuite)

- [ ] **Step 1: Test qui échoue**

```swift
import SwiftData
import XCTest
@testable import MacMoney

@MainActor
final class PaymentPlanStoreTests: XCTestCase {
    var container: ModelContainer!
    var ctx: ModelContext { container.mainContext }
    var courant: Account!
    var autre: Account!
    var taxe: MacMoney.Category!

    override func setUp() async throws {
        container = try ModelContainer(for: Schema(SchemaModels.all), configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        courant = Account(name: "Courant fictif", kind: .checking, order: 0); ctx.insert(courant); courant.key = "courant"
        autre = Account(name: "Autre fictif", kind: .checking, order: 1); ctx.insert(autre); autre.key = "autre"
        taxe = MacMoney.Category(name: "Taxe fictive"); ctx.insert(taxe)
        try ctx.save()
    }

    func testModelsPersistAndCascade() throws {
        let plan = PaymentPlan(name: "Plan fictif", payee: "Receveur fictif", totalCents: 1_000)
        ctx.insert(plan)
        let i = PaymentPlanInstallment(number: 1, date: Day.make(2027, 1, 15), amountCents: 1_000)
        ctx.insert(i); i.plan = plan
        plan.category = taxe
        try ctx.save()
        XCTAssertEqual(plan.state, .open)
        XCTAssertEqual(plan.ordered.map(\.number), [1])
        XCTAssertEqual(taxe.paymentPlans.count, 1)
        ctx.delete(plan); try ctx.save()
        XCTAssertTrue(try ctx.fetch(FetchDescriptor<PaymentPlanInstallment>()).isEmpty)
    }
}
```

- [ ] **Step 2: Lancer** `scripts/test.sh -only-testing:MacMoneyTests/PaymentPlanStoreTests` → échec de compilation (`PaymentPlan` inconnu).

- [ ] **Step 3: Implémenter** — dans `Models.swift`, après `BudgetMonth` :

```swift
enum PaymentPlanState: String, Codable { case open, paid, closed }

/// Plan de paiement (étalement d'une taxe, d'une facture) : mensualités datées, chacune une opération prévue
/// (`sourceID` « plan:<uid>#<n> ») dans le compte `accountKey`.
@Model final class PaymentPlan {
    var uid: UUID = UUID()
    var name: String = ""
    var payee: String = ""
    var iban: String = ""
    /// Communication (structurée ou libre).
    var reference: String = ""
    var category: Category?
    /// `Account.key` du compte qui paie.
    var accountKey: String?
    /// Montant dû, positif.
    var totalCents: Int = 0
    var stateRaw: String = PaymentPlanState.open.rawValue
    var createdAt: Date = Date()
    @Relationship(deleteRule: .cascade, inverse: \PaymentPlanInstallment.plan) var installments: [PaymentPlanInstallment] = []

    init(name: String, payee: String, totalCents: Int) {
        self.name = name
        self.payee = payee
        self.totalCents = totalCents
    }

    var state: PaymentPlanState {
        get { PaymentPlanState(rawValue: stateRaw) ?? .open }
        set { stateRaw = newValue.rawValue }
    }

    var ordered: [PaymentPlanInstallment] { installments.sorted { $0.number < $1.number } }
}

/// Mensualité d'un plan ; son statut (prévue, payée…) se lit sur l'opération `transactionUID`.
@Model final class PaymentPlanInstallment {
    var number: Int = 0
    var date: Date = Date(timeIntervalSince1970: 0)
    /// Positif.
    var amountCents: Int = 0
    var transactionUID: UUID?
    /// Mensualité retirée (clôture anticipée, reste ramené à 0).
    var isCancelled: Bool = false
    /// Paiement du solde à la clôture anticipée.
    var isClosure: Bool = false
    var plan: PaymentPlan?

    init(number: Int, date: Date, amountCents: Int) {
        self.number = number
        self.date = Day.normalize(date)
        self.amountCents = amountCents
    }
}
```

Dans `Category`, sous `budgetEnvelopes` :

```swift
    @Relationship(deleteRule: .nullify, inverse: \PaymentPlan.category) var paymentPlans: [PaymentPlan] = []
```

Dans `SchemaModels.all`, ajouter `PaymentPlan.self, PaymentPlanInstallment.self,` après `BudgetMonth.self,`.

- [ ] **Step 4: Lancer** la même commande → PASS.
- [ ] **Step 5: Commit** `git add -A MacMoney MacMoneyTests && git commit -m "Plans de paiement : modèles"`

---

### Task 2: Calculs purs

**Files:**
- Create: `MacMoney/Logic/PaymentPlanMath.swift`
- Test: `MacMoneyTests/PaymentPlanMathTests.swift`

- [ ] **Step 1: Tests**

```swift
import XCTest
@testable import MacMoney

final class PaymentPlanMathTests: XCTestCase {
    typealias M = PaymentPlanMath

    func testSplitPutsRoundingOnLast() {
        XCTAssertEqual(M.split(totalCents: 118_506, count: 7), [16_929, 16_929, 16_929, 16_929, 16_929, 16_929, 16_932])
        XCTAssertEqual(M.split(totalCents: 1_000, count: 1), [1_000])
        XCTAssertEqual(M.split(totalCents: 0, count: 3), [0, 0, 0])
        XCTAssertEqual(M.split(totalCents: 500, count: 0), [])
    }

    func testMonthlyDatesKeepDayOrMonthEnd() {
        XCTAssertEqual(M.monthlyDates(first: Day.make(2027, 1, 15), count: 3),
                       [Day.make(2027, 1, 15), Day.make(2027, 2, 15), Day.make(2027, 3, 15)])
        XCTAssertEqual(M.monthlyDates(first: Day.make(2027, 1, 31), count: 3),
                       [Day.make(2027, 1, 31), Day.make(2027, 2, 28), Day.make(2027, 3, 31)])
    }

    func testRebalanceSpreadsRestOnFollowingFreeRows() throws {
        let amounts = [16_929, 16_929, 16_929, 16_929]
        // 1re payée (verrouillée), la 2e passe à 30 000 : reste 67 716 − 16 929 − 30 000 = 20 787 sur 2 lignes.
        let r = try M.rebalance(amounts: amounts, locked: [0], changed: 1, newAmount: 30_000, totalCents: 67_716)
        XCTAssertEqual(r, [16_929, 30_000, 10_393, 10_394])
        XCTAssertThrowsError(try M.rebalance(amounts: amounts, locked: [0], changed: 1, newAmount: 60_000, totalCents: 67_716)) {
            XCTAssertEqual($0 as? M.RebalanceError, .exceedsRemaining)
        }
        // Dernière ligne : rien à répartir, le montant est pris tel quel.
        XCTAssertEqual(try M.rebalance(amounts: amounts, locked: [], changed: 3, newAmount: 1, totalCents: 67_716),
                       [16_929, 16_929, 16_929, 1])
    }

    func testStatus() {
        let today = Day.make(2027, 2, 1)
        XCTAssertEqual(M.status(isCancelled: true, exists: true, isPlanned: true, date: today, today: today), .cancelled)
        XCTAssertEqual(M.status(isCancelled: false, exists: false, isPlanned: false, date: today, today: today), .missing)
        XCTAssertEqual(M.status(isCancelled: false, exists: true, isPlanned: false, date: today, today: today), .paid)
        XCTAssertEqual(M.status(isCancelled: false, exists: true, isPlanned: true, date: Day.make(2027, 1, 15), today: today), .late)
        XCTAssertEqual(M.status(isCancelled: false, exists: true, isPlanned: true, date: today, today: today), .planned)
    }
}
```

- [ ] **Step 2: Lancer** `scripts/test.sh -only-testing:MacMoneyTests/PaymentPlanMathTests` → échec (type inconnu).

- [ ] **Step 3: Implémenter** `MacMoney/Logic/PaymentPlanMath.swift` :

```swift
import Foundation

/// Plans de paiement : calculs sans base de données.
enum PaymentPlanMath {
    enum Status: Equatable { case planned, late, paid, missing, cancelled }
    enum RebalanceError: Error, Equatable { case exceedsRemaining }

    /// Mensualités égales au centime inférieur, l'écart d'arrondi sur la dernière.
    static func split(totalCents: Int, count: Int) -> [Int] {
        guard count > 0 else { return [] }
        let base = max(0, totalCents) / count
        return Array(repeating: base, count: count - 1) + [max(0, totalCents) - base * (count - 1)]
    }

    /// Même jour chaque mois (ramené au dernier jour des mois plus courts).
    static func monthlyDates(first: Date, count: Int) -> [Date] {
        let cal = Day.calendar
        let day = cal.component(.day, from: first)
        let startOfMonth = cal.date(from: cal.dateComponents([.year, .month], from: first)) ?? first
        return (0..<max(0, count)).compactMap { i in
            guard let month = cal.date(byAdding: .month, value: i, to: startOfMonth),
                  let length = cal.range(of: .day, in: .month, for: month)?.count else { return nil }
            var c = cal.dateComponents([.year, .month], from: month)
            c.day = min(day, length)
            return cal.date(from: c).map(Day.normalize)
        }
    }

    /// `changed` reçoit `newAmount` ; le reste dû est réparti à parts égales sur les lignes suivantes non verrouillées
    /// (écart sur la dernière). Sans ligne suivante libre, le montant est pris tel quel.
    static func rebalance(amounts: [Int], locked: Set<Int>, changed: Int, newAmount: Int, totalCents: Int) throws -> [Int] {
        var result = amounts
        result[changed] = newAmount
        let free = result.indices.filter { $0 > changed && !locked.contains($0) }
        guard !free.isEmpty else { return result }
        let fixed = result.indices.filter { !free.contains($0) }.reduce(0) { $0 + result[$1] }
        let rest = totalCents - fixed
        guard rest >= 0 else { throw RebalanceError.exceedsRemaining }
        for (i, amount) in zip(free, split(totalCents: rest, count: free.count)) { result[i] = amount }
        return result
    }

    static func status(isCancelled: Bool, exists: Bool, isPlanned: Bool, date: Date, today: Date) -> Status {
        if isCancelled { return .cancelled }
        if !exists { return .missing }
        if !isPlanned { return .paid }
        return Day.normalize(date) < Day.normalize(today) ? .late : .planned
    }
}
```

- [ ] **Step 4: Lancer** → PASS.
- [ ] **Step 5: Commit** `git commit -am "Plans de paiement : calculs"` (ajouter les nouveaux fichiers avec `git add`).

---

### Task 3: Création, statut, état

**Files:**
- Create: `MacMoney/Services/PaymentPlanStore.swift`
- Test: `MacMoneyTests/PaymentPlanStoreTests.swift`

- [ ] **Step 1: Tests** (ajouter à la classe de la tâche 1)

```swift
    func draft() -> PaymentPlanStore.Draft {
        let amounts = PaymentPlanMath.split(totalCents: 118_506, count: 7)
        let dates = PaymentPlanMath.monthlyDates(first: Day.make(2027, 1, 15), count: 7)
        return PaymentPlanStore.Draft(name: "Taxe fictive 2026", payee: "Receveur fictif", iban: "BE00 0000 0000 0000",
                                      reference: "+++000/0000/00000+++", categoryPath: "Taxe fictive", accountKey: "courant",
                                      totalCents: 118_506, rows: Array(zip(dates, amounts)).map { (date: $0.0, amountCents: $0.1) })
    }

    func testCreateMakesPlannedTransactions() throws {
        let plan = try PaymentPlanStore.create(draft(), context: ctx)
        XCTAssertEqual(plan.ordered.count, 7)
        let ts = courant.transactions.sorted { $0.date < $1.date }
        XCTAssertEqual(ts.count, 7)
        XCTAssertTrue(ts.allSatisfy(\.isPlanned))
        XCTAssertEqual(ts.first?.amountCents, -16_929)
        XCTAssertEqual(ts.last?.amountCents, -16_932)
        XCTAssertEqual(ts.first?.payee, "Receveur fictif")
        XCTAssertEqual(ts.first?.orderedSplits.first?.category?.name, "Taxe fictive")
        XCTAssertEqual(ts.first?.memo, "IBAN BE00 0000 0000 0000 · Communication +++000/0000/00000+++")
        XCTAssertEqual(ts.first?.sourceID, "plan:\(plan.uid.uuidString)#1")
        XCTAssertEqual(PaymentPlanStore.remainingCents(plan, context: ctx), 118_506)
    }

    func testCreateRefusesWrongSumOrMissingAccount() {
        var d = draft(); d.rows[0].amountCents += 1
        XCTAssertThrowsError(try PaymentPlanStore.create(d, context: ctx)) { XCTAssertEqual($0 as? PaymentPlanStore.StoreError, .sumMismatch) }
        d = draft(); d.accountKey = "inconnu"
        XCTAssertThrowsError(try PaymentPlanStore.create(d, context: ctx)) { XCTAssertEqual($0 as? PaymentPlanStore.StoreError, .noAccount) }
        XCTAssertTrue(try ctx.fetch(FetchDescriptor<PaymentPlan>()).isEmpty)
    }

    func testValidatedInstallmentsMakePlanPaid() throws {
        let plan = try PaymentPlanStore.create(draft(), context: ctx)
        for t in courant.transactions { t.isPlanned = false }
        try ctx.save()
        PaymentPlanStore.refreshState(plan, context: ctx)
        XCTAssertEqual(plan.state, .paid)
        XCTAssertEqual(PaymentPlanStore.remainingCents(plan, context: ctx), 0)
    }

    func testDeletedTransactionIsMissingThenRecreated() throws {
        let plan = try PaymentPlanStore.create(draft(), context: ctx)
        let first = plan.ordered[0]
        let t = try XCTUnwrap(PaymentPlanStore.transaction(of: first, context: ctx))
        try TransactionStore.delete(t, context: ctx)
        XCTAssertEqual(PaymentPlanStore.status(first, context: ctx, today: Day.make(2027, 1, 1)), .missing)
        try PaymentPlanStore.recreate(first, context: ctx)
        XCTAssertEqual(PaymentPlanStore.status(first, context: ctx, today: Day.make(2027, 1, 1)), .planned)
        XCTAssertEqual(courant.transactions.count, 7)
    }
```

- [ ] **Step 2: Lancer** `scripts/test.sh -only-testing:MacMoneyTests/PaymentPlanStoreTests` → échec.

- [ ] **Step 3: Implémenter** `MacMoney/Services/PaymentPlanStore.swift` :

```swift
import Foundation
import SwiftData

/// Plans de paiement en base : création, modification des mensualités, changement de compte, clôture, suppression.
/// Chaque mensualité est une opération prévue du compte du plan ; chaque action enregistre ou annule entièrement.
@MainActor
enum PaymentPlanStore {
    enum StoreError: LocalizedError, Equatable {
        case invalidTotal, noRows, sumMismatch, invalidAmount, noAccount, exceedsRemaining, notEditable

        var errorDescription: String? {
            switch self {
            case .invalidTotal: "Le montant total doit être positif."
            case .noRows: "Ajoutez au moins une mensualité."
            case .sumMismatch: "La somme des mensualités ne fait pas le montant total."
            case .invalidAmount: "Le montant doit être positif."
            case .noAccount: "Choisissez le compte qui paie."
            case .exceedsRemaining: "Ce montant dépasse le reste dû."
            case .notEditable: "Cette mensualité est déjà payée ou annulée."
            }
        }
    }

    struct Draft {
        var name: String
        var payee: String
        var iban: String
        var reference: String
        var categoryPath: String
        var accountKey: String
        var totalCents: Int
        var rows: [(date: Date, amountCents: Int)]
    }

    static func sourceID(_ plan: PaymentPlan, number: Int) -> String { "plan:\(plan.uid.uuidString)#\(number)" }

    /// Note des opérations : IBAN et communication, pour les avoir sous la main au moment de payer.
    static func memo(_ plan: PaymentPlan) -> String {
        var parts: [String] = []
        let iban = plan.iban.trimmingCharacters(in: .whitespaces), ref = plan.reference.trimmingCharacters(in: .whitespaces)
        if !iban.isEmpty { parts.append("IBAN \(iban)") }
        if !ref.isEmpty { parts.append("Communication \(ref)") }
        return parts.joined(separator: " · ")
    }

    static func account(key: String?, context: ModelContext) -> Account? {
        guard let key, !key.isEmpty else { return nil }
        return try? context.fetch(FetchDescriptor<Account>(predicate: #Predicate { $0.key == key })).first
    }

    static func transaction(of i: PaymentPlanInstallment, context: ModelContext) -> Transaction? {
        guard let uid = i.transactionUID else { return nil }
        return try? TransactionStore.live(uid: uid, context: context)
    }

    static func status(_ i: PaymentPlanInstallment, context: ModelContext, today: Date = Date()) -> PaymentPlanMath.Status {
        let t = transaction(of: i, context: context)
        return PaymentPlanMath.status(isCancelled: i.isCancelled, exists: t != nil, isPlanned: t?.isPlanned ?? false,
                                      date: i.date, today: today)
    }

    /// Payé : montant réel des opérations validées (modifié dans le registre le cas échéant).
    static func paidCents(_ plan: PaymentPlan, context: ModelContext) -> Int {
        plan.installments.reduce(0) { sum, i in
            guard !i.isCancelled, let t = transaction(of: i, context: context), !t.isPlanned else { return sum }
            return sum - t.amountCents
        }
    }

    static func remainingCents(_ plan: PaymentPlan, context: ModelContext) -> Int {
        max(0, plan.totalCents - paidCents(plan, context: context))
    }

    /// Mensualités encore à payer (prévues, en retard ou à recréer), dans l'ordre.
    static func open(_ plan: PaymentPlan, context: ModelContext) -> [PaymentPlanInstallment] {
        plan.ordered.filter { [.planned, .late, .missing].contains(status($0, context: context)) }
    }

    /// En cours → soldé quand toutes les mensualités non annulées sont payées (et inversement) ; clôturé ne bouge pas.
    static func refreshState(_ plan: PaymentPlan, context: ModelContext) {
        guard plan.state != .closed else { return }
        let active = plan.installments.filter { !$0.isCancelled }
        let paid = !active.isEmpty && active.allSatisfy { status($0, context: context) == .paid }
        let new: PaymentPlanState = paid ? .paid : .open
        if plan.state != new { plan.state = new; try? context.save() }
    }

    static func create(_ draft: Draft, context: ModelContext) throws -> PaymentPlan {
        guard draft.totalCents > 0 else { throw StoreError.invalidTotal }
        guard !draft.rows.isEmpty else { throw StoreError.noRows }
        guard draft.rows.allSatisfy({ $0.amountCents > 0 }) else { throw StoreError.invalidAmount }
        guard draft.rows.reduce(0, { $0 + $1.amountCents }) == draft.totalCents else { throw StoreError.sumMismatch }
        guard let account = account(key: draft.accountKey, context: context) else { throw StoreError.noAccount }
        let plan = PaymentPlan(name: draft.name.trimmingCharacters(in: .whitespaces),
                               payee: draft.payee.trimmingCharacters(in: .whitespaces), totalCents: draft.totalCents)
        do {
            context.insert(plan)
            plan.iban = draft.iban
            plan.reference = draft.reference
            plan.accountKey = account.key
            plan.category = try CategoryPath.resolve(draft.categoryPath, in: context, create: true)
            for (n, row) in draft.rows.enumerated() {
                let i = PaymentPlanInstallment(number: n + 1, date: row.date, amountCents: row.amountCents)
                context.insert(i)
                i.plan = plan
            }
            try context.save()
        } catch {
            context.rollback()
            throw error
        }
        do {
            for i in plan.ordered { try makeTransaction(i, in: account, context: context) }
        } catch {
            try? delete(plan, context: context)
            throw error
        }
        return plan
    }

    /// Crée l'opération de la mensualité ; prévue sauf `planned: false` (clôture à une date passée).
    private static func makeTransaction(_ i: PaymentPlanInstallment, in account: Account, planned: Bool = true,
                                        context: ModelContext) throws {
        guard let plan = i.plan else { return }
        let t = try TransactionStore.createGenerated(date: i.date, payee: plan.payee, memo: memo(plan), number: "", method: "",
                                                     parts: [(-i.amountCents, plan.category, nil, "")], in: account,
                                                     planned: planned, sourceID: sourceID(plan, number: i.number), context: context)
        i.transactionUID = t.uid
        try context.save()
    }

    static func recreate(_ i: PaymentPlanInstallment, context: ModelContext) throws {
        guard status(i, context: context) == .missing, let plan = i.plan else { throw StoreError.notEditable }
        guard let account = account(key: plan.accountKey, context: context) else { throw StoreError.noAccount }
        try makeTransaction(i, in: account, context: context)
    }

    /// Supprime le plan et ses opérations encore prévues ; les mensualités payées restent au registre.
    static func delete(_ plan: PaymentPlan, context: ModelContext) throws {
        do {
            for i in plan.installments {
                if let t = transaction(of: i, context: context), t.isPlanned { try TransactionStore.delete(t, context: context) }
            }
            context.delete(plan)
            try context.save()
        } catch {
            context.rollback()
            throw error
        }
    }
}
```

- [ ] **Step 4: Lancer** → PASS.
- [ ] **Step 5: Commit** `git add -A MacMoney MacMoneyTests && git commit -m "Plans de paiement : création, statut, état"`

---

### Task 4: Modifier, déplacer, clôturer

**Files:**
- Modify: `MacMoney/Services/PaymentPlanStore.swift`
- Test: `MacMoneyTests/PaymentPlanStoreTests.swift`

- [ ] **Step 1: Tests**

```swift
    func amounts(_ plan: PaymentPlan) -> [Int] { plan.ordered.map(\.amountCents) }

    func testUpdateRebalancesFollowingAndUpdatesTransactions() throws {
        let plan = try PaymentPlanStore.create(draft(), context: ctx)
        PaymentPlanStore.transaction(of: plan.ordered[0], context: ctx)?.isPlanned = false
        try PaymentPlanStore.update(plan.ordered[1], date: Day.make(2027, 2, 20), amountCents: 30_000, rebalance: true, context: ctx)
        let a = amounts(plan)
        XCTAssertEqual(a[0], 16_929)
        XCTAssertEqual(a[1], 30_000)
        XCTAssertEqual(a.reduce(0, +), 118_506)
        XCTAssertEqual(a[2...].count, 5)
        let t = try XCTUnwrap(PaymentPlanStore.transaction(of: plan.ordered[1], context: ctx))
        XCTAssertEqual(t.amountCents, -30_000)
        XCTAssertEqual(t.date, Day.make(2027, 2, 20))
        XCTAssertEqual(PaymentPlanStore.transaction(of: plan.ordered[6], context: ctx)?.amountCents, -a[6])
        XCTAssertThrowsError(try PaymentPlanStore.update(plan.ordered[0], date: Day.make(2027, 1, 15), amountCents: 1,
                                                         rebalance: true, context: ctx)) {
            XCTAssertEqual($0 as? PaymentPlanStore.StoreError, .notEditable)
        }
    }

    func testUpdateWithoutRebalanceTouchesOneRow() throws {
        let plan = try PaymentPlanStore.create(draft(), context: ctx)
        try PaymentPlanStore.update(plan.ordered[2], date: plan.ordered[2].date, amountCents: 20_000, rebalance: false, context: ctx)
        XCTAssertEqual(amounts(plan), [16_929, 16_929, 20_000, 16_929, 16_929, 16_929, 16_932])
    }

    func testRebalanceToZeroCancelsRows() throws {
        let plan = try PaymentPlanStore.create(draft(), context: ctx)
        try PaymentPlanStore.update(plan.ordered[0], date: plan.ordered[0].date, amountCents: 118_506, rebalance: true, context: ctx)
        XCTAssertEqual(plan.ordered.filter(\.isCancelled).count, 6)
        XCTAssertEqual(courant.transactions.count, 1)
    }

    func testMoveMovesOnlyPlannedTransactions() throws {
        let plan = try PaymentPlanStore.create(draft(), context: ctx)
        PaymentPlanStore.transaction(of: plan.ordered[0], context: ctx)?.isPlanned = false
        try PaymentPlanStore.move(plan, toAccountKey: "autre", context: ctx)
        XCTAssertEqual(plan.accountKey, "autre")
        XCTAssertEqual(courant.transactions.count, 1)
        XCTAssertEqual(autre.transactions.count, 6)
    }

    func testCloseReplacesRemainingWithOnePayment() throws {
        let plan = try PaymentPlanStore.create(draft(), context: ctx)
        PaymentPlanStore.transaction(of: plan.ordered[0], context: ctx)?.isPlanned = false
        let today = Day.make(2027, 2, 1)
        try PaymentPlanStore.close(plan, date: today, accountKey: "autre", amountCents: 101_577, context: ctx, today: today)
        XCTAssertEqual(plan.state, .closed)
        XCTAssertEqual(plan.ordered.filter(\.isCancelled).count, 6)
        let closure = try XCTUnwrap(plan.ordered.last)
        XCTAssertTrue(closure.isClosure)
        XCTAssertEqual(closure.number, 8)
        let t = try XCTUnwrap(PaymentPlanStore.transaction(of: closure, context: ctx))
        XCTAssertFalse(t.isPlanned, "date du jour : paiement validé")
        XCTAssertEqual(t.account?.key, "autre")
        XCTAssertEqual(courant.transactions.count, 1)
        XCTAssertEqual(PaymentPlanStore.remainingCents(plan, context: ctx), 0)
    }

    func testCloseInFutureIsPlanned() throws {
        let plan = try PaymentPlanStore.create(draft(), context: ctx)
        try PaymentPlanStore.close(plan, date: Day.make(2027, 3, 1), accountKey: "courant", amountCents: 118_506,
                                   context: ctx, today: Day.make(2027, 2, 1))
        XCTAssertEqual(PaymentPlanStore.transaction(of: plan.ordered.last!, context: ctx)?.isPlanned, true)
        XCTAssertEqual(courant.transactions.count, 1)
    }

    func testDeleteKeepsPaidTransactions() throws {
        let plan = try PaymentPlanStore.create(draft(), context: ctx)
        PaymentPlanStore.transaction(of: plan.ordered[0], context: ctx)?.isPlanned = false
        try PaymentPlanStore.delete(plan, context: ctx)
        XCTAssertEqual(courant.transactions.count, 1)
        XCTAssertTrue(try ctx.fetch(FetchDescriptor<PaymentPlan>()).isEmpty)
    }

    func testUpdateDetailsRewritesPlannedTransactions() throws {
        let plan = try PaymentPlanStore.create(draft(), context: ctx)
        PaymentPlanStore.transaction(of: plan.ordered[0], context: ctx)?.isPlanned = false
        try PaymentPlanStore.updateDetails(plan, name: "Nouveau nom fictif", payee: "Autre receveur fictif", iban: "", reference: "R1",
                                           categoryPath: "Taxe fictive", context: ctx)
        XCTAssertEqual(PaymentPlanStore.transaction(of: plan.ordered[1], context: ctx)?.payee, "Autre receveur fictif")
        XCTAssertEqual(PaymentPlanStore.transaction(of: plan.ordered[1], context: ctx)?.memo, "Communication R1")
        XCTAssertEqual(PaymentPlanStore.transaction(of: plan.ordered[0], context: ctx)?.payee, "Receveur fictif", "payée : inchangée")
    }
```

- [ ] **Step 2: Lancer** → échec (méthodes absentes).

- [ ] **Step 3: Implémenter** — ajouter dans `PaymentPlanStore` :

```swift
    /// Change date et montant d'une mensualité encore à payer ; `rebalance` répartit le reste dû sur les suivantes.
    /// Une mensualité ramenée à 0 est annulée (son opération prévue supprimée).
    static func update(_ i: PaymentPlanInstallment, date: Date, amountCents: Int, rebalance: Bool, context: ModelContext) throws {
        guard let plan = i.plan else { throw StoreError.notEditable }
        guard [.planned, .late, .missing].contains(status(i, context: context)) else { throw StoreError.notEditable }
        guard amountCents > 0 else { throw StoreError.invalidAmount }
        let rows = plan.ordered.filter { !$0.isCancelled }
        guard let changed = rows.firstIndex(where: { $0 === i }) else { throw StoreError.notEditable }
        var amounts = rows.map(\.amountCents)
        if rebalance {
            let locked = Set(rows.indices.filter { status(rows[$0], context: context) == .paid })
            do { amounts = try PaymentPlanMath.rebalance(amounts: amounts, locked: locked, changed: changed,
                                                         newAmount: amountCents, totalCents: plan.totalCents) }
            catch { throw StoreError.exceedsRemaining }
        } else {
            amounts[changed] = amountCents
        }
        do {
            i.date = Day.normalize(date)
            for (row, amount) in zip(rows, amounts) {
                row.amountCents = amount
                guard let t = transaction(of: row, context: context), t.isPlanned else { continue }
                if amount == 0 {
                    try TransactionStore.delete(t, context: context)
                    row.isCancelled = true
                    row.transactionUID = nil
                    continue
                }
                t.date = row.date
                if t.amountCents != -amount { t.setSplits([(-amount, plan.category, "")]) }
            }
            for row in rows where row.amountCents == 0 && !row.isCancelled { row.isCancelled = true }
            try context.save()
        } catch {
            context.rollback()
            throw error
        }
    }

    /// Nouveau compte : les opérations encore prévues y passent ; les payées restent où elles sont.
    static func move(_ plan: PaymentPlan, toAccountKey key: String, context: ModelContext) throws {
        guard let target = account(key: key, context: context) else { throw StoreError.noAccount }
        do {
            for i in plan.installments {
                if let t = transaction(of: i, context: context), t.isPlanned { t.account = target }
            }
            plan.accountKey = target.key
            try context.save()
        } catch {
            context.rollback()
            throw error
        }
    }

    /// Nom, bénéficiaire, IBAN, communication, catégorie ; recopiés sur les opérations encore prévues.
    static func updateDetails(_ plan: PaymentPlan, name: String, payee: String, iban: String, reference: String,
                              categoryPath: String, context: ModelContext) throws {
        do {
            plan.name = name.trimmingCharacters(in: .whitespaces)
            plan.payee = payee.trimmingCharacters(in: .whitespaces)
            plan.iban = iban
            plan.reference = reference
            plan.category = try CategoryPath.resolve(categoryPath, in: context, create: true)
            for i in plan.installments {
                guard let t = transaction(of: i, context: context), t.isPlanned else { continue }
                t.payee = plan.payee
                t.memo = memo(plan)
                t.setSplits([(t.amountCents, plan.category, "")])
            }
            try context.save()
        } catch {
            context.rollback()
            throw error
        }
    }

    /// Clôture anticipée : une opération pour `amountCents` (validée si la date est passée, prévue sinon) dans le
    /// compte choisi ; les mensualités encore à payer sont annulées.
    static func close(_ plan: PaymentPlan, date: Date, accountKey: String, amountCents: Int, context: ModelContext,
                      today: Date = Date()) throws {
        guard amountCents > 0 else { throw StoreError.invalidAmount }
        guard let target = account(key: accountKey, context: context) else { throw StoreError.noAccount }
        do {
            for i in open(plan, context: context) {
                if let t = transaction(of: i, context: context) { try TransactionStore.delete(t, context: context) }
                i.isCancelled = true
                i.transactionUID = nil
            }
            let closure = PaymentPlanInstallment(number: (plan.installments.map(\.number).max() ?? 0) + 1, date: date,
                                                 amountCents: amountCents)
            context.insert(closure)
            closure.isClosure = true
            closure.plan = plan
            plan.state = .closed
            try context.save()
        } catch {
            context.rollback()
            throw error
        }
        let last = plan.ordered.last!
        try makeTransaction(last, in: target, planned: Day.normalize(date) > Day.normalize(today), context: context)
    }
```

- [ ] **Step 4: Lancer** → PASS.
- [ ] **Step 5: Commit** `git commit -am "Plans de paiement : modifier, déplacer, clôturer"`

---

### Task 5: Rapprochement des opérations prévues à l'import

**Files:**
- Modify: `MacMoney/Logic/ImportPipeline.swift` (filtre `match` dans `run`)
- Modify: `MacMoney/Services/ImportInbox.swift` (`reconcile`)
- Test: `MacMoneyTests/ImportPipelineTests.swift`, `MacMoneyTests/ImportInboxTests.swift`

- [ ] **Step 1: Tests**

Dans `ImportPipelineTests` :

```swift
    func testPlannedOperationIsProposedForReconciliation() {
        let near = UUID(), far = UUID()
        let existing = [
            P.Existing(uid: far, date: Day.make(2026, 12, 1), amountCents: -16_929, payee: "Receveur", sourceID: "plan:x#1",
                       isUncleared: true, isPlanned: true),
            P.Existing(uid: near, date: Day.make(2026, 12, 15), amountCents: -16_929, payee: "Receveur", sourceID: "plan:x#2",
                       isUncleared: true, isPlanned: true),
        ]
        let r = run([line(14, -16_929, "VIREMENT SPW")], existing: existing)
        XCTAssertEqual(r.proposals.first?.matchUID, near)
        XCTAssertTrue(run([line(25, -16_929, "VIREMENT SPW")], existing: existing).proposals.first?.matchUID == nil,
                      "au-delà de 5 jours : pas de rapprochement")
    }
```

Dans `ImportInboxTests` :

```swift
    func testReconcileValidatesPlannedOperation() throws {
        let planned = Transaction(account: account, date: Day.make(2026, 12, 15), payee: "Receveur fictif"); ctx.insert(planned)
        planned.setSplits([(-16_929, food, "")])
        planned.isPlanned = true
        try ctx.save()
        _ = try ImportInbox.stage([line(14, -16_929, "VIREMENT RECEVEUR")], into: account, origin: .bank, context: ctx)
        let p = try XCTUnwrap(pending.first)
        XCTAssertEqual(p.matchUID, planned.uid)
        try ImportInbox.reconcile(p, context: ctx)
        XCTAssertFalse(planned.isPlanned)
        XCTAssertEqual(planned.status, .cleared)
        XCTAssertEqual(planned.date, Day.make(2026, 12, 14), "date réelle du débit")
        XCTAssertEqual(account.transactions.count, 1)
    }
```

- [ ] **Step 2: Lancer** `scripts/test.sh -only-testing:MacMoneyTests/ImportPipelineTests -only-testing:MacMoneyTests/ImportInboxTests` → 2 échecs.

- [ ] **Step 3: Implémenter**

`ImportPipeline.run`, filtre `match` : retirer `!$0.isPlanned &&` :

```swift
            let match = existing
                .filter { $0.isUncleared && !isBankFingerprint($0.sourceID) && $0.amountCents == line.amountCents
                    && days($0.date, line.date) <= 5 && !usedMatch.contains($0.uid) }
                .min { days($0.date, line.date) < days($1.date, line.date) }
```

(mettre à jour le commentaire de `Existing.isPlanned` : « Échéance pas encore validée (candidate au rapprochement proposé, jamais reconnue seule). »)

`ImportInbox.reconcile` :

```swift
    /// Fusion avec l'opération saisie à la main ou prévue (échéance, plan de paiement) : elle reçoit l'empreinte et
    /// passe pointée ; une opération prévue est validée à la date réelle du débit.
    static func reconcile(_ p: PendingTransaction, context: ModelContext) throws {
        guard let uid = p.matchUID, let t = try TransactionStore.live(uid: uid, context: context) else { throw InboxError.matchGone }
        if t.isPlanned {
            t.date = Day.normalize(p.date)
            try ScheduleEngine.validate(t, context: context)
        }
        t.sourceID = p.fingerprint
        if t.status == .none { t.status = .cleared }
        context.delete(p)
        do { try context.save() } catch { context.rollback(); throw error }
    }
```

- [ ] **Step 4: Lancer** → PASS ; puis toute la suite `scripts/test.sh` (vérifier qu'aucun test d'import existant n'attendait l'exclusion des prévues ; si l'un d'eux échoue, lire son intention avant de l'adapter).
- [ ] **Step 5: Commit** `git commit -am "Import : rapprochement proposé avec les opérations prévues"`

---

### Task 6: Écran, navigation, menu

**Files:**
- Create: `MacMoney/Views/PaymentPlans/PaymentPlansView.swift`, `PaymentPlanEditorSheet.swift`, `InstallmentEditSheet.swift`, `PaymentPlanCloseSheet.swift`
- Modify: `MacMoney/Views/MainWindow.swift` (Destination, routage, état `creatingPlan`, valeur de scène)
- Modify: `MacMoney/Views/Sidebar/SidebarView.swift` (navigation filtrée)
- Modify: `MacMoney/Views/RegisterCommands.swift` (Fichier › Nouveau plan de paiement…)
- Test: `MacMoneyTests/ScreenSmokeTests.swift`

- [ ] **Step 1: Test de rendu**

```swift
    func testPaymentPlansRender() throws {
        let ctx = container.mainContext
        firstAccount.key = "courant-fictif"
        try ctx.save()
        let rows = zip(PaymentPlanMath.monthlyDates(first: Day.make(2027, 1, 15), count: 3), PaymentPlanMath.split(totalCents: 30_000, count: 3))
            .map { (date: $0.0, amountCents: $0.1) }
        _ = try PaymentPlanStore.create(PaymentPlanStore.Draft(name: "Plan fictif", payee: "Receveur fictif", iban: "", reference: "",
                                                               categoryPath: "Taxe fictive", accountKey: "courant-fictif",
                                                               totalCents: 30_000, rows: rows), context: ctx)
        renderInEveryTheme({ PaymentPlansView(creating: .constant(false), onOpenTransaction: { _, _ in }) })
        renderInEveryTheme({ PaymentPlanEditorSheet(plan: nil) }, size: CGSize(width: 640, height: 640))
        renderInEveryTheme({ SidebarView(destination: .constant(.home), onEditAccount: { _ in }, onNewAccount: {}) },
                           size: CGSize(width: 260, height: 600))
    }
```

- [ ] **Step 2: Lancer** → échec de compilation.

- [ ] **Step 3: Navigation et menu**

`MainWindow.swift`, enum `Destination` : ajouter le cas `paymentPlans` après `scheduled` ; `title` : `case .paymentPlans: "Plans de paiement"` ; `symbol` : `case .paymentPlans: "calendar.badge.clock"` ; `navigation` : `[.home, .fixedCharges, .scheduled, .paymentPlans, .budget, .reports, .categories, .rules, .backups]`.

Dans `MainWindow` : `@State private var creatingPlan = false` ; routage :

```swift
        case .paymentPlans:
            PaymentPlansView(creating: $creatingPlan, onOpenTransaction: { account, uid in
                commands.reveal = uid
                destination = .account(account.key)
            })
```

et sur la vue racine de la fenêtre (à côté des autres modificateurs `.focusedSceneValue`/`.onChange`) :

```swift
        .focusedSceneValue(\.newPaymentPlan, NewPaymentPlanAction { destination = .paymentPlans; creatingPlan = true })
```

`RegisterCommands.swift` :

```swift
/// Fichier › Nouveau plan de paiement… : ouvre l'écran des plans et la feuille de création.
struct NewPaymentPlanAction {
    var run: () -> Void
    func callAsFunction() { run() }
}

extension FocusedValues {
    @Entry var newPaymentPlan: NewPaymentPlanAction?
}
```

et dans `RegisterMenuCommands` : `@FocusedValue(\.newPaymentPlan) private var newPaymentPlan` puis, dans `body` :

```swift
        CommandGroup(after: .newItem) {
            Button("Nouveau plan de paiement…") { newPaymentPlan?() }
                .disabled(newPaymentPlan == nil)
        }
```

`SidebarView.swift` : `@Query private var paymentPlans: [PaymentPlan]` et remplacer la boucle de navigation par

```swift
                ForEach(Destination.navigation.filter(showsInSidebar), id: \.self) { d in navRow(d) }
```

avec

```swift
    /// « Plans de paiement » : seulement tant qu'un plan est en cours (ou si l'écran est affiché).
    private func showsInSidebar(_ d: Destination) -> Bool {
        d != .paymentPlans || destination == .paymentPlans || paymentPlans.contains { $0.state == .open }
    }
```

- [ ] **Step 4: Écran** `MacMoney/Views/PaymentPlans/PaymentPlansView.swift` :

```swift
import SwiftData
import SwiftUI

/// Écran « Plans de paiement » : liste des plans à gauche, mensualités du plan choisi à droite.
struct PaymentPlansView: View {
    @Binding var creating: Bool
    var onOpenTransaction: (Account, UUID) -> Void
    @Environment(\.modelContext) private var context
    @Environment(\.theme) private var theme
    @Query(sort: \PaymentPlan.createdAt) private var plans: [PaymentPlan]
    @State private var selectedUID: UUID?
    @State private var editingPlan: PaymentPlan?
    @State private var editingInstallment: PaymentPlanInstallment?
    @State private var closing: PaymentPlan?
    @State private var deleting: PaymentPlan?
    @State private var error: String?

    private var sorted: [PaymentPlan] {
        plans.sorted { a, b in
            if (a.state == .open) != (b.state == .open) { return a.state == .open }
            return a.createdAt > b.createdAt
        }
    }
    private var selected: PaymentPlan? { sorted.first { $0.uid == selectedUID } ?? sorted.first }

    var body: some View {
        VStack(spacing: 0) {
            header
            if plans.isEmpty {
                VStack(spacing: 16) {
                    EmptyStateView(title: "Aucun plan de paiement",
                                   message: "Étalez une taxe ou une facture : chaque mensualité devient une opération prévue du compte choisi.",
                                   value: 20)
                    Button("Nouveau plan…") { creating = true }.buttonStyle(ThemedButtonStyle(prominent: true))
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                HStack(alignment: .top, spacing: 12) {
                    list.frame(width: 250)
                    if let plan = selected { detail(plan) }
                }
                .padding(20)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            }
        }
        .themedSurface(.window)
        .navigationTitle("Plans de paiement")
        .onAppear { for p in plans { PaymentPlanStore.refreshState(p, context: context) } }
        .sheet(isPresented: $creating) { PaymentPlanEditorSheet(plan: nil) }
        .sheet(item: $editingPlan) { PaymentPlanEditorSheet(plan: $0) }
        .sheet(item: $editingInstallment) { InstallmentEditSheet(installment: $0) }
        .sheet(item: $closing) { PaymentPlanCloseSheet(plan: $0) }
        .confirmationDialog("Supprimer le plan « \(deleting?.name ?? "") » ? Les mensualités encore prévues sont retirées du registre ; celles déjà payées restent.",
                            isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }), titleVisibility: .visible) {
            Button("Supprimer le plan", role: .destructive) {
                guard let p = deleting else { return }
                deleting = nil
                do { try PaymentPlanStore.delete(p, context: context) } catch { self.error = error.localizedDescription }
            }
            Button("Annuler", role: .cancel) { deleting = nil }
        }
        .alert("Erreur", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
            Button("OK") {}
        } message: { Text(error ?? "") }
    }

    private var header: some View {
        HStack(spacing: 10) {
            ThemedTitle(text: "Plans de paiement")
            Spacer()
            if let plan = selected {
                Button("Modifier le plan…") { editingPlan = plan }.buttonStyle(ThemedButtonStyle())
                Button("Clôturer…") { closing = plan }.buttonStyle(ThemedButtonStyle()).disabled(plan.state != .open)
                Button("Supprimer…") { deleting = plan }.buttonStyle(ThemedButtonStyle())
            }
            Button("Nouveau plan…") { creating = true }.buttonStyle(ThemedButtonStyle(prominent: true))
        }
        .padding(.horizontal, 20).padding(.vertical, 12)
    }

    private var list: some View {
        let p = theme.palette
        return VStack(alignment: .leading, spacing: 4) {
            ForEach(sorted) { plan in
                let isSelected = plan.uid == selected?.uid
                Button { selectedUID = plan.uid } label: {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(plan.name.isEmpty ? plan.payee : plan.name).fontWeight(.semibold).lineLimit(1)
                        Text(stateLabel(plan)).font(theme.font(11)).foregroundStyle(p.registerSecondaryText.color)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(8)
                    .background(RoundedRectangle(cornerRadius: 6).fill(isSelected ? theme.accent.color.opacity(0.18) : p.paper.color))
                    .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(p.fieldBorder.color))
                    .opacity(plan.state == .open ? 1 : 0.6)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .foregroundStyle(p.registerText.color)
    }

    private func stateLabel(_ plan: PaymentPlan) -> String {
        switch plan.state {
        case .open: "reste \(Money.format(PaymentPlanStore.remainingCents(plan, context: context), currency: true))"
        case .paid: "soldé"
        case .closed: "clôturé"
        }
    }

    private func detail(_ plan: PaymentPlan) -> some View {
        let p = theme.palette
        let paid = PaymentPlanStore.paidCents(plan, context: context)
        let remaining = PaymentPlanStore.remainingCents(plan, context: context)
        let next = PaymentPlanStore.open(plan, context: context).first
        let account = PaymentPlanStore.account(key: plan.accountKey, context: context)
        return ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 12) {
                    tile("Payé", Money.format(paid, currency: true), p.credit)
                    tile("Reste dû", Money.format(remaining, currency: true), remaining > 0 ? p.debit : p.credit)
                    tile("Prochaine mensualité", next.map { "\(Money.format($0.amountCents, currency: true)) le \(Day.format($0.date))" } ?? "—",
                         p.registerText)
                }
                ProgressView(value: Double(min(paid, plan.totalCents)), total: Double(max(plan.totalCents, 1))).tint(theme.accent.color)
                if account == nil {
                    Text("Le compte de ce plan n'existe plus : choisissez-en un avec « Modifier le plan… ».")
                        .foregroundStyle(p.debit.color)
                }
                ReportCard(title: "\(plan.payee) · \(account?.name ?? "compte à choisir") · \(Money.format(plan.totalCents, currency: true))") {
                    installmentsTable(plan, account: account)
                }
                Text("Double-cliquez une mensualité pour changer sa date ou son montant. Chaque mensualité est une opération prévue du registre : validez-la quand vous avez payé, ou laissez la synchronisation la proposer au rapprochement.")
                    .font(theme.font(10)).foregroundStyle(p.registerSecondaryText.color)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func installmentsTable(_ plan: PaymentPlan, account: Account?) -> some View {
        let p = theme.palette
        let rows = plan.ordered
        var balance = plan.totalCents
        let balances: [Int] = rows.map { r in
            if !r.isCancelled { balance -= r.amountCents }
            return max(0, balance)
        }
        return VStack(spacing: 0) {
            HStack {
                Text("N°").frame(width: 34, alignment: .leading)
                Text("Date").frame(width: 90, alignment: .leading)
                Text("Montant").frame(width: 100, alignment: .trailing)
                Text("Statut").frame(maxWidth: .infinity, alignment: .leading).padding(.leading, 16)
                Text("Solde restant").frame(width: 110, alignment: .trailing)
            }
            .font(theme.font(11, weight: .semibold)).foregroundStyle(p.registerSecondaryText.color)
            .padding(.bottom, 4)
            ForEach(Array(rows.enumerated()), id: \.offset) { index, r in
                let status = PaymentPlanStore.status(r, context: context)
                HStack {
                    Text(r.isClosure ? "Clôt." : "\(r.number)").frame(width: 34, alignment: .leading)
                    Text(Day.format(r.date)).monospacedDigit().frame(width: 90, alignment: .leading)
                    Text(Money.format(r.amountCents, currency: true)).monospacedDigit().frame(width: 100, alignment: .trailing)
                        .strikethrough(r.isCancelled)
                    Text(label(status)).foregroundStyle(color(status).color)
                        .frame(maxWidth: .infinity, alignment: .leading).padding(.leading, 16)
                    Text(r.isCancelled ? "" : Money.format(balances[index], currency: true)).monospacedDigit()
                        .frame(width: 110, alignment: .trailing)
                }
                .padding(.vertical, 5)
                .background(index % 2 == 1 ? p.fieldBorder.color.opacity(0.12) : Color.clear)
                .contentShape(Rectangle())
                .onTapGesture(count: 2) { if editable(status) { editingInstallment = r } }
                .contextMenu {
                    if editable(status) { Button("Modifier la mensualité…") { editingInstallment = r } }
                    if let uid = r.transactionUID, status != .missing, let owner = PaymentPlanStore.transaction(of: r, context: context)?.account {
                        Button("Ouvrir dans le registre") { onOpenTransaction(owner, uid) }
                    }
                    if status == .missing {
                        Button("Recréer l'opération") {
                            do { try PaymentPlanStore.recreate(r, context: context) } catch { self.error = error.localizedDescription }
                        }
                    }
                }
            }
        }
        .font(theme.font(12)).foregroundStyle(p.registerText.color)
    }

    private func editable(_ s: PaymentPlanMath.Status) -> Bool { [.planned, .late, .missing].contains(s) }

    private func label(_ s: PaymentPlanMath.Status) -> String {
        switch s {
        case .planned: "Prévue"
        case .late: "En retard"
        case .paid: "Payée"
        case .missing: "Opération supprimée — clic droit pour la recréer"
        case .cancelled: "Annulée"
        }
    }

    private func color(_ s: PaymentPlanMath.Status) -> UInt32 {
        let p = theme.palette
        return switch s {
        case .paid: p.credit
        case .late, .missing: p.debit
        case .planned, .cancelled: p.registerSecondaryText
        }
    }

    private func tile(_ title: String, _ value: String, _ color: UInt32) -> some View {
        let p = theme.palette
        return VStack(alignment: .leading, spacing: 4) {
            Text(title).font(theme.font(11)).foregroundStyle(p.registerSecondaryText.color)
            Text(value).font(theme.font(18, weight: .bold)).monospacedDigit().foregroundStyle(color.color).lineLimit(1).minimumScaleFactor(0.7)
        }
        .padding(12)
        .frame(maxWidth: .infinity, minHeight: 64, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 8).fill(p.paper.color))
        .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(p.fieldBorder.color))
    }
}
```

- [ ] **Step 5: Feuilles**

`PaymentPlanEditorSheet.swift` (création si `plan == nil`, sinon modification des renseignements et du compte) :

```swift
import SwiftData
import SwiftUI

/// Création d'un plan (formulaire + mensualités proposées, modifiables) ou modification de ses renseignements.
struct PaymentPlanEditorSheet: View {
    var plan: PaymentPlan?
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Environment(\.theme) private var theme
    @Query(sort: [SortDescriptor(\Account.order), SortDescriptor(\Account.name)]) private var accounts: [Account]
    @State private var name = ""
    @State private var payee = ""
    @State private var iban = ""
    @State private var reference = ""
    @State private var category = ""
    @State private var accountKey = ""
    @State private var total = ""
    @State private var count = 6
    @State private var first = Day.normalize(Date())
    @State private var rows: [Row] = []
    @State private var error: String?

    struct Row: Identifiable {
        var id: Int
        var date: Date
        var amount: String
    }

    var body: some View {
        let p = theme.palette
        let choices = accounts.filter { $0.kind != .loan && !$0.hidden }
        VStack(alignment: .leading, spacing: 12) {
            ThemedTitle(text: plan == nil ? "Nouveau plan de paiement" : "Modifier le plan")
            Grid(alignment: .leading, horizontalSpacing: 10, verticalSpacing: 8) {
                GridRow { Text("Nom"); ThemedField(placeholder: "Précompte 2026…", text: $name) }
                GridRow { Text("Bénéficiaire"); ThemedField(placeholder: "Bénéficiaire", text: $payee) }
                GridRow { Text("IBAN"); ThemedField(placeholder: "facultatif", text: $iban) }
                GridRow { Text("Communication"); ThemedField(placeholder: "facultatif", text: $reference) }
                GridRow { Text("Catégorie"); CategoryField(text: $category, excluding: nil) }
                GridRow {
                    Text("Compte")
                    Picker("", selection: $accountKey) {
                        Text("— à choisir —").tag("")
                        ForEach(choices) { Text($0.name).tag($0.key) }
                    }.labelsHidden().frame(width: 280)
                }
                if plan == nil {
                    GridRow {
                        Text("Montant total")
                        HStack { ThemedField(placeholder: "0,00", text: $total).frame(width: 120); Text("€") }
                    }
                    GridRow {
                        Text("Première date")
                        DatePicker("", selection: $first, displayedComponents: .date).labelsHidden().fixedSize()
                    }
                    GridRow {
                        Text("Mensualités")
                        Stepper(value: $count, in: 1...60) { Text("\(count)") }.fixedSize()
                    }
                }
            }
            if plan == nil {
                Text("Mensualités proposées (modifiables)").font(theme.font(12, weight: .semibold))
                ScrollView {
                    VStack(spacing: 4) {
                        ForEach($rows) { $row in
                            HStack {
                                Text("\(row.id)").frame(width: 28, alignment: .leading)
                                DatePicker("", selection: $row.date, displayedComponents: .date).labelsHidden().fixedSize()
                                ThemedField(placeholder: "0,00", text: $row.amount, alignment: .trailing).frame(width: 110)
                                Text("€")
                                Spacer()
                            }
                        }
                    }
                }
                .frame(height: 180)
                Text(sumText).font(theme.font(11)).foregroundStyle(p.registerSecondaryText.color)
            }
            if let error { Text(error).foregroundStyle(p.debit.color).font(theme.font(11)) }
            HStack {
                Spacer()
                Button("Annuler") { dismiss() }.buttonStyle(ThemedButtonStyle()).keyboardShortcut(.cancelAction)
                Button(plan == nil ? "Créer le plan" : "Enregistrer") { save() }
                    .buttonStyle(ThemedButtonStyle(prominent: true)).keyboardShortcut(.defaultAction)
                    .disabled(accountKey.isEmpty || payee.trimmingCharacters(in: .whitespaces).isEmpty)
            }
        }
        .font(theme.bodyFont)
        .foregroundStyle(p.registerText.color)
        .padding(16)
        .frame(width: 560)
        .themedSurface(.inspector)
        .onAppear(perform: load)
        .onChange(of: total) { regenerate() }
        .onChange(of: count) { regenerate() }
        .onChange(of: first) { regenerate() }
    }

    private var sumText: String {
        let sum = rows.compactMap { Money.parse($0.amount) }.reduce(0, +)
        guard let t = Money.parse(total) else { return "Somme : \(Money.format(sum, currency: true))" }
        return sum == t ? "Somme : \(Money.format(sum, currency: true)) ✓"
                        : "Somme : \(Money.format(sum, currency: true)) — écart de \(Money.format(t - sum, currency: true)) avec le total"
    }

    private func load() {
        if let plan {
            name = plan.name; payee = plan.payee; iban = plan.iban; reference = plan.reference
            category = plan.category?.path ?? ""
            accountKey = plan.accountKey ?? ""
        } else {
            accountKey = accounts.first { $0.kind == .checking && !$0.hidden }?.key ?? ""
            regenerate()
        }
    }

    private func regenerate() {
        let cents = Money.parse(total) ?? 0
        let amounts = PaymentPlanMath.split(totalCents: cents, count: count)
        rows = zip(PaymentPlanMath.monthlyDates(first: first, count: count), amounts).enumerated()
            .map { Row(id: $0.offset + 1, date: $0.element.0, amount: Money.format($0.element.1)) }
    }

    private func save() {
        do {
            if let plan {
                try PaymentPlanStore.updateDetails(plan, name: name, payee: payee, iban: iban, reference: reference,
                                                   categoryPath: category, context: context)
                if accountKey != plan.accountKey { try PaymentPlanStore.move(plan, toAccountKey: accountKey, context: context) }
            } else {
                guard let cents = Money.parse(total) else { error = "Montant total illisible."; return }
                var parsed: [(date: Date, amountCents: Int)] = []
                for r in rows {
                    guard let a = Money.parse(r.amount) else { error = "Montant illisible à la ligne \(r.id)."; return }
                    parsed.append((r.date, a))
                }
                _ = try PaymentPlanStore.create(PaymentPlanStore.Draft(name: name, payee: payee, iban: iban, reference: reference,
                                                                       categoryPath: category, accountKey: accountKey,
                                                                       totalCents: cents, rows: parsed), context: context)
            }
            dismiss()
        } catch {
            self.error = error.localizedDescription
        }
    }
}
```

`InstallmentEditSheet.swift` :

```swift
import SwiftData
import SwiftUI

/// Date et montant d'une mensualité ; le reste dû peut être réparti sur les suivantes.
struct InstallmentEditSheet: View {
    var installment: PaymentPlanInstallment
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Environment(\.theme) private var theme
    @State private var date = Date()
    @State private var amount = ""
    @State private var spread = true
    @State private var error: String?

    var body: some View {
        let p = theme.palette
        VStack(alignment: .leading, spacing: 12) {
            ThemedTitle(text: "Mensualité \(installment.number)")
            Grid(alignment: .leading, horizontalSpacing: 10, verticalSpacing: 8) {
                GridRow { Text("Date"); DatePicker("", selection: $date, displayedComponents: .date).labelsHidden().fixedSize() }
                GridRow {
                    Text("Montant")
                    HStack { ThemedField(placeholder: "0,00", text: $amount, alignment: .trailing).frame(width: 120); Text("€") }
                }
            }
            Toggle("Répartir le reste sur les mensualités suivantes", isOn: $spread)
            if let error { Text(error).foregroundStyle(p.debit.color).font(theme.font(11)) }
            HStack {
                Spacer()
                Button("Annuler") { dismiss() }.buttonStyle(ThemedButtonStyle()).keyboardShortcut(.cancelAction)
                Button("Enregistrer") { save() }.buttonStyle(ThemedButtonStyle(prominent: true)).keyboardShortcut(.defaultAction)
            }
        }
        .font(theme.bodyFont)
        .foregroundStyle(p.registerText.color)
        .padding(16)
        .frame(width: 420)
        .themedSurface(.inspector)
        .onAppear { date = installment.date; amount = Money.format(installment.amountCents) }
    }

    private func save() {
        guard let cents = Money.parse(amount) else { error = "Montant illisible."; return }
        do {
            try PaymentPlanStore.update(installment, date: date, amountCents: cents, rebalance: spread, context: context)
            dismiss()
        } catch {
            self.error = error.localizedDescription
        }
    }
}
```

`PaymentPlanCloseSheet.swift` :

```swift
import SwiftData
import SwiftUI

/// Clôture anticipée : un paiement du reste dû (modifiable) remplace les mensualités restantes.
struct PaymentPlanCloseSheet: View {
    var plan: PaymentPlan
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Environment(\.theme) private var theme
    @Query(sort: [SortDescriptor(\Account.order), SortDescriptor(\Account.name)]) private var accounts: [Account]
    @State private var date = Day.normalize(Date())
    @State private var amount = ""
    @State private var accountKey = ""
    @State private var error: String?

    var body: some View {
        let p = theme.palette
        let choices = accounts.filter { $0.kind != .loan && !$0.hidden }
        VStack(alignment: .leading, spacing: 12) {
            ThemedTitle(text: "Clôturer « \(plan.name.isEmpty ? plan.payee : plan.name) »")
            Text("Les mensualités encore à payer sont remplacées par un seul paiement. Une date passée ou d'aujourd'hui crée un paiement validé ; une date future, une opération prévue.")
                .font(theme.font(11)).foregroundStyle(p.registerSecondaryText.color)
                .fixedSize(horizontal: false, vertical: true)
            Grid(alignment: .leading, horizontalSpacing: 10, verticalSpacing: 8) {
                GridRow {
                    Text("Montant")
                    HStack { ThemedField(placeholder: "0,00", text: $amount, alignment: .trailing).frame(width: 120); Text("€") }
                }
                GridRow { Text("Date"); DatePicker("", selection: $date, displayedComponents: .date).labelsHidden().fixedSize() }
                GridRow {
                    Text("Compte")
                    Picker("", selection: $accountKey) {
                        Text("— à choisir —").tag("")
                        ForEach(choices) { Text($0.name).tag($0.key) }
                    }.labelsHidden().frame(width: 260)
                }
            }
            if let error { Text(error).foregroundStyle(p.debit.color).font(theme.font(11)) }
            HStack {
                Spacer()
                Button("Annuler") { dismiss() }.buttonStyle(ThemedButtonStyle()).keyboardShortcut(.cancelAction)
                Button("Clôturer") { save() }.buttonStyle(ThemedButtonStyle(prominent: true)).keyboardShortcut(.defaultAction)
                    .disabled(accountKey.isEmpty)
            }
        }
        .font(theme.bodyFont)
        .foregroundStyle(p.registerText.color)
        .padding(16)
        .frame(width: 480)
        .themedSurface(.inspector)
        .onAppear {
            amount = Money.format(PaymentPlanStore.remainingCents(plan, context: context))
            accountKey = plan.accountKey ?? ""
        }
    }

    private func save() {
        guard let cents = Money.parse(amount) else { error = "Montant illisible."; return }
        do {
            try PaymentPlanStore.close(plan, date: date, accountKey: accountKey, amountCents: cents, context: context)
            dismiss()
        } catch {
            self.error = error.localizedDescription
        }
    }
}
```

- [ ] **Step 6: Lancer** toute la suite `scripts/test.sh` → TESTS OK.
- [ ] **Step 7: Commit** `git add -A MacMoney MacMoneyTests && git commit -m "Plans de paiement : écran, barre latérale, menu Fichier"`

---

### Task 7: Version 2.36, migration sur copie, livraison

- [ ] `project.yml` : `MARKETING_VERSION: "2.36"`, `CURRENT_PROJECT_VERSION: "56"` ; `CHANGELOG.md` : section 2.36 (module, rapprochement des opérations prévues).
- [ ] Migration : copier `Documents/COMPTES/MacMoney/` dans le scratchpad, lancer le binaire Release avec `-dataFolderPath <copie>` quelques secondes, vérifier (totaux seulement, `sqlite3`) : nombre de comptes, d'opérations, de catégories inchangés et tables `ZPAYMENTPLAN*` présentes ; `defaults export` avant / `import` après (préférences partagées).
- [ ] `scripts/test.sh` complet → TESTS OK.
- [ ] Avec l'accord déjà donné : `scripts/install.sh`, commit, `git push`, `scripts/make-dmg.sh`, `gh release create v2.36`.
