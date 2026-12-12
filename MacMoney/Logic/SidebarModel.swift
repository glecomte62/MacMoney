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
    }

    /// Une section par groupe (même vide, pour pouvoir y déposer un compte), puis « Sans groupe » s'il n'est pas vide.
    static func sections(accounts: [Account], groups: [AccountGroup], showHidden: Bool) -> [Section] {
        let visible = showHidden ? accounts : accounts.filter { !$0.hidden }
        var result = groups.sorted(by: AccountOrdering.inDisplayOrder).map { g in
            Section(id: .group(g.persistentModelID), title: g.name, group: g,
                    accounts: AccountOrdering.block(visible, group: g))
        }
        let free = AccountOrdering.block(visible, group: nil)
        if !free.isEmpty { result.append(Section(id: .ungrouped, title: ungroupedTitle, group: nil, accounts: free)) }
        return result
    }

    /// Solde à la date du jour (opérations futures exclues).
    static func balance(_ account: Account, today: Date = Date()) -> Int {
        let limit = Day.normalize(today)
        return account.openingBalanceCents + account.transactions.reduce(0) { $1.date <= limit ? $0 + $1.amountCents : $0 }
    }
}
