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
        XCTAssertEqual(Rate.format(3450), "3,45\u{00A0}%")
        XCTAssertEqual(Rate.format(3000), "3\u{00A0}%")
        XCTAssertEqual(Rate.format(360), "0,36\u{00A0}%")
        XCTAssertEqual(Rate.format(1), "0,001\u{00A0}%")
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
