import Foundation
import SwiftData

@MainActor
enum SidebarModel {
    static let ungroupedTitle = "Sans groupe"

    struct Section: Identifiable {
        enum ID: Hashable { case group(PersistentIdentifier), ungrouped }
        var id: ID
        var title: String
        var group: AccountGroup?
        var accounts: [Account]
        /// Total du groupe (comptes inclus dans le total, cachés compris), comme l'en-tête de groupe d'iCompta.
        var total = 0
    }

    /// Une section par groupe (même vide, pour pouvoir y déposer un compte), puis « Sans groupe » s'il n'est pas vide.
    /// `balance` : solde d'un compte (par défaut recalculé ; les vues passent celui du `DataCache`).
    static func sections(accounts: [Account], groups: [AccountGroup], showHidden: Bool, today: Date = Date(),
                         balance: ((Account) -> Int)? = nil) -> [Section] {
        let visible = showHidden ? accounts : accounts.filter { !$0.hidden }
        let balanceOf = balance ?? { Self.balance($0, today: today) }
        func total(_ g: AccountGroup?) -> Int {
            AccountOrdering.block(accounts, group: g).filter(\.includedInTotal).reduce(0) { $0 + balanceOf($1) }
        }
        var result = groups.sorted(by: AccountOrdering.inDisplayOrder).map { g in
            Section(id: .group(g.persistentModelID), title: g.name, group: g,
                    accounts: AccountOrdering.block(visible, group: g), total: total(g))
        }
        let free = AccountOrdering.block(visible, group: nil)
        if !free.isEmpty { result.append(Section(id: .ungrouped, title: ungroupedTitle, group: nil, accounts: free, total: total(nil))) }
        return result
    }

    /// Accueil : sections de la barre latérale sans les groupes masqués de l'Accueil (archives), ni les comptes
    /// cachés, ni les sections dont aucun compte ne compte dans le total (ex. titulaire repris d'iCompta).
    static func homeSections(accounts: [Account], groups: [AccountGroup], hiddenOnHome: (String) -> Bool,
                             today: Date = Date(), balance: ((Account) -> Int)? = nil) -> [Section] {
        sections(accounts: accounts, groups: groups, showHidden: false, today: today, balance: balance).filter { s in
            !(s.group.map { hiddenOnHome($0.name) } ?? false) && s.accounts.contains(where: \.includedInTotal)
        }
    }

    /// Total de tous les comptes inclus dans le total (« Tous les comptes » d'iCompta).
    static func grandTotal(accounts: [Account], today: Date = Date(), balance: ((Account) -> Int)? = nil) -> Int {
        let balanceOf = balance ?? { Self.balance($0, today: today) }
        return accounts.filter(\.includedInTotal).reduce(0) { $0 + balanceOf($1) }
    }

    /// Solde affiché (prêts : − capital restant dû). Voir `AccountBalance`.
    static func balance(_ account: Account, today: Date = Date()) -> Int {
        AccountBalance.current(account, today: today)
    }
}
