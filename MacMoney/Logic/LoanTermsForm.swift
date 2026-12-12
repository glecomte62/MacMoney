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
