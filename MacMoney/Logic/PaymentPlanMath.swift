import Foundation

/// Plans de paiement : calculs sans base de données.
enum PaymentPlanMath {
    enum Status: Equatable { case planned, late, paid, missing, cancelled }
    enum RebalanceError: Error, Equatable { case exceedsRemaining }

    /// Mensualités égales au centime inférieur, l'écart d'arrondi sur la dernière.
    static func split(totalCents: Int, count: Int) -> [Int] {
        guard count > 0 else { return [] }
        let base = max(0, totalCents) / count
        return Array(repeating: base, count: count - 1) + [max(0, totalCents) - base * (count - 1)]
    }

    /// Même jour chaque mois (ramené au dernier jour des mois plus courts).
    static func monthlyDates(first: Date, count: Int) -> [Date] {
        let cal = Day.calendar
        let day = cal.component(.day, from: first)
        let startOfMonth = cal.date(from: cal.dateComponents([.year, .month], from: first)) ?? first
        return (0..<max(0, count)).compactMap { i in
            guard let month = cal.date(byAdding: .month, value: i, to: startOfMonth),
                  let length = cal.range(of: .day, in: .month, for: month)?.count else { return nil }
            var c = cal.dateComponents([.year, .month], from: month)
            c.day = min(day, length)
            return cal.date(from: c).map(Day.normalize)
        }
    }

    /// `changed` reçoit `newAmount` ; le reste dû est réparti à parts égales sur les lignes suivantes non verrouillées
    /// (écart sur la dernière). Sans ligne suivante libre, le montant est pris tel quel.
    static func rebalance(amounts: [Int], locked: Set<Int>, changed: Int, newAmount: Int, totalCents: Int) throws -> [Int] {
        var result = amounts
        result[changed] = newAmount
        let free = result.indices.filter { $0 > changed && !locked.contains($0) }
        guard !free.isEmpty else { return result }
        let fixed = result.indices.filter { !free.contains($0) }.reduce(0) { $0 + result[$1] }
        let rest = totalCents - fixed
        guard rest >= 0 else { throw RebalanceError.exceedsRemaining }
        for (i, amount) in zip(free, split(totalCents: rest, count: free.count)) { result[i] = amount }
        return result
    }

    static func status(isCancelled: Bool, exists: Bool, isPlanned: Bool, date: Date, today: Date) -> Status {
        if isCancelled { return .cancelled }
        if !exists { return .missing }
        if !isPlanned { return .paid }
        return Day.normalize(date) < Day.normalize(today) ? .late : .planned
    }
}
