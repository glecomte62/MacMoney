import Foundation

/// Solde affiché d'un compte : barre latérale, accueil, total.
enum AccountBalance {
    /// Solde initial + opérations réelles jusqu'à aujourd'hui. Comme iCompta, les opérations prévues (échéances non
    /// validées) sont exclues, même passées : elles ne comptent qu'une fois validées.
    static func fromTransactions(_ account: Account, today: Date = Date()) -> Int {
        let limit = Day.normalize(today)
        return account.openingBalanceCents + account.transactions.reduce(0) { !$1.isPlanned && $1.date <= limit ? $0 + $1.amountCents : $0 }
    }

    /// Solde validé (comme iCompta) : solde initial + opérations pointées ou rapprochées, quelle que soit leur date.
    /// Prêt avec tableau : − capital restant dû, comme le solde.
    static func cleared(_ account: Account, today: Date = Date()) -> Int {
        if let remaining = remainingPrincipal(account, today: today) { return -remaining }
        return account.openingBalanceCents + account.transactions.reduce(0) { !$1.isPlanned && $1.status != .none ? $0 + $1.amountCents : $0 }
    }

    /// Capital restant dû selon le tableau ; nil si le compte n'a pas de tableau utilisable.
    static func remainingPrincipal(_ account: Account, today: Date = Date()) -> Int? {
        guard account.hasLoanSchedule, let p = account.loanTerms?.parameters else { return nil }
        let result = Amortization.schedule(p)
        guard result.isUsable else { return nil }
        return Amortization.remaining(result.installments, principalCents: p.principalCents, at: today)
    }

    /// Prêt avec tableau : − capital restant dû ; compte Placements avec des titres : espèces + valeur des titres
    /// (voir `PortfolioStore.summary`) ; sinon solde des opérations.
    @MainActor
    static func current(_ account: Account, today: Date = Date()) -> Int {
        if let remaining = remainingPrincipal(account, today: today) { return -remaining }
        if account.kind == .investment, !account.securities.isEmpty {
            return fromTransactions(account, today: today) + PortfolioStore.summary(account, today: today).securitiesCents
        }
        return fromTransactions(account, today: today)
    }
}
