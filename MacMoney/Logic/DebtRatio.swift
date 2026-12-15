import Foundation

/// Taux d'endettement : mensualités des prêts (capital et intérêts) ÷ revenus, en moyenne sur les derniers mois
/// complets, d'après les opérations comptées dans les rapports.
enum DebtRatio {
    struct Result: Equatable {
        /// Moyennes mensuelles (centimes, positives).
        var paymentsCents: Int
        var incomeCents: Int
        var months: [ReportMonth]
        /// En % arrondi ; nil sans revenus.
        var percent: Int? {
            guard incomeCents > 0 else { return nil }
            return Int((Double(paymentsCents) / Double(incomeCents) * 100).rounded())
        }
    }

    /// Mots qui désignent un remboursement de prêt dans le chemin de la catégorie (sans casse ni accents).
    static let loanWords = ["credit", "emprunt", "pret", "interet", "hypothe"]

    static func isLoanPayment(_ e: ReportEntry) -> Bool {
        let path = ImportPipeline.normalize(e.fullPath.joined(separator: " "))
        return loanWords.contains { path.contains($0) }
    }

    /// `count` derniers mois complets avant `today`.
    static func compute(_ entries: [ReportEntry], today: Date = Date(), count: Int = 3) -> Result {
        let months = ReportMonth(containing: today).previous.lastMonths(count)
        guard let first = months.first, let last = months.last else { return Result(paymentsCents: 0, incomeCents: 0, months: []) }
        let inRange = entries.filter { Reports.inRange($0, first.start, last.end) }
        let payments = inRange.filter(isLoanPayment).reduce(0) { $0 + $1.expenseCents }
        let income = inRange.filter { $0.root != Reports.transfers }.reduce(0) { $0 + $1.incomeCents }
        let n = Double(months.count)
        return Result(paymentsCents: Int((Double(payments) / n).rounded()), incomeCents: Int((Double(income) / n).rounded()),
                      months: months)
    }

    enum Level { case low, medium, high }

    /// Repères courants des banques : jusqu'à 33 %, jusqu'à 40 %, au-delà.
    static func level(_ percent: Int) -> Level {
        percent <= 33 ? .low : (percent <= 40 ? .medium : .high)
    }
}
