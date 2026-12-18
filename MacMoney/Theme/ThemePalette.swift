import SwiftUI

/// Forme d'un thème : Livre coloré (relief, papier à marge), Aqua (bombé, arrondi) ou macOS (plat).
enum ThemeFamily: String {
    case ledger, aqua, modern
    var label: String {
        switch self {
        case .ledger: "Livre"
        case .aqua: "Aqua"
        case .modern: "Plat"
        }
    }
}

enum ThemeID: String, CaseIterable, Identifiable, Codable {
    case ledger, aqua, modern
    case foret, bordeaux, chocolat, emeraude
    case ocean, provence, pastel, agrumes, ciel
    case ardoise, nordique, lavande, sakura, listing
    var id: String { rawValue }
    var label: String {
        switch self {
        case .ledger: "Livre coloré"
        case .aqua: "Aqua"
        case .modern: "macOS"
        case .foret: "Forêt"
        case .bordeaux: "Bordeaux"
        case .chocolat: "Chocolat"
        case .emeraude: "Émeraude et or"
        case .ocean: "Océan"
        case .provence: "Provence"
        case .pastel: "Pastel"
        case .agrumes: "Agrumes"
        case .ciel: "Ciel d'ULM"
        case .ardoise: "Ardoise"
        case .nordique: "Nordique"
        case .lavande: "Lavande"
        case .sakura: "Sakura"
        case .listing: "Listing / Phosphore"
        }
    }

    /// Une ligne pour la galerie des thèmes.
    var blurb: String {
        switch self {
        case .ledger: "Cuir brun, colonne bleu nuit, papier crème"
        case .aqua: "Gris brossé et bleu, boutons bombés"
        case .modern: "Blanc et gris, comme macOS"
        case .foret: "Vert sapin, papier crème, touches d'or"
        case .bordeaux: "Bordeaux, anthracite et ivoire"
        case .chocolat: "Chocolat, praliné et crème"
        case .emeraude: "Vert banque et boutons dorés"
        case .ocean: "Bleu marine, turquoise et blanc"
        case .provence: "Terre cuite, lavande et olive"
        case .pastel: "Menthe, pêche et lilas"
        case .agrumes: "Orange, citron et vert lime"
        case .ciel: "Ciel bleu, tableau de bord, orange signal"
        case .ardoise: "Gris ardoise et orange"
        case .nordique: "Gris bleutés froids, calme"
        case .lavande: "Violet doux et blanc"
        case .sakura: "Rose cerisier et blanc"
        case .listing: "Papier listing zébré vert ; écran vert en sombre"
        }
    }

    var family: ThemeFamily {
        switch self {
        case .ledger, .foret, .bordeaux, .chocolat, .emeraude: .ledger
        case .aqua, .ocean, .provence, .pastel, .agrumes, .ciel: .aqua
        case .modern, .ardoise, .nordique, .lavande, .sakura, .listing: .modern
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
