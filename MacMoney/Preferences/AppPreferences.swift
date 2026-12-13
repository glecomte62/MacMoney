import Foundation
import Observation
import SwiftUI

enum Appearance: String, CaseIterable, Identifiable {
    case system, light, dark
    var id: String { rawValue }
    var label: String {
        switch self {
        case .system: "Comme le système"
        case .light: "Clair"
        case .dark: "Sombre"
        }
    }
    var colorScheme: ColorScheme? {
        switch self {
        case .system: nil
        case .light: .light
        case .dark: .dark
        }
    }
}

/// Réglages de personnalisation, enregistrés dans les préférences de l'app (jamais dans la base).
/// Une valeur illisible est remplacée par la valeur par défaut.
@MainActor @Observable
final class AppPreferences {
    static let textScaleRange = 0.85...1.4
    /// La fiche (montant, bénéficiaire, date, catégorie, mémo, boutons) tient en 210 points.
    static let inspectorHeightRange = 210.0...600.0
    static let defaultInspectorHeight = 240.0

    private enum Key {
        static let theme = "theme", appearance = "appearance", density = "density", textScale = "textScale"
        static let alternatingRows = "alternatingRows", showSidebarBalances = "showSidebarBalances"
        static let showHiddenAccounts = "showHiddenAccounts", collapsedGroups = "collapsedGroups"
        static let inspectorVisible = "inspectorVisible", inspectorHeight = "inspectorHeight"
        static let sidebarBalance = "sidebarBalance"
        static let showPlannedInRegister = "showPlannedInRegister", homeHiddenGroups = "homeHiddenGroups"
        static func accent(_ t: ThemeID) -> String { "accent.\(t.rawValue)" }
        static func columns(_ account: String) -> String { "columns.\(account)" }
    }

    @ObservationIgnored private let defaults: UserDefaults

    var theme: ThemeID { didSet { defaults.set(theme.rawValue, forKey: Key.theme) } }
    var appearance: Appearance { didSet { defaults.set(appearance.rawValue, forKey: Key.appearance) } }
    var density: Density { didSet { defaults.set(density.rawValue, forKey: Key.density) } }
    /// Bornée à la lecture ; les écrans ne proposent que des valeurs dans `textScaleRange`.
    var textScale: Double { didSet { defaults.set(textScale, forKey: Key.textScale) } }
    var alternatingRows: Bool { didSet { defaults.set(alternatingRows, forKey: Key.alternatingRows) } }
    var showSidebarBalances: Bool { didSet { defaults.set(showSidebarBalances, forKey: Key.showSidebarBalances) } }
    /// Solde, solde validé (opérations pointées) ou les deux, dans la barre latérale.
    var sidebarBalance: SidebarBalance { didSet { defaults.set(sidebarBalance.rawValue, forKey: Key.sidebarBalance) } }
    var showHiddenAccounts: Bool { didSet { defaults.set(showHiddenAccounts, forKey: Key.showHiddenAccounts) } }
    /// Titres des groupes repliés dans la barre latérale.
    var collapsedGroups: Set<String> { didSet { defaults.set(Array(collapsedGroups).sorted(), forKey: Key.collapsedGroups) } }
    /// Registre : afficher les opérations prévues (échéances non validées). Masquées par défaut.
    var showPlannedInRegister: Bool { didSet { defaults.set(showPlannedInRegister, forKey: Key.showPlannedInRegister) } }
    /// Groupes masqués de l'Accueil ; nil tant que l'utilisateur n'a rien choisi (règle : groupes d'archives).
    var homeHiddenGroups: Set<String>? {
        didSet {
            if let homeHiddenGroups { defaults.set(Array(homeHiddenGroups).sorted(), forKey: Key.homeHiddenGroups) }
            else { defaults.removeObject(forKey: Key.homeHiddenGroups) }
        }
    }

    /// Un groupe dont le nom contient « archive » (ex. « GRP - ARCHIVES ») est masqué de l'Accueil par défaut.
    nonisolated static func looksArchived(_ name: String) -> Bool {
        name.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil).contains("archiv")
    }

    func isHiddenOnHome(_ group: String) -> Bool { homeHiddenGroups?.contains(group) ?? Self.looksArchived(group) }

    func setHiddenOnHome(_ group: String, _ hidden: Bool, allGroups: [String]) {
        var set = homeHiddenGroups ?? Set(allGroups.filter(Self.looksArchived))
        if hidden { set.insert(group) } else { set.remove(group) }
        homeHiddenGroups = set
    }

    var inspectorVisible: Bool { didSet { defaults.set(inspectorVisible, forKey: Key.inspectorVisible) } }
    /// Bornée à la lecture ; la poignée de la fiche passe par `clampedInspectorHeight`.
    var inspectorHeight: Double { didSet { defaults.set(inspectorHeight, forKey: Key.inspectorHeight) } }

    static func clampedInspectorHeight(_ value: Double) -> Double {
        min(max(value, inspectorHeightRange.lowerBound), inspectorHeightRange.upperBound)
    }
    /// Accent choisi par thème, « RRGGBB ».
    private var accents: [ThemeID: UInt32]

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        func double(_ key: String, _ fallback: Double) -> Double { defaults.object(forKey: key) == nil ? fallback : defaults.double(forKey: key) }
        func bool(_ key: String, _ fallback: Bool) -> Bool { defaults.object(forKey: key) == nil ? fallback : defaults.bool(forKey: key) }
        theme = defaults.string(forKey: Key.theme).flatMap(ThemeID.init(rawValue:)) ?? .ledger
        appearance = defaults.string(forKey: Key.appearance).flatMap(Appearance.init(rawValue:)) ?? .system
        density = defaults.string(forKey: Key.density).flatMap(Density.init(rawValue:)) ?? .normal
        textScale = min(max(double(Key.textScale, 1), Self.textScaleRange.lowerBound), Self.textScaleRange.upperBound)
        alternatingRows = bool(Key.alternatingRows, true)
        showSidebarBalances = bool(Key.showSidebarBalances, true)
        showHiddenAccounts = bool(Key.showHiddenAccounts, false)
        sidebarBalance = defaults.string(forKey: Key.sidebarBalance).flatMap(SidebarBalance.init(rawValue:)) ?? .balance
        collapsedGroups = Set(defaults.stringArray(forKey: Key.collapsedGroups) ?? [])
        inspectorVisible = bool(Key.inspectorVisible, true)
        showPlannedInRegister = bool(Key.showPlannedInRegister, false)
        homeHiddenGroups = defaults.stringArray(forKey: Key.homeHiddenGroups).map(Set.init)
        inspectorHeight = Self.clampedInspectorHeight(double(Key.inspectorHeight, Self.defaultInspectorHeight))
        var a: [ThemeID: UInt32] = [:]
        for t in ThemeID.allCases { if let v = defaults.string(forKey: Key.accent(t)).flatMap(Hex.parse) { a[t] = v } }
        accents = a
    }

    func accentHex(for theme: ThemeID) -> UInt32? { accents[theme] }

    func setAccentHex(_ value: UInt32?, for theme: ThemeID) {
        accents[theme] = value
        if let value { defaults.set(Hex.format(value), forKey: Key.accent(theme)) } else { defaults.removeObject(forKey: Key.accent(theme)) }
    }

    func columnCustomization(forAccount key: String) -> TableColumnCustomization<RegisterRowData> {
        guard let data = defaults.data(forKey: Key.columns(key)),
              let value = try? JSONDecoder().decode(TableColumnCustomization<RegisterRowData>.self, from: data) else {
            return TableColumnCustomization()
        }
        return value
    }

    func setColumnCustomization(_ value: TableColumnCustomization<RegisterRowData>, forAccount key: String) {
        if let data = try? JSONEncoder().encode(value) { defaults.set(data, forKey: Key.columns(key)) }
    }

    func removeColumnCustomization(forAccount key: String) {
        defaults.removeObject(forKey: Key.columns(key))
    }

    func resolvedTheme(dark: Bool) -> ResolvedTheme {
        .make(theme, dark: dark, accent: accents[theme], textScale: textScale, density: density, alternatingRows: alternatingRows)
    }
}
