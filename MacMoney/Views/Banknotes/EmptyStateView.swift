import SwiftUI

/// État vide illustré d'un billet.
struct EmptyStateView: View {
    var title: String
    var message: String
    var value: Int = 10
    @Environment(\.theme) private var theme

    var body: some View {
        VStack(spacing: 12) {
            BanknoteView(value: value, width: 150)
                .rotationEffect(.degrees(-6))
                .shadow(color: .black.opacity(0.15), radius: 3, y: 2)
                .accessibilityHidden(true)
            Text(title).font(theme.font(15, weight: .semibold)).foregroundStyle(theme.palette.registerText.color)
            Text(message).font(theme.font(12)).multilineTextAlignment(.center)
                .foregroundStyle(theme.palette.registerSecondaryText.color)
                .frame(maxWidth: 320)
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
