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
