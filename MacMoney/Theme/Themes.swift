import SwiftUI

extension ThemeID {
    func palette(dark: Bool) -> ThemePalette {
        switch (self, dark) {
        case (.ledger, false): .ledgerLight
        case (.ledger, true): .ledgerDark
        case (.aqua, false): .aquaLight
        case (.aqua, true): .aquaDark
        case (.modern, false): .modernLight
        case (.modern, true): .modernDark
        case (.foret, false): .foretLight
        case (.foret, true): .foretDark
        case (.bordeaux, false): .bordeauxLight
        case (.bordeaux, true): .bordeauxDark
        case (.chocolat, false): .chocolatLight
        case (.chocolat, true): .chocolatDark
        case (.emeraude, false): .emeraudeLight
        case (.emeraude, true): .emeraudeDark
        case (.ocean, false): .oceanLight
        case (.ocean, true): .oceanDark
        case (.provence, false): .provenceLight
        case (.provence, true): .provenceDark
        case (.pastel, false): .pastelLight
        case (.pastel, true): .pastelDark
        case (.agrumes, false): .agrumesLight
        case (.agrumes, true): .agrumesDark
        case (.ciel, false): .cielLight
        case (.ciel, true): .cielDark
        case (.ardoise, false): .ardoiseLight
        case (.ardoise, true): .ardoiseDark
        case (.nordique, false): .nordiqueLight
        case (.nordique, true): .nordiqueDark
        case (.lavande, false): .lavandeLight
        case (.lavande, true): .lavandeDark
        case (.sakura, false): .sakuraLight
        case (.sakura, true): .sakuraDark
        case (.listing, false): .listingLight
        case (.listing, true): .listingDark
        }
    }

    var style: ThemeStyle {
        var s: ThemeStyle = switch family {
        case .ledger: ThemeStyle(cornerRadius: 4, relief: true, sunkenFields: true, paperMargin: true, titleDesign: .serif)
        case .aqua: ThemeStyle(cornerRadius: 11, relief: true, sunkenFields: true, paperMargin: false, titleDesign: .default)
        case .modern: ThemeStyle(cornerRadius: 6, relief: false, sunkenFields: false, paperMargin: false, titleDesign: .default)
        }
        if self == .listing { s.titleDesign = .monospaced; s.cornerRadius = 2 }
        if self == .nordique || self == .lavande || self == .sakura { s.titleDesign = .rounded; s.cornerRadius = 8 }
        return s
    }
}

extension ThemePalette {
    /// Livre coloré : cuir brun, colonne bleu nuit, papier crème à marge rouge.
    static let ledgerLight = ThemePalette(
        windowBackground: 0xF3EBD8, toolbarTop: 0x7C5434, toolbarBottom: 0x5B3A20, toolbarIsDark: true,
        sidebarTop: 0x2F4D6B, sidebarBottom: 0x243C55, sidebarText: 0xEAF2FB, sidebarSecondaryText: 0xA9BDD3,
        sidebarSelection: 0x3E6488, sidebarSelectionText: 0xEAF2FB, sidebarMark: 0xFFCC33, sidebarNegative: 0xFF9A8F,
        paper: 0xFFFDF6, paperAlt: 0xF7F0DE, paperLine: 0xE8DFC8, paperMargin: 0xE38B8B,
        registerText: 0x2B2B2B, registerSecondaryText: 0x6B5D48,
        inspectorTop: 0xEFE4CC, inspectorBottom: 0xE4D5B4, fieldBackground: 0xFFFDF6, fieldBorder: 0xA88A62,
        statusBackground: 0x5B3A20, statusText: 0xF9E7C4,
        buttonTop: 0xF9E7C4, buttonBottom: 0xE2C38E, buttonText: 0x3B2614, buttonBorder: 0x6B4A2B,
        prominentTop: 0x4C9F45, prominentBottom: 0x2E7D2A, prominentText: 0xFFFFFF,
        debit: 0xB02A1F, credit: 0x1F7A32, accent: 0x2E7D2A)

    /// « Papier de nuit ».
    static let ledgerDark = ThemePalette(
        windowBackground: 0x1E1812, toolbarTop: 0x4A3220, toolbarBottom: 0x2E1E12, toolbarIsDark: true,
        sidebarTop: 0x16263A, sidebarBottom: 0x0F1B2A, sidebarText: 0xE3ECF6, sidebarSecondaryText: 0x8FA5BE,
        sidebarSelection: 0x29405C, sidebarSelectionText: 0xE3ECF6, sidebarMark: 0xF2B705, sidebarNegative: 0xFF8A80,
        paper: 0x2A2219, paperAlt: 0x312819, paperLine: 0x40352A, paperMargin: 0x8E3B3B,
        registerText: 0xEDE3D0, registerSecondaryText: 0xB4A58C,
        inspectorTop: 0x3A2F22, inspectorBottom: 0x30271C, fieldBackground: 0x221B14, fieldBorder: 0x6E5A40,
        statusBackground: 0x2E1E12, statusText: 0xE9D8B4,
        buttonTop: 0x6B5236, buttonBottom: 0x4E3A24, buttonText: 0xF6E8CC, buttonBorder: 0x2A1B0E,
        prominentTop: 0x3E8E38, prominentBottom: 0x2A6A26, prominentText: 0xFFFFFF,
        debit: 0xFF7B6E, credit: 0x6FD38A, accent: 0x4CAF50)

    /// Aqua : dégradés gris, boutons bombés, sélection bleue.
    static let aquaLight = ThemePalette(
        windowBackground: 0xECECEC, toolbarTop: 0xF6F6F6, toolbarBottom: 0xCFCFCF, toolbarIsDark: false,
        sidebarTop: 0xDFE7F1, sidebarBottom: 0xCBD7E6, sidebarText: 0x1D2733, sidebarSecondaryText: 0x5A6B80,
        sidebarSelection: 0x2F74D6, sidebarSelectionText: 0xFFFFFF, sidebarMark: 0x2F74D6, sidebarNegative: 0xA8251A,
        paper: 0xFBFDFF, paperAlt: 0xEDF3FC, paperLine: 0xE1E8F2, paperMargin: 0xE1E8F2,
        registerText: 0x222222, registerSecondaryText: 0x666666,
        inspectorTop: 0xF2F2F2, inspectorBottom: 0xDEDEDE, fieldBackground: 0xFFFFFF, fieldBorder: 0x999999,
        statusBackground: 0xE4E4E4, statusText: 0x333333,
        buttonTop: 0xFFFFFF, buttonBottom: 0xD9D9D9, buttonText: 0x1A1A1A, buttonBorder: 0x888888,
        prominentTop: 0x3D86E6, prominentBottom: 0x1E5FBF, prominentText: 0xFFFFFF,
        debit: 0xC0392B, credit: 0x1E8A3C, accent: 0x2F74D6)

    static let aquaDark = ThemePalette(
        windowBackground: 0x2B2B2B, toolbarTop: 0x4A4A4A, toolbarBottom: 0x2E2E2E, toolbarIsDark: true,
        sidebarTop: 0x2A3340, sidebarBottom: 0x222A35, sidebarText: 0xE6ECF3, sidebarSecondaryText: 0x96A3B3,
        sidebarSelection: 0x2F74D6, sidebarSelectionText: 0xFFFFFF, sidebarMark: 0x5EA0F5, sidebarNegative: 0xFF7B6E,
        paper: 0x1F1F1F, paperAlt: 0x26303C, paperLine: 0x333333, paperMargin: 0x333333,
        registerText: 0xE8E8E8, registerSecondaryText: 0xA0A0A0,
        inspectorTop: 0x3A3A3A, inspectorBottom: 0x2F2F2F, fieldBackground: 0x1A1A1A, fieldBorder: 0x5A5A5A,
        statusBackground: 0x333333, statusText: 0xDDDDDD,
        buttonTop: 0x5A5A5A, buttonBottom: 0x3E3E3E, buttonText: 0xF0F0F0, buttonBorder: 0x1E1E1E,
        prominentTop: 0x3B82E0, prominentBottom: 0x1E5FBF, prominentText: 0xFFFFFF,
        debit: 0xFF6B5E, credit: 0x5FD07A, accent: 0x5EA0F5)

    /// macOS actuel : plat, la couleur vient de l'accent.
    static let modernLight = ThemePalette(
        windowBackground: 0xFFFFFF, toolbarTop: 0xFAFAFA, toolbarBottom: 0xFAFAFA, toolbarIsDark: false,
        sidebarTop: 0xF2F2F5, sidebarBottom: 0xF2F2F5, sidebarText: 0x1D1D1F, sidebarSecondaryText: 0x6E6E73,
        sidebarSelection: 0xDCE9FF, sidebarSelectionText: 0x0A5BD8, sidebarMark: 0x0A84FF, sidebarNegative: 0xC0302A,
        paper: 0xFFFFFF, paperAlt: 0xF5F5F7, paperLine: 0xEFEFEF, paperMargin: 0xEFEFEF,
        registerText: 0x1D1D1F, registerSecondaryText: 0x6E6E73,
        inspectorTop: 0xFAFAFA, inspectorBottom: 0xFAFAFA, fieldBackground: 0xFFFFFF, fieldBorder: 0xD8D8D8,
        statusBackground: 0xF5F5F7, statusText: 0x3A3A3C,
        buttonTop: 0xFFFFFF, buttonBottom: 0xFFFFFF, buttonText: 0x1D1D1F, buttonBorder: 0xD8D8D8,
        prominentTop: 0x0066D6, prominentBottom: 0x0066D6, prominentText: 0xFFFFFF,
        debit: 0xD63B30, credit: 0x1F8A3A, accent: 0x0A84FF)

    static let modernDark = ThemePalette(
        windowBackground: 0x1E1E1E, toolbarTop: 0x2A2A2A, toolbarBottom: 0x2A2A2A, toolbarIsDark: true,
        sidebarTop: 0x252527, sidebarBottom: 0x252527, sidebarText: 0xF2F2F7, sidebarSecondaryText: 0x98989D,
        sidebarSelection: 0x0A3A70, sidebarSelectionText: 0xFFFFFF, sidebarMark: 0x0A84FF, sidebarNegative: 0xFF6961,
        paper: 0x1E1E1E, paperAlt: 0x262628, paperLine: 0x2F2F31, paperMargin: 0x2F2F31,
        registerText: 0xF2F2F7, registerSecondaryText: 0x98989D,
        inspectorTop: 0x2A2A2A, inspectorBottom: 0x2A2A2A, fieldBackground: 0x1A1A1A, fieldBorder: 0x3A3A3C,
        statusBackground: 0x262628, statusText: 0xD1D1D6,
        buttonTop: 0x3A3A3C, buttonBottom: 0x3A3A3C, buttonText: 0xF2F2F7, buttonBorder: 0x4A4A4C,
        prominentTop: 0x0060C8, prominentBottom: 0x0060C8, prominentText: 0xFFFFFF,
        debit: 0xFF6961, credit: 0x30D158, accent: 0x0A84FF)
}
