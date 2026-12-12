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
