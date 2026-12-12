import Foundation

/// Préparation de la base avant ouverture, et reprise unique de la base de Comptes 95 (copie cohérente vers
/// `MacMoney.store` ; l'ancienne base n'est jamais modifiée ni supprimée).
///
/// Règles :
/// - la reprise n'a lieu qu'une fois (marqueur dans les préférences et fichier marqueur à côté de la base) ;
/// - seulement dans le dossier par défaut (ou dans le dossier même de Comptes 95), jamais dans un dossier choisi
///   dans Mac Money ;
/// - un fichier évincé d'iCloud (marqueur `.nom.icloud`) n'est jamais remplacé par une base vide : son
///   téléchargement est lancé et une erreur demande de réessayer ;
/// - une base vide n'est créée sans demander qu'au tout premier lancement (pas de marqueur, pas de Comptes 95).
enum DataMigration {
    static let legacyStoreFileName = "Comptes95.store"
    static let noteFileName = "LISEZ-MOI-donnees-deplacees.txt"
    static let markerFileName = "MacMoney-reprise-faite.txt"
    static let doneKey = "legacyMigrationDone"

    enum Outcome: Equatable {
        /// La base existe : l'ouvrir.
        case storePresent
        /// La base de Comptes 95 vient d'être copiée.
        case migrated
        /// Pas de base : en créer une vide est légitime (premier lancement, ou demande explicite).
        case freshStart
    }

    enum MigrationError: Error, LocalizedError, Equatable {
        case legacyNotDownloaded
        case storeNotDownloaded
        case storeMissing(URL)

        var errorDescription: String? {
            switch self {
            case .legacyNotDownloaded:
                "La base de Comptes 95 est encore dans iCloud et n'est pas téléchargée sur ce Mac. Le téléchargement a été lancé : réessayez dans un instant."
            case .storeNotDownloaded:
                "Le fichier de la base Mac Money (\(DataLocation.storeFileName)) n'est pas encore téléchargé depuis iCloud sur ce Mac. Le téléchargement a été lancé : réessayez dans un instant."
            case .storeMissing(let folder):
                "Aucune base Mac Money (\(DataLocation.storeFileName)) dans le dossier :\n\(folder.path)\nSi vos données sont ailleurs, choisissez leur dossier. Sinon, vous pouvez créer une base vide."
            }
        }
    }

    // MARK: - Marqueur « reprise faite »

    static func isDone(folder: URL, defaults: UserDefaults) -> Bool {
        let fm = FileManager.default
        return defaults.bool(forKey: doneKey)
            || fm.fileExists(atPath: folder.appendingPathComponent(markerFileName).path)
            || fm.fileExists(atPath: folder.appendingPathComponent(".\(markerFileName).icloud").path)
    }

    /// À appeler une fois une base en place dans `folder` (reprise faite, base existante ou base vide créée).
    static func markDone(folder: URL, defaults: UserDefaults) {
        defaults.set(true, forKey: doneKey)
        let marker = folder.appendingPathComponent(markerFileName)
        guard !FileManager.default.fileExists(atPath: marker.path) else { return }
        let text = """
        Ne pas supprimer : ce fichier indique à Mac Money 2026 que ses données sont déjà en place dans ce dossier \
        (la reprise de Comptes 95 ne doit plus jamais être refaite).
        """
        try? text.write(to: marker, atomically: true, encoding: .utf8)
    }

    // MARK: - Préparation

    /// Vérifie le dossier `folder` avant ouverture de la base et fait la reprise si elle est permise.
    /// `allowEmpty` : l'utilisateur a demandé explicitement une base vide.
    static func prepare(folder: URL, legacyFolder: URL, defaultFolder: URL, defaults: UserDefaults,
                        allowEmpty: Bool = false) throws -> Outcome {
        let fm = FileManager.default
        let store = DataLocation.storeURL(in: folder)
        // Base ou journal évincés d'iCloud : jamais de base vide ni de reprise à leur place.
        if requestDownloadIfEvicted(store, in: folder) { throw MigrationError.storeNotDownloaded }
        if fm.fileExists(atPath: store.path) {
            markDone(folder: folder, defaults: defaults)
            return .storePresent
        }
        if allowEmpty { return .freshStart }
        if isDone(folder: folder, defaults: defaults) { throw MigrationError.storeMissing(folder) }
        let isDefault = same(folder, defaultFolder) || same(folder, legacyFolder)
        guard isDefault else { throw MigrationError.storeMissing(folder) }

        let legacyStore = legacyFolder.appendingPathComponent(legacyStoreFileName)
        if requestDownloadIfEvicted(legacyStore, in: legacyFolder) { throw MigrationError.legacyNotDownloaded }
        guard fm.fileExists(atPath: legacyStore.path) else { return .freshStart }
        try migrate(legacyStore: legacyStore, legacyFolder: legacyFolder, newFolder: folder)
        markDone(folder: folder, defaults: defaults)
        return .migrated
    }

    private static func same(_ a: URL, _ b: URL) -> Bool {
        a.standardizedFileURL.resolvingSymlinksInPath().path == b.standardizedFileURL.resolvingSymlinksInPath().path
    }

    /// Vrai si la base ou son journal ne sont présents que sous forme de marqueur iCloud ; lance alors leur téléchargement.
    private static func requestDownloadIfEvicted(_ store: URL, in folder: URL) -> Bool {
        let fm = FileManager.default
        var evicted = false
        for suffix in ["", "-wal", "-shm"] {
            let name = store.lastPathComponent + suffix
            let file = folder.appendingPathComponent(name)
            if !fm.fileExists(atPath: file.path), fm.fileExists(atPath: folder.appendingPathComponent(".\(name).icloud").path) {
                try? fm.startDownloadingUbiquitousItem(at: file)
                evicted = true
            }
        }
        return evicted
    }

    private static func migrate(legacyStore: URL, legacyFolder: URL, newFolder: URL) throws {
        let fm = FileManager.default
        let newStore = DataLocation.storeURL(in: newFolder)
        try fm.createDirectory(at: newFolder, withIntermediateDirectories: true)
        // Copie de sécurité dans les sauvegardes de Mac Money, jamais dans l'ancien dossier.
        let backup = try Backup.run(storeURL: legacyStore, reason: "avant-migration", into: newFolder)
        // Copie dans un fichier temporaire puis renommage : une copie interrompue ne passe jamais pour une base valide.
        let temp = newFolder.appendingPathComponent(DataLocation.storeFileName + ".tmp")
        try? fm.removeItem(at: temp)
        do {
            try Backup.copyDatabase(from: legacyStore, to: temp)
            try fm.moveItem(at: temp, to: newStore)
        } catch {
            try? fm.removeItem(at: temp)
            throw error
        }
        let sameFolder = same(legacyFolder, newFolder)
        let keep = sameFolder
            ? "Gardez ce dossier : il contient la base de Mac Money, ses sauvegardes et celles de Comptes 95 (Sauvegardes/)."
            : "Gardez ce dossier tant que vous n'avez pas vérifié Mac Money ; il contient aussi les sauvegardes de Comptes 95 (Sauvegardes/)."
        let note = """
        Les fichiers \(legacyStoreFileName) (-wal, -shm) ne sont plus utilisés par Mac Money, qui travaille \
        désormais sur une copie :
        \(newStore.path)

        \(keep)

        Une copie de sécurité de la base de Comptes 95, faite juste avant la reprise, se trouve dans :
        \(backup.path)

        N'utilisez plus Comptes 95 : ce que vous y saisiriez n'apparaîtrait pas dans Mac Money.
        """
        try? note.write(to: legacyFolder.appendingPathComponent(noteFileName), atomically: true, encoding: .utf8)
    }
}
