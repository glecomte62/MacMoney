import SwiftUI

/// En-tête du registre : logo (ou symbole) du compte, son nom et sa banque.
struct AccountHeaderView: View {
    var account: Account
    @Environment(\.theme) private var theme

    var body: some View {
        let p = theme.palette
        HStack(spacing: 12) {
            logo
            VStack(alignment: .leading, spacing: 2) {
                ThemedTitle(text: account.name)
                if let line = subtitle {
                    Text(line).font(theme.font(12)).foregroundStyle(p.registerSecondaryText.color).lineLimit(1)
                }
            }
            Spacer()
        }
        .padding(.horizontal, 16).padding(.vertical, 8)
        .background(p.paperAlt.color)
        .accessibilityElement(children: .combine)
    }

    /// « Banque · numéro » (chacun seulement s'il est connu).
    var subtitle: String? {
        let parts = [account.bankDisplayName, account.number.trimmingCharacters(in: .whitespaces)]
            .compactMap { $0 }.filter { !$0.isEmpty }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    @ViewBuilder private var logo: some View {
        if account.hasIconImage {
            AccountIconView(account: account, size: 38)
        } else {
            Image(systemName: account.displaySymbol)
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 38, height: 38)
                .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(account.displayColorHex.color))
                .accessibilityHidden(true)
        }
    }
}
