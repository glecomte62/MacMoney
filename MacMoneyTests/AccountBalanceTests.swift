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

    func testClearedBalanceCountsOnlyClearedOrReconciled() {
        let a = Account(name: "Courant fictif", kind: .checking); ctx.insert(a)
        a.openingBalanceCents = 10_000
        addTransaction(a, -2_500, Day.make(2027, 1, 10))                        // non pointée
        addTransaction(a, -1_000, Day.make(2027, 1, 11)); a.transactions.last?.status = .cleared
        addTransaction(a, -500, Day.make(2027, 3, 1)); a.transactions.last?.status = .reconciled   // future, comptée
        addTransaction(a, -300, Day.make(2027, 1, 12))
        a.transactions.last?.status = .cleared; a.transactions.last?.isPlanned = true            // échéance : jamais
        XCTAssertEqual(AccountBalance.cleared(a, today: Day.make(2027, 2, 1)), 8_500)
        XCTAssertEqual(AccountBalance.current(a, today: Day.make(2027, 2, 1)), 6_500)
    }

    func testSidebarBalancePreferenceIsKept() {
        let suite = "mm-sidebar-\(UUID().uuidString)"
        let prefs = AppPreferences(defaults: UserDefaults(suiteName: suite)!)
        XCTAssertEqual(prefs.sidebarBalance, .balance)
        prefs.sidebarBalance = .both
        XCTAssertEqual(AppPreferences(defaults: UserDefaults(suiteName: suite)!).sidebarBalance, .both)
        UserDefaults().removePersistentDomain(forName: suite)
    }
}
