import Foundation
import Observation
import SwiftData

/// Résultats coûteux calculés sur toutes les opérations (soldes des comptes, projections des prêts, charges fixes),
/// gardés jusqu'au prochain enregistrement de la base, à une annulation ou à un changement de jour.
/// Sans lui, chaque clic qui redessine la barre latérale ou l'Accueil relisait les ~10 000 opérations plusieurs fois.
@MainActor @Observable
final class DataCache {
    /// Lu par chaque accès : les vues qui s'en servent sont redessinées quand le cache est vidé.
    private(set) var generation = 0
    @ObservationIgnored private var balances: [PersistentIdentifier: Int] = [:]
    @ObservationIgnored private var clearedBalances: [PersistentIdentifier: Int] = [:]
    @ObservationIgnored private var memo: [String: Any] = [:]
    @ObservationIgnored private var day = Day.normalize(Date())
    @ObservationIgnored private var observers: [NSObjectProtocol] = []

    /// `observe` faux : aucun abonnement (tests, aperçus) ; le cache n'est alors vidé que par `invalidate()`.
    init(observe: Bool = true) {
        guard observe else { return }
        let center = NotificationCenter.default
        for name in [ModelContext.didSave, .NSUndoManagerDidUndoChange, .NSUndoManagerDidRedoChange] {
            observers.append(center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.invalidate() }
            })
        }
    }

    func invalidate() {
        balances.removeAll()
        clearedBalances.removeAll()
        memo.removeAll()
        generation += 1
    }

    /// Solde affiché du compte (voir `AccountBalance.current`).
    func balance(_ account: Account) -> Int {
        _ = generation
        rollDay()
        if let v = balances[account.persistentModelID] { return v }
        let v = AccountBalance.current(account, today: day)
        balances[account.persistentModelID] = v
        return v
    }

    /// Solde validé du compte (voir `AccountBalance.cleared`).
    func clearedBalance(_ account: Account) -> Int {
        _ = generation
        rollDay()
        if let v = clearedBalances[account.persistentModelID] { return v }
        let v = AccountBalance.cleared(account, today: day)
        clearedBalances[account.persistentModelID] = v
        return v
    }

    /// Valeur calculée une fois par état de la base ; `key` doit décrire tout ce dont le calcul dépend.
    func value<T>(_ key: String, compute: () -> T) -> T {
        _ = generation
        rollDay()
        if let v = memo[key] as? T { return v }
        let v = compute()
        memo[key] = v
        return v
    }

    /// Comme `value`, mais un échec n'est pas gardé : il est recalculé au prochain accès et son erreur est rendue
    /// (un `try?` dans `value` gardait `nil` jusqu'au prochain enregistrement : écran vide sans explication).
    func attempt<T>(_ key: String, compute: () throws -> T) -> Swift.Result<T, Error> {
        _ = generation
        rollDay()
        if let v = memo[key] as? T { return .success(v) }
        do {
            let v = try compute()
            memo[key] = v
            return .success(v)
        } catch {
            return .failure(error)
        }
    }

    /// Retire une seule valeur (recalculée au prochain accès), sans redessiner les vues qui lisent le cache.
    func forget(_ key: String) { memo.removeValue(forKey: key) }

    private func rollDay() {
        let today = Day.normalize(Date())
        if today != day { balances.removeAll(); clearedBalances.removeAll(); memo.removeAll(); day = today }
    }
}
