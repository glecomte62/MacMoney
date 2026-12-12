import SwiftData
import SwiftUI

/// Pièce : dorée de 10 centimes à 2 €, cuivrée en dessous.
struct CoinView: View {
    var cents: Int
    var size: CGFloat = 34

    var body: some View {
        let gold = cents >= 10
        ZStack {
            Circle().fill(RadialGradient(colors: gold ? [Color(hex: 0xFFF0B8), Color(hex: 0xD9A62E)] : [Color(hex: 0xF2C29B), Color(hex: 0xA8603A)],
                                         center: UnitPoint(x: 0.35, y: 0.3), startRadius: 1, endRadius: size * 0.7))
            Circle().strokeBorder(Color(hex: gold ? 0xA9741A : 0x7E4428), lineWidth: max(1, size * 0.06))
            Text(cents >= 100 ? "\(cents / 100)" : "\(cents)")
                .font(.system(size: size * 0.36, weight: .bold, design: .rounded))
                .foregroundStyle(Color(hex: gold ? 0x7A520E : 0x5C2E17))
        }
        .frame(width: size, height: size)
        .accessibilityElement()
        .accessibilityLabel("Pièce de \(WalletCount.label(cents))")
    }
}

/// En-tête du registre d'un compte Espèces : illustration, dernier comptage, bouton de comptage.
struct CashHeaderView: View {
    var account: Account
    var onCount: () -> Void
    @Environment(\.theme) private var theme

    var body: some View {
        let p = theme.palette
        HStack(spacing: 16) {
            ZStack(alignment: .bottomTrailing) {
                BanknoteStackView(tier: 2, width: 110)
                HStack(spacing: -8) { CoinView(cents: 200, size: 28); CoinView(cents: 50, size: 24) }.offset(x: 6, y: 4)
            }
            .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text("Espèces").font(theme.font(15, weight: .semibold))
                if let last = account.latestCashCount {
                    Text("Dernier comptage le \(Day.format(last.date)) : \(Money.format(last.totalCents, currency: true))")
                    Text(last.differenceCents == 0 ? "Conforme au solde de ce jour-là."
                         : "Écart avec le solde de ce jour-là : \(Money.format(last.differenceCents, currency: true))")
                        .foregroundStyle((last.differenceCents == 0 ? p.credit : p.debit).color)
                } else {
                    Text("Pas encore de comptage du portefeuille.").foregroundStyle(p.registerSecondaryText.color)
                }
            }
            .font(theme.font(12))
            Spacer()
            Button("Compter le portefeuille…", action: onCount).buttonStyle(ThemedButtonStyle(prominent: true))
        }
        .foregroundStyle(p.registerText.color)
        .padding(.horizontal, 16).padding(.vertical, 10)
        .background(p.paperAlt.color)
    }
}

/// Comptage des billets et pièces : total, écart avec le solde, mémorisé avec sa date. Aucune opération créée.
struct WalletCountSheet: View {
    var account: Account
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Environment(\.theme) private var theme
    @State private var counts: [Int: Int] = [:]
    @State private var error: String?

    var body: some View {
        let p = theme.palette
        let total = WalletCount.total(counts)
        let balance = AccountBalance.current(account)
        let diff = total - balance
        VStack(alignment: .leading, spacing: 10) {
            ThemedTitle(text: "Compter le portefeuille — \(account.name)")
            HStack(alignment: .top, spacing: 24) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Billets").font(theme.font(12, weight: .semibold))
                    ForEach(WalletCount.notes, id: \.self) { d in
                        row(d) { BanknoteView(value: d / 100, width: 64) }
                    }
                }
                VStack(alignment: .leading, spacing: 6) {
                    Text("Pièces").font(theme.font(12, weight: .semibold))
                    ForEach(WalletCount.coins, id: \.self) { d in
                        row(d) { CoinView(cents: d, size: 28).frame(width: 64) }
                    }
                }
            }
            Divider()
            Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 4) {
                GridRow { Text("Compté"); Text(Money.format(total, currency: true)).monospacedDigit().fontWeight(.semibold) }
                GridRow { Text("Solde du compte"); Text(Money.format(balance, currency: true)).monospacedDigit() }
                GridRow {
                    Text("Écart")
                    Text(diff == 0 ? "aucun" : Money.format(diff, currency: true)).monospacedDigit()
                        .foregroundStyle((diff == 0 ? p.credit : p.debit).color)
                }
            }
            Text("Contrôle seulement : aucune opération n'est créée.").font(theme.font(11)).foregroundStyle(p.registerSecondaryText.color)
            if let error { Text(error).foregroundStyle(p.debit.color) }
            HStack {
                Button("Tout remettre à zéro") { counts = [:] }.buttonStyle(ThemedButtonStyle())
                Spacer()
                Button("Annuler") { dismiss() }.keyboardShortcut(.cancelAction).buttonStyle(ThemedButtonStyle())
                Button("Enregistrer le comptage", action: save).keyboardShortcut(.defaultAction)
                    .buttonStyle(ThemedButtonStyle(prominent: true))
            }
        }
        .font(theme.bodyFont)
        .foregroundStyle(p.registerText.color)
        .padding(16).frame(width: 600)
        .themedSurface(.inspector)
        .onAppear { counts = account.latestCashCount?.counts ?? [:] }
    }

    private func row(_ d: Int, @ViewBuilder picture: () -> some View) -> some View {
        HStack(spacing: 8) {
            picture()
            Text(WalletCount.label(d)).frame(width: 56, alignment: .trailing).monospacedDigit()
            Stepper(value: Binding(get: { counts[d] ?? 0 }, set: { counts[d] = max(0, $0) }), in: 0...9_999) {
                Text("× \(counts[d] ?? 0)").monospacedDigit().frame(width: 52, alignment: .leading)
            }
        }
    }

    private func save() {
        context.insert(CashCount(account: account, date: Date(), counts: counts, balanceCents: AccountBalance.current(account)))
        do { try context.save(); dismiss() } catch { context.rollback(); self.error = "Enregistrement impossible : \(error.localizedDescription)" }
    }
}
