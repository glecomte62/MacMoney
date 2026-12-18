import Foundation

/// Palettes supplémentaires (2.40). Chaque thème a un mode clair et un mode sombre ; les contrastes sont vérifiés par
/// `ThemeTests.testEveryPaletteIsReadable`.
extension ThemePalette {
    // MARK: Famille « Livre »

    static let foretLight = ThemePalette(
        windowBackground: 0xEEF0E4, toolbarTop: 0x3E5B3A, toolbarBottom: 0x2B4228, toolbarIsDark: true,
        sidebarTop: 0x26382A, sidebarBottom: 0x1C2B20, sidebarText: 0xE8F1E6, sidebarSecondaryText: 0xA7BDA6,
        sidebarSelection: 0x3B5A3F, sidebarSelectionText: 0xF4FAF2, sidebarMark: 0xE8C547, sidebarNegative: 0xFF9C8F,
        paper: 0xFDFDF5, paperAlt: 0xF1F3E3, paperLine: 0xE0E4CE, paperMargin: 0xC9A66B,
        registerText: 0x24301F, registerSecondaryText: 0x58644C,
        inspectorTop: 0xE7EAD7, inspectorBottom: 0xD9DEC3, fieldBackground: 0xFDFDF5, fieldBorder: 0x8C9A76,
        statusBackground: 0x2B4228, statusText: 0xEAF1DE,
        buttonTop: 0xF3F1DC, buttonBottom: 0xDCD7B4, buttonText: 0x2B3320, buttonBorder: 0x5E6B48,
        prominentTop: 0x4F8A3C, prominentBottom: 0x356B27, prominentText: 0xFFFFFF,
        debit: 0xA83224, credit: 0x2E6E2A, accent: 0x356B27)

    static let foretDark = ThemePalette(
        windowBackground: 0x151A13, toolbarTop: 0x2D4229, toolbarBottom: 0x1C2B1A, toolbarIsDark: true,
        sidebarTop: 0x142017, sidebarBottom: 0x0E1810, sidebarText: 0xE2EDE0, sidebarSecondaryText: 0x95AE93,
        sidebarSelection: 0x2C4630, sidebarSelectionText: 0xF0F8EE, sidebarMark: 0xE8C547, sidebarNegative: 0xFF8A80,
        paper: 0x1E241B, paperAlt: 0x242C20, paperLine: 0x333D2D, paperMargin: 0x6E5733,
        registerText: 0xE8EDDD, registerSecondaryText: 0xAAB59A,
        inspectorTop: 0x2A3325, inspectorBottom: 0x222A1E, fieldBackground: 0x181D15, fieldBorder: 0x56664A,
        statusBackground: 0x1C2B1A, statusText: 0xDCE8D0,
        buttonTop: 0x4A5A3A, buttonBottom: 0x37452B, buttonText: 0xF1F5E6, buttonBorder: 0x141A0F,
        prominentTop: 0x4C8A3A, prominentBottom: 0x346A28, prominentText: 0xFFFFFF,
        debit: 0xFF7B6E, credit: 0x8BD77A, accent: 0x4E9A3A)

    static let bordeauxLight = ThemePalette(
        windowBackground: 0xF4EDE6, toolbarTop: 0x7A1F2B, toolbarBottom: 0x58141E, toolbarIsDark: true,
        sidebarTop: 0x2E2A2B, sidebarBottom: 0x232021, sidebarText: 0xF2ECEA, sidebarSecondaryText: 0xB9ADAA,
        sidebarSelection: 0x5A2630, sidebarSelectionText: 0xFFF4F2, sidebarMark: 0xD9A441, sidebarNegative: 0xFF9C8F,
        paper: 0xFFFCF7, paperAlt: 0xF7EEE4, paperLine: 0xEADDCF, paperMargin: 0xC77B84,
        registerText: 0x2B2222, registerSecondaryText: 0x6B5752,
        inspectorTop: 0xF0E4D8, inspectorBottom: 0xE5D3C2, fieldBackground: 0xFFFCF7, fieldBorder: 0xA6837A,
        statusBackground: 0x58141E, statusText: 0xF8E3E0,
        buttonTop: 0xF8EBDD, buttonBottom: 0xE6CFB6, buttonText: 0x3A1E1E, buttonBorder: 0x7A4A44,
        prominentTop: 0x9B2C3A, prominentBottom: 0x7A1F2B, prominentText: 0xFFFFFF,
        debit: 0xB02A1F, credit: 0x1F7A32, accent: 0x7A1F2B)

    static let bordeauxDark = ThemePalette(
        windowBackground: 0x1C1516, toolbarTop: 0x5A1820, toolbarBottom: 0x3A0F15, toolbarIsDark: true,
        sidebarTop: 0x1F1B1C, sidebarBottom: 0x171415, sidebarText: 0xEDE5E3, sidebarSecondaryText: 0xA89B98,
        sidebarSelection: 0x4A1F27, sidebarSelectionText: 0xFFF1EF, sidebarMark: 0xE0B04F, sidebarNegative: 0xFF8A80,
        paper: 0x261E1E, paperAlt: 0x2E2424, paperLine: 0x3E3131, paperMargin: 0x7A2E38,
        registerText: 0xF0E6E2, registerSecondaryText: 0xB8A8A2,
        inspectorTop: 0x342828, inspectorBottom: 0x2A2020, fieldBackground: 0x1E1717, fieldBorder: 0x6A5050,
        statusBackground: 0x3A0F15, statusText: 0xF2DADA,
        buttonTop: 0x5C3A3A, buttonBottom: 0x452B2B, buttonText: 0xF8ECEA, buttonBorder: 0x1A0E0E,
        prominentTop: 0xA33444, prominentBottom: 0x7E2533, prominentText: 0xFFFFFF,
        debit: 0xFF7B6E, credit: 0x6FD38A, accent: 0xD45D6E)

    static let chocolatLight = ThemePalette(
        windowBackground: 0xF2E9DF, toolbarTop: 0x4A2C1D, toolbarBottom: 0x341E13, toolbarIsDark: true,
        sidebarTop: 0x5B3A29, sidebarBottom: 0x4A2E20, sidebarText: 0xF7EDE4, sidebarSecondaryText: 0xD2B8A4,
        sidebarSelection: 0x7A5038, sidebarSelectionText: 0xFFF6EE, sidebarMark: 0xF0C987, sidebarNegative: 0xFFB3A8,
        paper: 0xFFFAF3, paperAlt: 0xF6ECDF, paperLine: 0xE9DAC6, paperMargin: 0xD39B7A,
        registerText: 0x2E211A, registerSecondaryText: 0x6E5646,
        inspectorTop: 0xEEDFCC, inspectorBottom: 0xE2CDB3, fieldBackground: 0xFFFAF3, fieldBorder: 0x9E7C62,
        statusBackground: 0x341E13, statusText: 0xF4E2CF,
        buttonTop: 0xF7E6D1, buttonBottom: 0xE3C7A5, buttonText: 0x3A2416, buttonBorder: 0x6E4A33,
        prominentTop: 0xA0623A, prominentBottom: 0x7E4A2A, prominentText: 0xFFFFFF,
        debit: 0xB02A1F, credit: 0x2E7034, accent: 0x8A5230)

    static let chocolatDark = ThemePalette(
        windowBackground: 0x1A130F, toolbarTop: 0x3A2318, toolbarBottom: 0x24150E, toolbarIsDark: true,
        sidebarTop: 0x2E1D14, sidebarBottom: 0x23160F, sidebarText: 0xF2E6DC, sidebarSecondaryText: 0xBFA593,
        sidebarSelection: 0x553726, sidebarSelectionText: 0xFFF4EA, sidebarMark: 0xF0C987, sidebarNegative: 0xFF8A80,
        paper: 0x241A14, paperAlt: 0x2C2018, paperLine: 0x3D2D22, paperMargin: 0x7A4A33,
        registerText: 0xF1E4D6, registerSecondaryText: 0xBCA592,
        inspectorTop: 0x33251B, inspectorBottom: 0x2A1E16, fieldBackground: 0x1C140F, fieldBorder: 0x6E5440,
        statusBackground: 0x24150E, statusText: 0xEEDCC8,
        buttonTop: 0x5E4230, buttonBottom: 0x473122, buttonText: 0xF8EADB, buttonBorder: 0x150D08,
        prominentTop: 0xA0623A, prominentBottom: 0x7E4A2A, prominentText: 0xFFFFFF,
        debit: 0xFF7B6E, credit: 0x7FD48E, accent: 0xB97A3E)

    static let emeraudeLight = ThemePalette(
        windowBackground: 0xF1F4EF, toolbarTop: 0x0F5A46, toolbarBottom: 0x0A4234, toolbarIsDark: true,
        sidebarTop: 0x123A31, sidebarBottom: 0x0D2C25, sidebarText: 0xE6F4EE, sidebarSecondaryText: 0x9EC2B4,
        sidebarSelection: 0x1E5B4C, sidebarSelectionText: 0xFFFFFF, sidebarMark: 0xD4AF37, sidebarNegative: 0xFF9C8F,
        paper: 0xFFFEF9, paperAlt: 0xF2F5EC, paperLine: 0xE2E8D8, paperMargin: 0xD4AF37,
        registerText: 0x1D2A25, registerSecondaryText: 0x52645C,
        inspectorTop: 0xEAEFE4, inspectorBottom: 0xDCE4D2, fieldBackground: 0xFFFEF9, fieldBorder: 0x8FA696,
        statusBackground: 0x0A4234, statusText: 0xF3E7BE,
        buttonTop: 0xFBF4DC, buttonBottom: 0xEADBA8, buttonText: 0x2E2610, buttonBorder: 0x8C7630,
        prominentTop: 0x168A6A, prominentBottom: 0x0F6B52, prominentText: 0xFFFFFF,
        debit: 0xB02A1F, credit: 0x0F6B52, accent: 0x0F6B52)

    static let emeraudeDark = ThemePalette(
        windowBackground: 0x0F1714, toolbarTop: 0x0F4234, toolbarBottom: 0x0A2E24, toolbarIsDark: true,
        sidebarTop: 0x0D221D, sidebarBottom: 0x091915, sidebarText: 0xE0F0EA, sidebarSecondaryText: 0x8FB3A6,
        sidebarSelection: 0x184A3E, sidebarSelectionText: 0xFFFFFF, sidebarMark: 0xE3C25A, sidebarNegative: 0xFF8A80,
        paper: 0x14201C, paperAlt: 0x192823, paperLine: 0x24362F, paperMargin: 0x8A7430,
        registerText: 0xE6EFEA, registerSecondaryText: 0xA2B6AD,
        inspectorTop: 0x1B2A25, inspectorBottom: 0x15221E, fieldBackground: 0x0F1916, fieldBorder: 0x3E5A50,
        statusBackground: 0x0A2E24, statusText: 0xEEDFAE,
        buttonTop: 0x4A4226, buttonBottom: 0x3A331C, buttonText: 0xF6EED2, buttonBorder: 0x14110A,
        prominentTop: 0x168A6A, prominentBottom: 0x0F6B52, prominentText: 0xFFFFFF,
        debit: 0xFF7B6E, credit: 0x5FD6A8, accent: 0x1F9C74)

    // MARK: Famille « Aqua »

    static let oceanLight = ThemePalette(
        windowBackground: 0xEAF2F7, toolbarTop: 0x1F5F8B, toolbarBottom: 0x154766, toolbarIsDark: true,
        sidebarTop: 0x0F3D5A, sidebarBottom: 0x0B2F46, sidebarText: 0xE6F3FB, sidebarSecondaryText: 0x9CC3DB,
        sidebarSelection: 0x1F6E9C, sidebarSelectionText: 0xFFFFFF, sidebarMark: 0x4FD1C5, sidebarNegative: 0xFF9C8F,
        paper: 0xFFFFFF, paperAlt: 0xEEF6FB, paperLine: 0xDCE9F2, paperMargin: 0xDCE9F2,
        registerText: 0x1B2A36, registerSecondaryText: 0x4F6475,
        inspectorTop: 0xE7F0F6, inspectorBottom: 0xD7E5EF, fieldBackground: 0xFFFFFF, fieldBorder: 0x8AA6BA,
        statusBackground: 0x154766, statusText: 0xE6F3FB,
        buttonTop: 0xFFFFFF, buttonBottom: 0xDCE8F0, buttonText: 0x14324A, buttonBorder: 0x6E8EA5,
        prominentTop: 0x1B9AAB, prominentBottom: 0x137F8E, prominentText: 0xFFFFFF,
        debit: 0xC0392B, credit: 0x1E7F3C, accent: 0x137F8E)

    static let oceanDark = ThemePalette(
        windowBackground: 0x0E1A24, toolbarTop: 0x173A55, toolbarBottom: 0x0E2638, toolbarIsDark: true,
        sidebarTop: 0x0B2233, sidebarBottom: 0x081A28, sidebarText: 0xDCEEF9, sidebarSecondaryText: 0x8DB3CC,
        sidebarSelection: 0x1D5A80, sidebarSelectionText: 0xFFFFFF, sidebarMark: 0x4FD1C5, sidebarNegative: 0xFF8A80,
        paper: 0x13212D, paperAlt: 0x182A38, paperLine: 0x22384A, paperMargin: 0x22384A,
        registerText: 0xE3EEF5, registerSecondaryText: 0x9DB4C5,
        inspectorTop: 0x1B2F3F, inspectorBottom: 0x152635, fieldBackground: 0x0F1B25, fieldBorder: 0x3F5D74,
        statusBackground: 0x0E2638, statusText: 0xD3E6F2,
        buttonTop: 0x2C4A61, buttonBottom: 0x203A4E, buttonText: 0xEAF4FA, buttonBorder: 0x0A1824,
        prominentTop: 0x1B9AAB, prominentBottom: 0x147C8A, prominentText: 0xFFFFFF,
        debit: 0xFF7B6E, credit: 0x5FD07A, accent: 0x1A97A6)

    static let provenceLight = ThemePalette(
        windowBackground: 0xF7F1E6, toolbarTop: 0xC4683F, toolbarBottom: 0xA8532E, toolbarIsDark: true,
        sidebarTop: 0xEDE3F0, sidebarBottom: 0xE2D4E8, sidebarText: 0x2E2338, sidebarSecondaryText: 0x6A5A78,
        sidebarSelection: 0x7A5A9C, sidebarSelectionText: 0xFFFFFF, sidebarMark: 0x7A5A9C, sidebarNegative: 0xA8251A,
        paper: 0xFFFDF8, paperAlt: 0xF8F1E4, paperLine: 0xEEE3CF, paperMargin: 0xEEE3CF,
        registerText: 0x2E2620, registerSecondaryText: 0x6A5C4E,
        inspectorTop: 0xF4ECDD, inspectorBottom: 0xEADCC5, fieldBackground: 0xFFFFFF, fieldBorder: 0xB09A7C,
        statusBackground: 0xE9DDC8, statusText: 0x3E3226,
        buttonTop: 0xFFFFFF, buttonBottom: 0xEDE2CF, buttonText: 0x3A2E22, buttonBorder: 0xA08B6E,
        prominentTop: 0xC4683F, prominentBottom: 0xA8532E, prominentText: 0xFFFFFF,
        debit: 0xB0321F, credit: 0x4A7A1E, accent: 0x7A5A9C)

    static let provenceDark = ThemePalette(
        windowBackground: 0x1D1915, toolbarTop: 0x8E4426, toolbarBottom: 0x6E321B, toolbarIsDark: true,
        sidebarTop: 0x2A2231, sidebarBottom: 0x211A27, sidebarText: 0xEEE4F4, sidebarSecondaryText: 0xA898B8,
        sidebarSelection: 0x5E4480, sidebarSelectionText: 0xFFFFFF, sidebarMark: 0xB89BDB, sidebarNegative: 0xFF8A80,
        paper: 0x231E19, paperAlt: 0x2B251E, paperLine: 0x3A3229, paperMargin: 0x3A3229,
        registerText: 0xF1E8DC, registerSecondaryText: 0xB5A796,
        inspectorTop: 0x302820, inspectorBottom: 0x28211A, fieldBackground: 0x1A1612, fieldBorder: 0x6E5E4A,
        statusBackground: 0x2B251E, statusText: 0xE6DACB,
        buttonTop: 0x4E4236, buttonBottom: 0x3C3229, buttonText: 0xF5EDE2, buttonBorder: 0x120E0A,
        prominentTop: 0xC4683F, prominentBottom: 0xA8532E, prominentText: 0xFFFFFF,
        debit: 0xFF7B6E, credit: 0xA8D06A, accent: 0x8C6CC0)

    static let pastelLight = ThemePalette(
        windowBackground: 0xF4F7F6, toolbarTop: 0xDDF1EC, toolbarBottom: 0xBFE3DA, toolbarIsDark: false,
        sidebarTop: 0xFDF0E6, sidebarBottom: 0xF8E2D2, sidebarText: 0x3A2E28, sidebarSecondaryText: 0x6E5E54,
        sidebarSelection: 0x2E7D6F, sidebarSelectionText: 0xFFFFFF, sidebarMark: 0x2E7D6F, sidebarNegative: 0xA8251A,
        paper: 0xFFFFFF, paperAlt: 0xF1F8F6, paperLine: 0xE2EFEB, paperMargin: 0xE2EFEB,
        registerText: 0x2A2E2D, registerSecondaryText: 0x5A6461,
        inspectorTop: 0xF3F0FA, inspectorBottom: 0xE6E0F4, fieldBackground: 0xFFFFFF, fieldBorder: 0xB8C7C2,
        statusBackground: 0xE6E0F4, statusText: 0x3A3350,
        buttonTop: 0xFFFFFF, buttonBottom: 0xE6EEEC, buttonText: 0x2A2E2D, buttonBorder: 0xA9B8B3,
        prominentTop: 0x3E8E7E, prominentBottom: 0x2E7D6F, prominentText: 0xFFFFFF,
        debit: 0xB8402F, credit: 0x2E7D4A, accent: 0x2E7D6F)

    static let pastelDark = ThemePalette(
        windowBackground: 0x1F2423, toolbarTop: 0x2C3D39, toolbarBottom: 0x223230, toolbarIsDark: true,
        sidebarTop: 0x2E2622, sidebarBottom: 0x251E1B, sidebarText: 0xF6EAE2, sidebarSecondaryText: 0xBBA89C,
        sidebarSelection: 0x2E6E62, sidebarSelectionText: 0xFFFFFF, sidebarMark: 0x8FD6C4, sidebarNegative: 0xFF9A8F,
        paper: 0x212827, paperAlt: 0x283130, paperLine: 0x34403E, paperMargin: 0x34403E,
        registerText: 0xE9F1EF, registerSecondaryText: 0xA9B8B4,
        inspectorTop: 0x2E2A38, inspectorBottom: 0x262230, fieldBackground: 0x1A1F1E, fieldBorder: 0x4C5A57,
        statusBackground: 0x262230, statusText: 0xE0DAF0,
        buttonTop: 0x3F4A48, buttonBottom: 0x323C3A, buttonText: 0xF0F5F4, buttonBorder: 0x151A19,
        prominentTop: 0x3E8E7E, prominentBottom: 0x2E7D6F, prominentText: 0xFFFFFF,
        debit: 0xFF8A7A, credit: 0x7FD8A0, accent: 0x2E9483)

    static let agrumesLight = ThemePalette(
        windowBackground: 0xFFF8EC, toolbarTop: 0xFFB547, toolbarBottom: 0xF39A1E, toolbarIsDark: false,
        sidebarTop: 0xFFF1D6, sidebarBottom: 0xFFE7BD, sidebarText: 0x3A2A10, sidebarSecondaryText: 0x76602F,
        sidebarSelection: 0xB34C00, sidebarSelectionText: 0xFFFFFF, sidebarMark: 0xB34C00, sidebarNegative: 0xA8251A,
        paper: 0xFFFFFF, paperAlt: 0xFFF6E3, paperLine: 0xFCEACB, paperMargin: 0xFCEACB,
        registerText: 0x2E2410, registerSecondaryText: 0x6E5A30,
        inspectorTop: 0xFFF4DF, inspectorBottom: 0xFDE6BE, fieldBackground: 0xFFFFFF, fieldBorder: 0xD9B77A,
        statusBackground: 0xF39A1E, statusText: 0x2E1A00,
        buttonTop: 0xFFFFFF, buttonBottom: 0xFFE9C2, buttonText: 0x3A2A10, buttonBorder: 0xC9A25E,
        prominentTop: 0x5A9A18, prominentBottom: 0x3F7A0C, prominentText: 0xFFFFFF,
        debit: 0xC0301F, credit: 0x2E7A1A, accent: 0xC76A00)

    static let agrumesDark = ThemePalette(
        windowBackground: 0x221B12, toolbarTop: 0x9A5A10, toolbarBottom: 0x7A440A, toolbarIsDark: true,
        sidebarTop: 0x2E2416, sidebarBottom: 0x251D11, sidebarText: 0xFCEFD8, sidebarSecondaryText: 0xC8AE80,
        sidebarSelection: 0x8A4A00, sidebarSelectionText: 0xFFFFFF, sidebarMark: 0xFFB547, sidebarNegative: 0xFF8A80,
        paper: 0x261F15, paperAlt: 0x2E261A, paperLine: 0x3E3324, paperMargin: 0x3E3324,
        registerText: 0xF8EEDB, registerSecondaryText: 0xC4B08C,
        inspectorTop: 0x342A1B, inspectorBottom: 0x2B2216, fieldBackground: 0x1D1710, fieldBorder: 0x6E5A38,
        statusBackground: 0x7A440A, statusText: 0xFFF0D8,
        buttonTop: 0x5A4A30, buttonBottom: 0x463922, buttonText: 0xFBF1DE, buttonBorder: 0x161108,
        prominentTop: 0x5A9A18, prominentBottom: 0x3F7A0C, prominentText: 0xFFFFFF,
        debit: 0xFF7B6E, credit: 0xA8E06A, accent: 0xC77A0A)

    static let cielLight = ThemePalette(
        windowBackground: 0xEEF5FB, toolbarTop: 0x2F7FC0, toolbarBottom: 0x1F5F99, toolbarIsDark: true,
        sidebarTop: 0x1C3550, sidebarBottom: 0x14283E, sidebarText: 0xE6F1FB, sidebarSecondaryText: 0x9DB8D3,
        sidebarSelection: 0x2E5F8E, sidebarSelectionText: 0xFFFFFF, sidebarMark: 0xFF9F1C, sidebarNegative: 0xFF9C8F,
        paper: 0xFFFFFF, paperAlt: 0xEEF6FD, paperLine: 0xDCEAF7, paperMargin: 0xDCEAF7,
        registerText: 0x1A2A3A, registerSecondaryText: 0x4E6378,
        inspectorTop: 0xEAF3FB, inspectorBottom: 0xD9E8F5, fieldBackground: 0xFFFFFF, fieldBorder: 0x8EADC8,
        statusBackground: 0x14283E, statusText: 0xE6F1FB,
        buttonTop: 0xFFFFFF, buttonBottom: 0xDCEAF6, buttonText: 0x14324E, buttonBorder: 0x6F92B3,
        prominentTop: 0xD06A08, prominentBottom: 0xB85A00, prominentText: 0xFFFFFF,
        debit: 0xC0392B, credit: 0x1E7F3C, accent: 0x2F7FC0)

    static let cielDark = ThemePalette(
        windowBackground: 0x0E1724, toolbarTop: 0x1C3A5C, toolbarBottom: 0x122844, toolbarIsDark: true,
        sidebarTop: 0x0F1E30, sidebarBottom: 0x0A1624, sidebarText: 0xDCEBF8, sidebarSecondaryText: 0x8EAAC6,
        sidebarSelection: 0x234C74, sidebarSelectionText: 0xFFFFFF, sidebarMark: 0xFFB347, sidebarNegative: 0xFF8A80,
        paper: 0x121D2A, paperAlt: 0x172435, paperLine: 0x223349, paperMargin: 0x223349,
        registerText: 0xE2EDF7, registerSecondaryText: 0x9EB3C8,
        inspectorTop: 0x1A2A3C, inspectorBottom: 0x142232, fieldBackground: 0x0E1722, fieldBorder: 0x3E5A78,
        statusBackground: 0x122844, statusText: 0xD6E6F5,
        buttonTop: 0x2C4866, buttonBottom: 0x203A54, buttonText: 0xEAF3FB, buttonBorder: 0x08121E,
        prominentTop: 0xD06A08, prominentBottom: 0xB85A00, prominentText: 0xFFFFFF,
        debit: 0xFF7B6E, credit: 0x5FD07A, accent: 0x3A88C8)

    // MARK: Famille « Plat »

    static let ardoiseLight = ThemePalette(
        windowBackground: 0xF4F5F7, toolbarTop: 0x3B4552, toolbarBottom: 0x3B4552, toolbarIsDark: true,
        sidebarTop: 0x2B323C, sidebarBottom: 0x2B323C, sidebarText: 0xE9EDF2, sidebarSecondaryText: 0xA3ADBA,
        sidebarSelection: 0x4A5563, sidebarSelectionText: 0xFFFFFF, sidebarMark: 0xFF8A3D, sidebarNegative: 0xFF9C8F,
        paper: 0xFFFFFF, paperAlt: 0xF3F5F8, paperLine: 0xE6E9EE, paperMargin: 0xE6E9EE,
        registerText: 0x1F252D, registerSecondaryText: 0x5C6673,
        inspectorTop: 0xF4F5F7, inspectorBottom: 0xF4F5F7, fieldBackground: 0xFFFFFF, fieldBorder: 0xC8CED6,
        statusBackground: 0xE9ECF0, statusText: 0x2F3640,
        buttonTop: 0xFFFFFF, buttonBottom: 0xFFFFFF, buttonText: 0x1F252D, buttonBorder: 0xC8CED6,
        prominentTop: 0xB84E1C, prominentBottom: 0xB84E1C, prominentText: 0xFFFFFF,
        debit: 0xC2352A, credit: 0x1F7F3A, accent: 0xE0702E)

    static let ardoiseDark = ThemePalette(
        windowBackground: 0x1A1D22, toolbarTop: 0x262B33, toolbarBottom: 0x262B33, toolbarIsDark: true,
        sidebarTop: 0x20242B, sidebarBottom: 0x20242B, sidebarText: 0xE6EAF0, sidebarSecondaryText: 0x939DAA,
        sidebarSelection: 0x3A4350, sidebarSelectionText: 0xFFFFFF, sidebarMark: 0xFF8A3D, sidebarNegative: 0xFF8A80,
        paper: 0x1C2026, paperAlt: 0x22272E, paperLine: 0x2E343C, paperMargin: 0x2E343C,
        registerText: 0xE8ECF1, registerSecondaryText: 0x9AA4B1,
        inspectorTop: 0x23282F, inspectorBottom: 0x23282F, fieldBackground: 0x161A1F, fieldBorder: 0x3E4651,
        statusBackground: 0x22272E, statusText: 0xD3D9E0,
        buttonTop: 0x343B45, buttonBottom: 0x343B45, buttonText: 0xEEF1F5, buttonBorder: 0x48515D,
        prominentTop: 0xB84E1C, prominentBottom: 0xB84E1C, prominentText: 0xFFFFFF,
        debit: 0xFF7B6E, credit: 0x4FD17A, accent: 0xD2661E)

    static let nordiqueLight = ThemePalette(
        windowBackground: 0xECEFF4, toolbarTop: 0xE5E9F0, toolbarBottom: 0xE5E9F0, toolbarIsDark: false,
        sidebarTop: 0xD8DEE9, sidebarBottom: 0xD8DEE9, sidebarText: 0x2E3440, sidebarSecondaryText: 0x4C566A,
        sidebarSelection: 0x4C6A92, sidebarSelectionText: 0xFFFFFF, sidebarMark: 0x5E81AC, sidebarNegative: 0xA3333D,
        paper: 0xFFFFFF, paperAlt: 0xF2F4F8, paperLine: 0xE5E9F0, paperMargin: 0xE5E9F0,
        registerText: 0x2E3440, registerSecondaryText: 0x4C566A,
        inspectorTop: 0xE5E9F0, inspectorBottom: 0xE5E9F0, fieldBackground: 0xFFFFFF, fieldBorder: 0xC5CCD8,
        statusBackground: 0xE5E9F0, statusText: 0x2E3440,
        buttonTop: 0xFFFFFF, buttonBottom: 0xFFFFFF, buttonText: 0x2E3440, buttonBorder: 0xC5CCD8,
        prominentTop: 0x4C6A92, prominentBottom: 0x4C6A92, prominentText: 0xFFFFFF,
        debit: 0xB0414A, credit: 0x4E7A3A, accent: 0x5E81AC)

    static let nordiqueDark = ThemePalette(
        windowBackground: 0x2E3440, toolbarTop: 0x3B4252, toolbarBottom: 0x3B4252, toolbarIsDark: true,
        sidebarTop: 0x3B4252, sidebarBottom: 0x3B4252, sidebarText: 0xECEFF4, sidebarSecondaryText: 0xA3ACBD,
        sidebarSelection: 0x4C6A92, sidebarSelectionText: 0xFFFFFF, sidebarMark: 0x88C0D0, sidebarNegative: 0xE08A92,
        paper: 0x2E3440, paperAlt: 0x343B49, paperLine: 0x434C5E, paperMargin: 0x434C5E,
        registerText: 0xECEFF4, registerSecondaryText: 0xC0C8D6,
        inspectorTop: 0x3B4252, inspectorBottom: 0x3B4252, fieldBackground: 0x272C36, fieldBorder: 0x4C566A,
        statusBackground: 0x3B4252, statusText: 0xE5E9F0,
        buttonTop: 0x434C5E, buttonBottom: 0x434C5E, buttonText: 0xECEFF4, buttonBorder: 0x4C566A,
        prominentTop: 0x4C6A92, prominentBottom: 0x4C6A92, prominentText: 0xFFFFFF,
        debit: 0xE5848D, credit: 0xA3BE8C, accent: 0x5E81AC)

    static let lavandeLight = ThemePalette(
        windowBackground: 0xF7F5FB, toolbarTop: 0xEEE8F7, toolbarBottom: 0xEEE8F7, toolbarIsDark: false,
        sidebarTop: 0xE9E2F5, sidebarBottom: 0xE9E2F5, sidebarText: 0x2A2140, sidebarSecondaryText: 0x5E5378,
        sidebarSelection: 0x6E4FB0, sidebarSelectionText: 0xFFFFFF, sidebarMark: 0x6E4FB0, sidebarNegative: 0xA8251A,
        paper: 0xFFFFFF, paperAlt: 0xF6F2FC, paperLine: 0xECE6F6, paperMargin: 0xECE6F6,
        registerText: 0x2A2140, registerSecondaryText: 0x5E5378,
        inspectorTop: 0xF3EFFA, inspectorBottom: 0xF3EFFA, fieldBackground: 0xFFFFFF, fieldBorder: 0xCFC5E3,
        statusBackground: 0xEEE8F7, statusText: 0x2A2140,
        buttonTop: 0xFFFFFF, buttonBottom: 0xFFFFFF, buttonText: 0x2A2140, buttonBorder: 0xCFC5E3,
        prominentTop: 0x6E4FB0, prominentBottom: 0x6E4FB0, prominentText: 0xFFFFFF,
        debit: 0xC0302A, credit: 0x1F8048, accent: 0x7B5CC4)

    static let lavandeDark = ThemePalette(
        windowBackground: 0x1C1926, toolbarTop: 0x272236, toolbarBottom: 0x272236, toolbarIsDark: true,
        sidebarTop: 0x221E30, sidebarBottom: 0x221E30, sidebarText: 0xEDE8F8, sidebarSecondaryText: 0xA59BC2,
        sidebarSelection: 0x4E3A82, sidebarSelectionText: 0xFFFFFF, sidebarMark: 0xB49CF0, sidebarNegative: 0xFF8A80,
        paper: 0x1E1A2A, paperAlt: 0x252034, paperLine: 0x322B45, paperMargin: 0x322B45,
        registerText: 0xEDE8F8, registerSecondaryText: 0xACA3C6,
        inspectorTop: 0x272236, inspectorBottom: 0x272236, fieldBackground: 0x17141F, fieldBorder: 0x463D5E,
        statusBackground: 0x252034, statusText: 0xDCD5EE,
        buttonTop: 0x3A3350, buttonBottom: 0x3A3350, buttonText: 0xF2EEFB, buttonBorder: 0x4E4568,
        prominentTop: 0x6E4FB0, prominentBottom: 0x6E4FB0, prominentText: 0xFFFFFF,
        debit: 0xFF7B8A, credit: 0x5FD69A, accent: 0x8A6AD8)

    static let sakuraLight = ThemePalette(
        windowBackground: 0xFFF7F8, toolbarTop: 0xFCE8EC, toolbarBottom: 0xFCE8EC, toolbarIsDark: false,
        sidebarTop: 0xFBE4E9, sidebarBottom: 0xFBE4E9, sidebarText: 0x3A1F28, sidebarSecondaryText: 0x7A5560,
        sidebarSelection: 0xC2456A, sidebarSelectionText: 0xFFFFFF, sidebarMark: 0xC2456A, sidebarNegative: 0xA8251A,
        paper: 0xFFFFFF, paperAlt: 0xFFF2F4, paperLine: 0xF8E1E6, paperMargin: 0xF8E1E6,
        registerText: 0x3A1F28, registerSecondaryText: 0x7A5560,
        inspectorTop: 0xFDEEF1, inspectorBottom: 0xFDEEF1, fieldBackground: 0xFFFFFF, fieldBorder: 0xEBC3CD,
        statusBackground: 0xFCE8EC, statusText: 0x3A1F28,
        buttonTop: 0xFFFFFF, buttonBottom: 0xFFFFFF, buttonText: 0x3A1F28, buttonBorder: 0xEBC3CD,
        prominentTop: 0xB83A60, prominentBottom: 0xB83A60, prominentText: 0xFFFFFF,
        debit: 0xB8231C, credit: 0x2F7D3E, accent: 0xD8577E)

    static let sakuraDark = ThemePalette(
        windowBackground: 0x211719, toolbarTop: 0x2E1E22, toolbarBottom: 0x2E1E22, toolbarIsDark: true,
        sidebarTop: 0x2A1B1F, sidebarBottom: 0x2A1B1F, sidebarText: 0xF8E8EC, sidebarSecondaryText: 0xC09AA4,
        sidebarSelection: 0x7A2E46, sidebarSelectionText: 0xFFFFFF, sidebarMark: 0xF2A0B6, sidebarNegative: 0xFF8A80,
        paper: 0x231A1C, paperAlt: 0x2C2023, paperLine: 0x3C2C30, paperMargin: 0x3C2C30,
        registerText: 0xF6E9EC, registerSecondaryText: 0xC4A6AE,
        inspectorTop: 0x2E1E22, inspectorBottom: 0x2E1E22, fieldBackground: 0x1B1315, fieldBorder: 0x5E4148,
        statusBackground: 0x2C2023, statusText: 0xEBD8DD,
        buttonTop: 0x46323A, buttonBottom: 0x46323A, buttonText: 0xFBEFF2, buttonBorder: 0x5E4148,
        prominentTop: 0xB83A60, prominentBottom: 0xB83A60, prominentText: 0xFFFFFF,
        debit: 0xFF7B7B, credit: 0x6FD38A, accent: 0xC85578)

    /// Papier listing d'imprimante, zébré vert pâle.
    static let listingLight = ThemePalette(
        windowBackground: 0xF5F7F0, toolbarTop: 0x5A6355, toolbarBottom: 0x5A6355, toolbarIsDark: true,
        sidebarTop: 0x3A4236, sidebarBottom: 0x3A4236, sidebarText: 0xE8EEE2, sidebarSecondaryText: 0xA8B4A0,
        sidebarSelection: 0x56634F, sidebarSelectionText: 0xFFFFFF, sidebarMark: 0x9BD38A, sidebarNegative: 0xFFA89E,
        paper: 0xFDFEF8, paperAlt: 0xDDF0D6, paperLine: 0xC9E2BF, paperMargin: 0xC9E2BF,
        registerText: 0x1E2A1A, registerSecondaryText: 0x4A5A44,
        inspectorTop: 0xEEF2E6, inspectorBottom: 0xEEF2E6, fieldBackground: 0xFFFFFF, fieldBorder: 0xB4C4AA,
        statusBackground: 0xE2E9DA, statusText: 0x2A3426,
        buttonTop: 0xFFFFFF, buttonBottom: 0xFFFFFF, buttonText: 0x1E2A1A, buttonBorder: 0xB4C4AA,
        prominentTop: 0x3E6B34, prominentBottom: 0x3E6B34, prominentText: 0xFFFFFF,
        debit: 0xB0281E, credit: 0x2E6E22, accent: 0x3E6B34)

    /// Écran vert phosphore.
    static let listingDark = ThemePalette(
        windowBackground: 0x0A0F0A, toolbarTop: 0x142014, toolbarBottom: 0x142014, toolbarIsDark: true,
        sidebarTop: 0x0E160E, sidebarBottom: 0x0E160E, sidebarText: 0x8CF08C, sidebarSecondaryText: 0x5FB05F,
        sidebarSelection: 0x1F3D1F, sidebarSelectionText: 0xB8FFB8, sidebarMark: 0x33FF66, sidebarNegative: 0xFF8A70,
        paper: 0x0B120B, paperAlt: 0x0F1A0F, paperLine: 0x1A2A1A, paperMargin: 0x1A2A1A,
        registerText: 0x9CF29C, registerSecondaryText: 0x6CC06C,
        inspectorTop: 0x111A11, inspectorBottom: 0x111A11, fieldBackground: 0x080D08, fieldBorder: 0x2E4A2E,
        statusBackground: 0x142014, statusText: 0x8CF08C,
        buttonTop: 0x1A2A1A, buttonBottom: 0x1A2A1A, buttonText: 0x9CF29C, buttonBorder: 0x2E4A2E,
        prominentTop: 0x23702E, prominentBottom: 0x23702E, prominentText: 0xFFFFFF,
        debit: 0xFF7A5C, credit: 0x5CFF7A, accent: 0x2A9A3E)
}
