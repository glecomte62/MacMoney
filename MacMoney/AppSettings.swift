import Foundation

enum AppSettings {
    private static let folderKey = "dataFolderPath"
    /// Domaine des préférences de Comptes 95 (ancien identifiant de l'app).
    private static let legacyDomain = "fr.glecomte.Comptes95"

    private static var comptes: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Mobile Documents/com~apple~CloudDocs/Documents/COMPTES", isDirectory: true)
    }

    static var defaultFolder: URL { comptes.appendingPathComponent("MacMoney", isDirectory: true) }

    /// Dossier choisi à la main dans Comptes 95, s'il y en avait un.
    static var legacyCustomFolder: URL? {
        UserDefaults(suiteName: legacyDomain)?.string(forKey: folderKey).map { URL(fileURLWithPath: $0, isDirectory: true) }
    }

    /// Où chercher l'ancienne base `Comptes95.store`.
    static var legacyFolder: URL { legacyCustomFolder ?? comptes.appendingPathComponent("Comptes95", isDirectory: true) }

    static var dataFolder: URL {
        get {
            UserDefaults.standard.string(forKey: folderKey).map { URL(fileURLWithPath: $0, isDirectory: true) }
                ?? legacyCustomFolder ?? defaultFolder
        }
        set { UserDefaults.standard.set(newValue.path, forKey: folderKey) }
    }
}
