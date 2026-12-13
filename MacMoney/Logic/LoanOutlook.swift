import Foundation

/// Projection d'un prêt dans le temps (Accueil : durée restante et diminution de la charge mensuelle).
/// Exacte si les conditions du prêt sont saisies (tableau d'amortissement) ; sinon estimée d'après les
/// mois de fin saisi sur le compte (capital restant réparti), ou à défaut d'après les remboursements reçus par le
/// compte de prêt les 6 derniers mois (capital seulement, mensualité constante).
@MainActor
enum LoanOutlook {
    struct Point: Equatable {
        /// Premier jour du mois.
        var month: Date
        var paymentCents: Int
        var remainingCents: Int
    }

    struct Projection: Identifiable, Equatable {
        var key: String
        var name: String
        var colorIndex: Int
        var remainingCents: Int
        /// Mensualité du mois prochain (0 : historique insuffisant pour estimer).
        var monthlyCents: Int
        var endMonth: Date?
        var isEstimated: Bool
        /// Durée tirée du mois de fin saisi sur le compte (mensualité = capital restant / mois restants).
        var hasEndMonth: Bool = false
        var points: [Point]
        var id: String { key }
        var monthsLeft: Int { points.count }
    }

    static let historyMonths = 6
    static let maxMonths = 600

    /// Prêts (comptes de type prêt visibles) encore dus, dans l'ordre d'affichage ; l'indice de couleur suit cet ordre.
    static func projections(_ accounts: [Account], today: Date = Date()) -> [Projection] {
        accounts.filter { $0.kind == .loan && !$0.hidden }
            .sorted { ($0.order, $0.name) < ($1.order, $1.name) }
            .enumerated()
            .compactMap { project($1, colorIndex: $0, today: today) }
    }

    static func project(_ account: Account, colorIndex: Int = 0, today: Date = Date()) -> Projection? {
        let day = Day.normalize(today)
        if account.hasLoanSchedule, let p = account.loanTerms?.parameters {
            let r = Amortization.schedule(p)
            if r.isUsable {
                let future = r.installments.filter { $0.date > day }
                guard !future.isEmpty else { return nil }
                let points = future.map { Point(month: monthStart($0.date), paymentCents: $0.totalCents, remainingCents: $0.remainingCents) }
                return Projection(key: account.key, name: account.name, colorIndex: colorIndex,
                                  remainingCents: Amortization.remaining(r.installments, principalCents: p.principalCents, at: day),
                                  monthlyCents: future[0].totalCents, endMonth: points.last?.month,
                                  isEstimated: false, points: points)
            }
        }
        let remaining = -AccountBalance.fromTransactions(account, today: day)
        guard remaining > 0 else { return nil }
        let current = monthStart(day)
        if let end = account.loanEndMonth.map(monthStart), end > current,
           let n = Day.calendar.dateComponents([.month], from: current, to: end).month, n > 0 {
            let base = remaining / n
            var left = remaining
            let points: [Point] = (1...n).map { i in
                let pay = i == n ? left : base
                left -= pay
                return Point(month: Day.calendar.date(byAdding: .month, value: i, to: current) ?? end,
                             paymentCents: pay, remainingCents: left)
            }
            return Projection(key: account.key, name: account.name, colorIndex: colorIndex, remainingCents: remaining,
                              monthlyCents: points[0].paymentCents, endMonth: points.last?.month,
                              isEstimated: true, hasEndMonth: true, points: points)
        }
        let monthly = estimatedMonthlyCents(account, today: day)
        var points: [Point] = []
        if monthly > 0 {
            var left = remaining
            var month = monthStart(day)
            while left > 0 && points.count < maxMonths {
                month = Day.calendar.date(byAdding: .month, value: 1, to: month) ?? month
                let pay = min(monthly, left)
                left -= pay
                points.append(Point(month: month, paymentCents: pay, remainingCents: left))
            }
        }
        return Projection(key: account.key, name: account.name, colorIndex: colorIndex, remainingCents: remaining,
                          monthlyCents: monthly, endMonth: points.last?.month, isEstimated: true, points: points)
    }

    /// Remboursements (crédits réels) des 6 derniers mois, divisés par le nombre de mois où il y en a eu.
    static func estimatedMonthlyCents(_ account: Account, today: Date) -> Int {
        let since = Day.calendar.date(byAdding: .month, value: -historyMonths, to: today) ?? today
        let credits = account.transactions.filter { !$0.isPlanned && $0.amountCents > 0 && $0.date > since && $0.date <= today }
        let months = Set(credits.map { monthStart($0.date) })
        guard !months.isEmpty else { return 0 }
        return credits.reduce(0) { $0 + $1.amountCents } / months.count
    }

    /// Charge mensuelle totale par mois et par prêt, du mois prochain à la fin du dernier prêt.
    struct ChargeCell: Identifiable, Equatable {
        var month: Date
        var key: String
        var paymentCents: Int
        var id: String { "\(key)#\(month.timeIntervalSinceReferenceDate)" }
    }

    /// Grille complète mois × prêt (0 après la fin d'un prêt) : l'empilement reste continu.
    static func charge(_ projections: [Projection]) -> [ChargeCell] {
        let months = Set(projections.flatMap { $0.points.map(\.month) }).sorted()
        return months.flatMap { m in
            projections.map { p in
                ChargeCell(month: m, key: p.key, paymentCents: p.points.first { $0.month == m }?.paymentCents ?? 0)
            }
        }
    }

    /// Premier jour du mois, à la convention des jours de l'application (`Day.make`).
    static func monthStart(_ date: Date) -> Date {
        let c = Day.calendar.dateComponents([.year, .month], from: date)
        return Day.make(c.year ?? 2000, c.month ?? 1, 1)
    }
}
