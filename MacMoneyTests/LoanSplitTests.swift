import XCTest
@testable import MacMoney

final class LoanSplitTests: XCTestCase {
    func inst(_ n: Int, _ m: Int, interest: Int, insurance: Int = 0) -> Installment {
        Installment(number: n, date: Day.make(2026, m, 5), paymentCents: 40_000, principalCents: 40_000 - interest,
                    interestCents: interest, insuranceCents: insurance, remainingCents: 0)
    }

    func testInstallmentSameMonthElseNearest() {
        let all = [inst(1, 10, interest: 900), inst(2, 11, interest: 880), inst(3, 12, interest: 860)]
        XCTAssertEqual(LoanSplit.installment(for: Day.make(2026, 11, 28), in: all)?.number, 2)
        XCTAssertEqual(LoanSplit.installment(for: Day.make(2027, 2, 1), in: all)?.number, 3)
        XCTAssertNil(LoanSplit.installment(for: Day.make(2026, 11, 28), in: []))
    }

    func testAmountsKeepTotal() {
        let a = LoanSplit.amounts(totalCents: -46_306, interestCents: 8_012, insuranceCents: 1_500)
        XCTAssertEqual(a, .init(principalCents: -36_794, interestCents: -8_012, insuranceCents: -1_500))
        XCTAssertEqual(a.principalCents + a.interestCents + a.insuranceCents, -46_306)
        XCTAssertEqual(LoanSplit.amounts(totalCents: -1_000, interestCents: 0, insuranceCents: 0).principalCents, -1_000)
    }

    func testGuessCategories() {
        let paths = ["Assurances › Habitation", "Banque › Intérêts débiteurs", "Crédits & emprunts › Intérêts prêt",
                     "Crédits & emprunts › Assurance prêt"]
        XCTAssertEqual(LoanSplit.guessInterest(paths: paths), 2)
        XCTAssertEqual(LoanSplit.guessInsurance(paths: paths), 3)
        XCTAssertNil(LoanSplit.guessInsurance(paths: ["Assurances › Habitation"]))
        XCTAssertEqual(LoanSplit.guessInterest(paths: ["Banque › Intérêts"]), 0)
    }
}
