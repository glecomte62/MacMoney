import SwiftUI

/// Solde des comptes dans la barre latérale (option « Comptes » d'iCompta).
enum SidebarBalance: String, CaseIterable, Identifiable {
    case balance, cleared, both
    var id: String { rawValue }
    var label: String {
        switch self {
        case .balance: "Afficher le solde"
        case .cleared: "Afficher le solde validé"
        case .both: "Afficher le solde et le solde validé"
        }
    }
}

enum Density: String, CaseIterable, Identifiable {
    case compact, normal, comfortable
    var id: String { rawValue }
    var label: String {
        switch self {
        case .compact: "Compacte"
        case .normal: "Normale"
        case .comfortable: "Aérée"
        }
    }
    /// Marge verticale des lignes du registre et de la barre latérale.
    var rowPadding: CGFloat {
        switch self {
        case .compact: 1
        case .normal: 3
        case .comfortable: 6
        }
    }
}

/// Thème actif tel que les vues le lisent : palette du mode courant, formes, et réglages d'affichage.
struct ResolvedTheme: Equatable {
    var id: ThemeID
    var palette: ThemePalette
    var style: ThemeStyle
    var accent: UInt32
    var textScale: Double = 1
    var density: Density = .normal
    var alternatingRows: Bool = true
    var isDark: Bool = false

    static func make(_ id: ThemeID, dark: Bool, accent: UInt32? = nil, textScale: Double = 1,
                     density: Density = .normal, alternatingRows: Bool = true) -> ResolvedTheme {
        let palette = id.palette(dark: dark)
        return ResolvedTheme(id: id, palette: palette, style: id.style, accent: accent ?? palette.accent,
                             textScale: textScale, density: density, alternatingRows: alternatingRows, isDark: dark)
    }

    static let fallback = make(.ledger, dark: false)

    func font(_ size: CGFloat, weight: Font.Weight = .regular, title: Bool = false) -> Font {
        .system(size: size * textScale, weight: weight, design: title ? style.titleDesign : .default)
    }

    var bodyFont: Font { font(12) }
    var rowPadding: CGFloat { density.rowPadding }
}

extension EnvironmentValues {
    @Entry var theme: ResolvedTheme = .fallback
}
