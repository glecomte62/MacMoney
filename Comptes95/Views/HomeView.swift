import SwiftData
import SwiftUI

struct HomeView: View {
    var onOpenAccount: (PersistentIdentifier) -> Void
    @Query(sort: [SortDescriptor(\Account.order), SortDescriptor(\Account.name)]) private var accounts: [Account]

    var body: some View {
        let visible = accounts.filter { !$0.hidden }
        let today = Date()
        let balances = Dictionary(visible.map { a in
            (a.persistentModelID, Ledger.summary(opening: a.openingBalanceCents, entries: a.transactions.map(\.ledgerEntry), today: today).today)
        }, uniquingKeysWith: { x, _ in x })
        let total = visible.filter(\.includedInTotal).reduce(0) { $0 + (balances[$1.persistentModelID] ?? 0) }
        VStack(alignment: .leading, spacing: 8) {
            Text("Soldes au \(Day.format(Date()))").font(Win95.fontBold)
            Win95Panel(style: .sunken) {
                ScrollView {
                    VStack(spacing: 0) {
                        ForEach(Array(visible.enumerated()), id: \.element.persistentModelID) { i, a in
                            let b = balances[a.persistentModelID] ?? 0
                            HStack {
                                Image(systemName: a.kind.symbol).foregroundStyle(Win95.navy).frame(width: 18)
                                Text(a.name)
                                Spacer()
                                Text(Money.format(b, currency: true)).foregroundStyle(b < 0 ? Win95.debit : .black).monospacedDigit()
                            }
                            .padding(.horizontal, 6).padding(.vertical, 3)
                            .background(i % 2 == 0 ? Win95.ledgerAlt : .white)
                            .contentShape(Rectangle())
                            .onTapGesture(count: 2) { onOpenAccount(a.persistentModelID) }
                        }
                        HStack {
                            Text("Total").font(Win95.fontBold)
                            Spacer()
                            Text(Money.format(total, currency: true)).font(Win95.fontBold).monospacedDigit()
                        }
                        .padding(6)
                        .overlay(alignment: .top) { Rectangle().fill(Win95.shadow).frame(height: 1) }
                    }
                }
            }
            .frame(maxWidth: 520)
            Text("Double-cliquez sur un compte pour ouvrir son registre.").font(Win95.fontSmall).foregroundStyle(Win95.darkShadow)
        }
        .padding(12)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}
