import Foundation

@MainActor
enum SidebarModel {
    static let ungroupedID = "sans-groupe"
    static let ungroupedTitle = "Sans groupe"

    struct Section: Identifiable {
        var id: String
        var title: String
        var group: AccountGroup?
        var accounts: [Account]
    }

    /// Une section par groupe (même vide, pour pouvoir y déposer un compte), puis « Sans groupe » s'il n'est pas vide.
    static func sections(accounts: [Account], groups: [AccountGroup], showHidden: Bool) -> [Section] {
        let visible = showHidden ? accounts : accounts.filter { !$0.hidden }
        var result = groups.sorted { ($0.order, $0.name) < ($1.order, $1.name) }.map { g in
            Section(id: "groupe-\(g.persistentModelID.hashValue)", title: g.name, group: g,
                    accounts: AccountOrdering.block(visible, group: g))
        }
        let free = AccountOrdering.block(visible, group: nil)
        if !free.isEmpty { result.append(Section(id: ungroupedID, title: ungroupedTitle, group: nil, accounts: free)) }
        return result
    }

    /// Solde à la date du jour (opérations futures exclues).
    static func balance(_ account: Account, today: Date = Date()) -> Int {
        Ledger.summary(opening: account.openingBalanceCents, entries: account.transactions.map(\.ledgerEntry), today: today).today
    }
}
