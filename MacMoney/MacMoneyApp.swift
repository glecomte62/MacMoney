import SwiftData
import SwiftUI

@main
struct MacMoneyApp: App {
    static var isRunningTests: Bool { ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil }
    @State private var prefs = AppPreferences()

    var body: some Scene {
        Window("Mac Money 2026", id: "main") {
            if Self.isRunningTests { Text("Tests") } else { RootView().themed(prefs) }
        }
        .defaultSize(width: 1280, height: 820)
        .commands { RegisterMenuCommands() }
        Settings {
            AppearanceSettingsView().themed(prefs)
        }
    }
}

extension View {
    /// Injecte les préférences et le thème actif (selon le mode clair / sombre affiché).
    func themed(_ prefs: AppPreferences) -> some View { modifier(ThemedRoot(prefs: prefs)) }
}

private struct ThemedRoot: ViewModifier {
    var prefs: AppPreferences
    @Environment(\.colorScheme) private var colorScheme

    func body(content: Content) -> some View {
        let theme = prefs.resolvedTheme(dark: colorScheme == .dark)
        content
            .environment(prefs)
            .environment(\.theme, theme)
            .tint(theme.accent.color)
            .preferredColorScheme(prefs.appearance.colorScheme)
    }
}

struct RootView: View {
    @State private var container: ModelContainer?
    @State private var error: String?
    /// La base est absente alors qu'elle ne devrait pas : propose « Créer une base vide » (jamais en silence).
    @State private var canCreateEmpty = false
    @State private var folder = AppSettings.dataFolder
    @State private var backupWarning: String?
    @State private var restoredNotice: String?
    @State private var cache = DataCache()
    @State private var logos = PayeeLogos()
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.theme) private var theme

    var body: some View {
        Group {
            if let container {
                MainWindow(storeURL: DataLocation.storeURL(in: folder), backupWarning: backupWarning ?? restoredNotice)
                    .modelContainer(container).environment(cache).environment(logos)
            } else if let error {
                VStack(spacing: 12) {
                    ThemedTitle(text: "Impossible d'ouvrir les données")
                    Text(error).foregroundStyle(theme.palette.registerText.color)
                    Text("L'ancienne base de Comptes 95 n'a pas été modifiée.").font(theme.font(11))
                        .foregroundStyle(theme.palette.registerSecondaryText.color)
                    HStack {
                        if canCreateEmpty {
                            Button("Créer une base vide") { open(allowEmpty: true) }.buttonStyle(ThemedButtonStyle())
                                .help("Crée une base Mac Money vide dans ce dossier")
                        }
                        Button("Choisir un dossier…", action: chooseFolder).buttonStyle(ThemedButtonStyle())
                        Button("Réessayer") { open() }.buttonStyle(ThemedButtonStyle(prominent: true))
                    }
                }
                .padding(30)
                .themedSurface(.inspector)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .themedSurface(.window)
            } else {
                Color.clear.themedSurface(.window)
            }
        }
        .frame(minWidth: 1000, minHeight: 640)
        .onAppear { if container == nil { open() } }
        .onChange(of: scenePhase) { _, phase in
            // La sauvegarde en ligne SQLite est sûre même base ouverte.
            if phase == .active, container != nil { runDailyBackup() }
        }
    }

    private func open(allowEmpty: Bool = false) {
        do {
            // Restauration demandée depuis l'écran Sauvegardes : appliquée avant toute ouverture de la base.
            if let saved = try Backup.applyPendingRestore(storeURL: DataLocation.storeURL(in: folder)) {
                backupWarning = nil
                restoredNotice = "Sauvegarde restaurée. La base d'avant est dans « \(saved.lastPathComponent) »."
            }
            // Vérifie la base (iCloud, absence) et fait la reprise unique de Comptes 95 si elle est permise.
            _ = try DataMigration.prepare(folder: folder, legacyFolder: AppSettings.legacyFolder,
                                          defaultFolder: AppSettings.defaultFolder, defaults: .standard,
                                          allowEmpty: allowEmpty)
            // Sauvegarde du jour avant toute ouverture de la base ; un échec n'empêche pas l'ouverture.
            runDailyBackup()
            let opened = try DataLocation.openContainer(folder: folder)
            DataMigration.markDone(folder: folder, defaults: .standard)
            // Clés stables des comptes (routage, réglages par compte) avant tout affichage.
            try AccountStore.assignMissingKeys(context: opened.mainContext)
            container = opened
            cache.invalidate()
            logos.attach(opened)
            error = nil
            canCreateEmpty = false
        } catch {
            if case .storeMissing = error as? DataMigration.MigrationError { canCreateEmpty = true } else { canCreateEmpty = false }
            self.error = error.localizedDescription
        }
    }

    private func runDailyBackup() {
        do {
            _ = try Backup.dailyIfNeeded(storeURL: DataLocation.storeURL(in: folder))
            backupWarning = nil
        } catch {
            backupWarning = "Sauvegarde du jour impossible : \(error.localizedDescription)"
        }
    }

    private func chooseFolder() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.prompt = "Choisir"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        AppSettings.dataFolder = url
        folder = url
        open()
    }
}
