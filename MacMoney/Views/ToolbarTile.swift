import SwiftUI

/// Bouton de la barre d'outils : icône colorée au-dessus de son nom, surlignage au survol et à l'appui.
/// Les couleurs du texte suivent la barre du thème (claire ou sombre).
struct ToolbarTile: View {
    var title: String
    var symbol: String
    var color: Color
    @Environment(\.theme) private var theme
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        let dark = theme.palette.toolbarIsDark
        VStack(spacing: 2) {
            Image(systemName: symbol)
                .font(.system(size: 19, weight: .semibold))
                .symbolRenderingMode(.monochrome)
                .foregroundStyle(color.gradient)
                .shadow(color: .black.opacity(dark ? 0.35 : 0.15), radius: 1, y: 1)
                .frame(height: 22)
            Text(title)
                .font(.system(size: 10.5, weight: .medium))
                .foregroundStyle(dark ? Color.white.opacity(0.92) : Color.black.opacity(0.78))
                .lineLimit(1)
                .fixedSize()
        }
        .frame(minWidth: 54)
        .opacity(isEnabled ? 1 : 0.38)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
    }

    /// Couleurs des actions, choisies pour rester lisibles sur la barre brune comme sur une barre claire.
    enum Tint {
        static let neutral = Color(red: 0.80, green: 0.74, blue: 0.64)
        static let add = Color(red: 0.30, green: 0.78, blue: 0.42)
        static let check = Color(red: 0.32, green: 0.62, blue: 0.98)
        static let reconcile = Color(red: 0.98, green: 0.72, blue: 0.22)
        static let importer = Color(red: 0.70, green: 0.52, blue: 0.98)
        static let bank = Color(red: 0.22, green: 0.80, blue: 0.80)
        static let account = Color(red: 0.96, green: 0.50, blue: 0.40)
    }
}

/// Style des tuiles : fond arrondi discret au survol, plus marqué à l'appui.
struct ToolbarTileButtonStyle: ButtonStyle {
    @Environment(\.theme) private var theme
    @State private var hovering = false

    func makeBody(configuration: Configuration) -> some View {
        let base: Color = theme.palette.toolbarIsDark ? .white : .black
        configuration.label
            .padding(.horizontal, 6).padding(.vertical, 3)
            .background(RoundedRectangle(cornerRadius: 7, style: .continuous)
                .fill(base.opacity(configuration.isPressed ? 0.22 : hovering ? 0.11 : 0)))
            .contentShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
            .onHover { hovering = $0 }
            .animation(.easeOut(duration: 0.12), value: hovering)
    }
}
