import Foundation

/// Solde affiché d'un compte : barre latérale, accueil, total.
enum AccountBalance {
    /// Solde initial + opérations jusqu'à aujourd'hui (opérations futures exclues).
    static func fromTransactions(_ account: Account, today: Date = Date()) -> Int {
        let limit = Day.normalize(today)
        return account.openingBalanceCents + account.transactions.reduce(0) { $1.date <= limit ? $0 + $1.amountCents : $0 }
    }

    /// Capital restant dû selon le tableau ; nil si le compte n'a pas de tableau utilisable.
    static func remainingPrincipal(_ account: Account, today: Date = Date()) -> Int? {
        guard account.hasLoanSchedule, let p = account.loanTerms?.parameters else { return nil }
        let result = Amortization.schedule(p)
        guard result.isUsable else { return nil }
        return Amortization.remaining(result.installments, principalCents: p.principalCents, at: today)
    }

    /// Prêt avec tableau : − capital restant dû ; sinon solde des opérations.
    static func current(_ account: Account, today: Date = Date()) -> Int {
        if let remaining = remainingPrincipal(account, today: today) { return -remaining }
        return fromTransactions(account, today: today)
    }
}
