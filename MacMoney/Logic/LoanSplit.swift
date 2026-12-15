import Foundation

/// Mensualité de prêt ventilée : capital vers le compte de prêt, intérêts et assurance en dépenses.
enum LoanSplit {
    struct Amounts: Equatable {
        /// Signés comme l'opération (négatifs pour une mensualité payée).
        var principalCents: Int
        var interestCents: Int
        var insuranceCents: Int
    }

    /// Échéance du tableau pour une opération : celle du même mois, sinon la plus proche.
    static func installment(for date: Date, in installments: [Installment]) -> Installment? {
        let cal = Day.calendar
        let month = cal.dateComponents([.year, .month], from: date)
        if let same = installments.first(where: { cal.dateComponents([.year, .month], from: $0.date) == month }) { return same }
        return installments.min { abs($0.date.timeIntervalSince(date)) < abs($1.date.timeIntervalSince(date)) }
    }

    /// Le capital est ce qui reste de l'opération une fois les intérêts et l'assurance retirés (`interest` et
    /// `insurance` en valeurs positives) : le total de l'opération ne change pas.
    static func amounts(totalCents: Int, interestCents: Int, insuranceCents: Int) -> Amounts {
        let sign = totalCents < 0 ? -1 : 1
        let interest = sign * abs(interestCents), insurance = sign * abs(insuranceCents)
        return Amounts(principalCents: totalCents - interest - insurance, interestCents: interest, insuranceCents: insurance)
    }

    /// Catégorie probable parmi des chemins (« Parent › Enfant ») : tous les mots de `required`, et de préférence
    /// un mot de `preferred` ; nil si aucune.
    static func guessCategory(paths: [String], required: [String], preferred: [String]) -> Int? {
        let normalized = paths.map(ImportPipeline.normalize)
        let candidates = normalized.indices.filter { i in required.allSatisfy { normalized[i].contains($0) } }
        return candidates.first { i in preferred.contains { normalized[i].contains($0) } } ?? candidates.first
    }

    static let loanWords = ["pret", "credit", "emprunt", "hypothe"]

    static func guessInterest(paths: [String]) -> Int? {
        guessCategory(paths: paths, required: ["interet"], preferred: loanWords)
    }

    /// Assurance de prêt seulement : une assurance quelconque (habitation, auto) n'est pas proposée.
    static func guessInsurance(paths: [String]) -> Int? {
        let normalized = paths.map(ImportPipeline.normalize)
        return normalized.indices.first { i in
            normalized[i].contains("assurance") && loanWords.contains { normalized[i].contains($0) }
        }
    }
}
