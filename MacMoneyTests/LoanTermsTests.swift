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
