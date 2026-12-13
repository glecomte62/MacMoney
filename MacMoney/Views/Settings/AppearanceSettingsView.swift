import SwiftUI

/// Réglages (⌘,), onglet Apparence.
struct AppearanceSettingsView: View {
    @Environment(AppPreferences.self) private var prefs

    var body: some View {
        @Bindable var prefs = prefs
        TabView {
            Form {
                Picker("Thème", selection: $prefs.theme) {
                    ForEach(ThemeID.allCases) { Text($0.label).tag($0) }
                }
                Picker("Apparence", selection: $prefs.appearance) {
                    ForEach(Appearance.allCases) { Text($0.label).tag($0) }
                }
                HStack {
                    ColorPicker("Couleur d'accent", selection: accentBinding, supportsOpacity: false)
                    Button("Par défaut") { prefs.setAccentHex(nil, for: prefs.theme) }
                        .disabled(prefs.accentHex(for: prefs.theme) == nil)
                }
                Picker("Densité", selection: $prefs.density) {
                    ForEach(Density.allCases) { Text($0.label).tag($0) }
                }
                Slider(value: $prefs.textScale, in: AppPreferences.textScaleRange, step: 0.05) {
                    Text("Taille du texte")
                } minimumValueLabel: { Text("A").font(.system(size: 10)) } maximumValueLabel: { Text("A").font(.system(size: 16)) }
                Toggle("Lignes alternées dans le registre", isOn: $prefs.alternatingRows)
                Toggle("Soldes dans la barre latérale", isOn: $prefs.showSidebarBalances)
                Picker("Comptes", selection: $prefs.sidebarBalance) {
                    ForEach(SidebarBalance.allCases) { Text($0.label).tag($0) }
                }
                .pickerStyle(.radioGroup)
                .disabled(!prefs.showSidebarBalances)
                .help("Solde validé : solde initial et opérations pointées ou rapprochées seulement")
                Toggle("Afficher les comptes cachés", isOn: $prefs.showHiddenAccounts)
                Toggle("Fiche de l'opération sous le registre", isOn: $prefs.inspectorVisible)
            }
            .formStyle(.grouped)
            .tabItem { Label("Apparence", systemImage: "paintpalette") }
        }
        .frame(width: 540, height: 500)
    }

    private var accentBinding: Binding<Color> {
        Binding(get: { (prefs.accentHex(for: prefs.theme) ?? prefs.theme.palette(dark: false).accent).color },
                set: { prefs.setAccentHex(Hex.from($0), for: prefs.theme) })
    }
}
