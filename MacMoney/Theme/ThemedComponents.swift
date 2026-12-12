import SwiftUI

extension ResolvedTheme {
    func gradient(_ top: UInt32, _ bottom: UInt32) -> LinearGradient {
        LinearGradient(colors: [top.color, (style.relief ? bottom : top).color], startPoint: .top, endPoint: .bottom)
    }
    var toolbarGradient: LinearGradient { gradient(palette.toolbarTop, palette.toolbarBottom) }
    var sidebarGradient: LinearGradient { gradient(palette.sidebarTop, palette.sidebarBottom) }
}

/// Bouton du thème : bombé (dégradé, bordure, ombre) ou plat selon `style.relief`.
struct ThemedButtonStyle: ButtonStyle {
    var prominent = false
    @Environment(\.theme) private var theme
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        let p = theme.palette
        let shape = RoundedRectangle(cornerRadius: theme.style.cornerRadius, style: .continuous)
        configuration.label
            .font(theme.font(12, weight: prominent ? .semibold : .regular))
            .foregroundStyle((prominent ? p.prominentText : p.buttonText).color)
            .padding(.horizontal, 12).padding(.vertical, 4)
            .background(shape.fill(prominent ? theme.gradient(p.prominentTop, p.prominentBottom)
                                             : theme.gradient(p.buttonTop, p.buttonBottom)))
            .overlay(shape.strokeBorder((prominent ? p.prominentBottom : p.buttonBorder).color, lineWidth: 1))
            .overlay(shape.fill(Color.black.opacity(configuration.isPressed ? 0.15 : 0)))
            .shadow(color: .black.opacity(theme.style.relief && !configuration.isPressed ? 0.3 : 0), radius: 1, y: 1)
            .opacity(isEnabled ? 1 : 0.45)
    }
}

/// Champ de saisie du thème (creusé ou plat).
struct ThemedField: View {
    var placeholder: String
    @Binding var text: String
    var alignment: TextAlignment = .leading
    @Environment(\.theme) private var theme

    var body: some View {
        TextField("", text: $text, prompt: Text(placeholder).foregroundStyle(theme.palette.registerSecondaryText.color))
            .textFieldStyle(.plain)
            .font(theme.bodyFont)
            .foregroundStyle(theme.palette.registerText.color)
            .multilineTextAlignment(alignment)
            .padding(.horizontal, 5).padding(.vertical, 3)
            .themedFieldBackground()
    }
}

extension View {
    /// Fond, bordure et ombre intérieure d'un champ du thème.
    func themedFieldBackground() -> some View { modifier(FieldBackground()) }

    func themedSurface(_ surface: Surface) -> some View { modifier(SurfaceBackground(surface: surface)) }
}

private struct FieldBackground: ViewModifier {
    @Environment(\.theme) private var theme

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: min(theme.style.cornerRadius, 5), style: .continuous)
        content
            .background(shape.fill(theme.palette.fieldBackground.color))
            .overlay(shape.strokeBorder(theme.palette.fieldBorder.color, lineWidth: 1))
            .overlay(alignment: .top) {
                if theme.style.sunkenFields {
                    LinearGradient(colors: [.black.opacity(0.18), .clear], startPoint: .top, endPoint: .bottom)
                        .frame(height: 3).clipShape(shape).allowsHitTesting(false)
                }
            }
    }
}

enum Surface { case inspector, window }

private struct SurfaceBackground: ViewModifier {
    var surface: Surface
    @Environment(\.theme) private var theme

    func body(content: Content) -> some View {
        let p = theme.palette
        switch surface {
        case .inspector:
            content
                .background(theme.gradient(p.inspectorTop, p.inspectorBottom))
                .overlay(alignment: .top) { Rectangle().fill(p.fieldBorder.color).frame(height: theme.style.relief ? 2 : 1) }
        case .window:
            content.background(p.windowBackground.color)
        }
    }
}

/// Fond du registre : papier, et marge rouge (double trait) pour le thème Livre coloré.
struct PaperBackground: View {
    @Environment(\.theme) private var theme

    var body: some View {
        theme.palette.paper.color
            .overlay(alignment: .leading) {
                if theme.style.paperMargin {
                    HStack(spacing: 2) {
                        Rectangle().fill(theme.palette.paperMargin.color).frame(width: 1)
                        Rectangle().fill(theme.palette.paperMargin.color).frame(width: 1)
                    }
                    .padding(.leading, 3)
                }
            }
    }
}

struct ThemedStatusBar: View {
    var cells: [String]
    var trailing: AnyView? = nil
    @Environment(\.theme) private var theme

    var body: some View {
        HStack(spacing: 16) {
            ForEach(Array(cells.enumerated()), id: \.offset) { _, text in
                Text(text).monospacedDigit().lineLimit(1)
            }
            Spacer()
            if let trailing { trailing }
        }
        .font(theme.font(11))
        .foregroundStyle(theme.palette.statusText.color)
        .padding(.horizontal, 10).padding(.vertical, 4)
        .background(theme.palette.statusBackground.color)
    }
}

/// Titre d'écran dans le style du thème (empattements pour le Livre coloré).
struct ThemedTitle: View {
    var text: String
    @Environment(\.theme) private var theme

    var body: some View {
        Text(text).font(theme.font(17, weight: .semibold, title: true)).foregroundStyle(theme.palette.registerText.color)
    }
}
