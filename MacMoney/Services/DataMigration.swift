import Foundation

/// Reprise de la base de Comptes 95 : copie cohérente vers `MacMoney.store`. L'ancienne base n'est jamais supprimée.
enum DataMigration {
    static let legacyStoreFileName = "Comptes95.store"
    static let noteFileName = "LISEZ-MOI-donnees-deplacees.txt"

    enum Outcome: Equatable { case nothingToDo, alreadyMigrated, migrated }

    enum MigrationError: Error, LocalizedError, Equatable {
        case legacyNotDownloaded
        var errorDescription: String? {
            "La base de Comptes 95 est encore dans iCloud et n'est pas téléchargée sur ce Mac. Le téléchargement a été lancé : réessayez dans un instant."
        }
    }

    static func migrateIfNeeded(legacyFolder: URL, newFolder: URL) throws -> Outcome {
        let fm = FileManager.default
        let newStore = DataLocation.storeURL(in: newFolder)
        if fm.fileExists(atPath: newStore.path) { return .alreadyMigrated }
        let legacyStore = legacyFolder.appendingPathComponent(legacyStoreFileName)
        guard fm.fileExists(atPath: legacyStore.path) else {
            // Fichier évincé d'iCloud : seul le marqueur caché existe. Ne pas créer une base vide en silence.
            let placeholder = legacyFolder.appendingPathComponent(".\(legacyStoreFileName).icloud")
            if fm.fileExists(atPath: placeholder.path) {
                try? fm.startDownloadingUbiquitousItem(at: legacyStore)
                throw MigrationError.legacyNotDownloaded
            }
            return .nothingToDo
        }
        let sameFolder = legacyFolder.standardizedFileURL.path == newFolder.standardizedFileURL.path

        try Backup.run(storeURL: legacyStore, reason: "avant-migration")
        try fm.createDirectory(at: newFolder, withIntermediateDirectories: true)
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
        let note: String
        if sameFolder {
            note = """
            Les données de Comptes 95 ont été copiées vers :
            \(newStore.path)
            Mac Money 2026 utilise désormais ce fichier. Le fichier \(legacyStoreFileName) \
            (et ses éventuels fichiers -wal et -shm) n'est plus utilisé ; vous pouvez le supprimer \
            à la main une fois Mac Money vérifié. Ne supprimez pas le dossier : il contient la base active.
            """
        } else {
            note = """
            Les données de Comptes 95 ont été copiées vers :
            \(newStore.path)
            Mac Money 2026 utilise désormais cette copie. Ce dossier n'est plus utilisé ; \
            vous pouvez le supprimer à la main une fois Mac Money vérifié.
            """
        }
        try? note.write(to: legacyFolder.appendingPathComponent(noteFileName), atomically: true, encoding: .utf8)
        return .migrated
    }
}
