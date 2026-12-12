import SwiftUI

enum ThemeID: String, CaseIterable, Identifiable, Codable {
    case ledger, aqua, modern
    var id: String { rawValue }
    var label: String {
        switch self {
        case .ledger: "Livre coloré"
        case .aqua: "Aqua"
        case .modern: "macOS"
        }
    }
}

/// Toutes les couleurs d'un thème pour un mode (clair ou sombre), en « 0xRRGGBB ».
struct ThemePalette: Equatable {
    var windowBackground: UInt32
    var toolbarTop: UInt32
    var toolbarBottom: UInt32
    /// Barre d'outils foncée : icônes et textes clairs.
    var toolbarIsDark: Bool
    var sidebarTop: UInt32
    var sidebarBottom: UInt32
    var sidebarText: UInt32
    var sidebarSecondaryText: UInt32
    var sidebarSelection: UInt32
    var sidebarSelectionText: UInt32
    /// Liseré du compte sélectionné.
    var sidebarMark: UInt32
    var sidebarNegative: UInt32
    var paper: UInt32
    var paperAlt: UInt32
    var paperLine: UInt32
    var paperMargin: UInt32
    var registerText: UInt32
    var registerSecondaryText: UInt32
    var inspectorTop: UInt32
    var inspectorBottom: UInt32
    var fieldBackground: UInt32
    var fieldBorder: UInt32
    var statusBackground: UInt32
    var statusText: UInt32
    var buttonTop: UInt32
    var buttonBottom: UInt32
    var buttonText: UInt32
    var buttonBorder: UInt32
    var prominentTop: UInt32
    var prominentBottom: UInt32
    var prominentText: UInt32
    var debit: UInt32
    var credit: UInt32
    var accent: UInt32
}

/// Formes et matières d'un thème (communes aux modes clair et sombre).
struct ThemeStyle: Equatable {
    var cornerRadius: CGFloat
    /// Dégradés, ombres portées et biseaux.
    var relief: Bool
    /// Champs creusés (ombre intérieure).
    var sunkenFields: Bool
    /// Marge rouge du registre « papier ».
    var paperMargin: Bool
    var titleDesign: Font.Design
}
