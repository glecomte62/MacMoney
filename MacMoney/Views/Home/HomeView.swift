import SwiftData
import SwiftUI

struct HomeView: View {
    /// Clé du compte à ouvrir.
    var onOpenAccount: (String) -> Void
    @Environment(\.theme) private var theme
    @Query(sort: [SortDescriptor(\Account.order), SortDescriptor(\Account.name)]) private var accounts: [Account]

    var body: some View {
        let p = theme.palette
        let visible = accounts.filter { !$0.hidden }
        let balances = Dictionary(visible.map { ($0.key, SidebarModel.balance($0)) }, uniquingKeysWith: { x, _ in x })
        let total = visible.filter(\.includedInTotal).reduce(0) { $0 + (balances[$1.key] ?? 0) }
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                if visible.isEmpty {
                    EmptyStateView(title: "Aucun compte",
                                   message: "Clic droit dans la barre latérale, « Nouveau compte… », ou importez vos données d'iCompta.",
                                   value: 20)
                        .frame(minHeight: 320)
                } else {
                    HStack(alignment: .center, spacing: 24) {
                        BanknoteStackView(tier: Banknotes.tier(totalCents: total), width: 150)
                        VStack(alignment: .leading, spacing: 4) {
                            ThemedTitle(text: "Soldes au \(Day.format(Date()))")
                            Text(Money.format(total, currency: true))
                                .font(theme.font(28, weight: .semibold)).monospacedDigit()
                                .foregroundStyle((total < 0 ? p.debit : p.registerText).color)
                            Text("Total des comptes inclus").font(theme.font(11)).foregroundStyle(p.registerSecondaryText.color)
                        }
                    }
                    .padding(.bottom, 4)
                }
                if !visible.isEmpty {
                VStack(spacing: 0) {
                    ForEach(Array(visible.enumerated()), id: \.element.key) { i, a in
                        let b = balances[a.key] ?? 0
                        Button { onOpenAccount(a.key) } label: {
                            HStack(spacing: 8) {
                                Circle().fill(a.displayColorHex.color).frame(width: 10, height: 10)
                                Image(systemName: a.displaySymbol).frame(width: 18)
                                Text(a.name)
                                Spacer()
                                Text(Money.format(b, currency: true)).monospacedDigit()
                                    .foregroundStyle((b < 0 ? p.debit : p.registerText).color)
                            }
                            .padding(.horizontal, 10).padding(.vertical, 4 + theme.rowPadding)
                            .background((theme.alternatingRows && i % 2 == 1 ? p.paperAlt : p.paper).color)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                    HStack {
                        Text("Total").font(theme.font(13, weight: .semibold))
                        Spacer()
                        Text(Money.format(total, currency: true)).font(theme.font(13, weight: .semibold)).monospacedDigit()
                            .foregroundStyle((total < 0 ? p.debit : p.registerText).color)
                    }
                    .padding(10)
                    .background(p.paper.color)
                    .overlay(alignment: .top) { Rectangle().fill(p.paperLine.color).frame(height: 1) }
                }
                .font(theme.font(13))
                .foregroundStyle(p.registerText.color)
                .background(PaperBackground())
                .clipShape(RoundedRectangle(cornerRadius: theme.style.cornerRadius, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: theme.style.cornerRadius, style: .continuous).strokeBorder(p.fieldBorder.color))
                .shadow(color: .black.opacity(theme.style.relief ? 0.2 : 0), radius: 3, y: 2)
                .frame(maxWidth: 560)
                Text("Cliquez sur un compte pour ouvrir son registre.")
                    .font(theme.font(11)).foregroundStyle(p.registerSecondaryText.color)
                }
            }
            .padding(20)
            .frame(maxWidth: .infinity, alignment: .topLeading)
        }
        .themedSurface(.window)
        .navigationTitle("Accueil")
    }
}
