import SQLite3
import XCTest
@testable import MacMoney

final class DataMigrationTests: XCTestCase {
    var dir: URL!

    override func setUpWithError() throws {
        dir = FileManager.default.temporaryDirectory.appendingPathComponent("mm-mig-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        suite = "mm-mig-tests-\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suite)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: dir)
        defaults.removePersistentDomain(forName: suite)
    }

    func makeLegacyStore(in folder: URL) throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        var db: OpaquePointer?
        XCTAssertEqual(sqlite3_open(folder.appendingPathComponent(DataMigration.legacyStoreFileName).path, &db), SQLITE_OK)
        XCTAssertEqual(sqlite3_exec(db, "CREATE TABLE t(v TEXT); INSERT INTO t VALUES('fictif');", nil, nil, nil), SQLITE_OK)
        sqlite3_close(db)
    }

    func readRow(_ url: URL) -> String? {
        var db: OpaquePointer?
        guard sqlite3_open_v2(url.path, &db, SQLITE_OPEN_READONLY, nil) == SQLITE_OK else { return nil }
        defer { sqlite3_close(db) }
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, "SELECT v FROM t", -1, &stmt, nil) == SQLITE_OK else { return nil }
        defer { sqlite3_finalize(stmt) }
        guard sqlite3_step(stmt) == SQLITE_ROW, let c = sqlite3_column_text(stmt, 0) else { return nil }
        return String(cString: c)
    }

    var defaults: UserDefaults!
    var suite: String!
    var legacy: URL { dir.appendingPathComponent("Comptes95") }
    var defaultFolder: URL { dir.appendingPathComponent("MacMoney") }
    var fm: FileManager { .default }

    func prepare(folder: URL? = nil, legacyFolder: URL? = nil, allowEmpty: Bool = false) throws -> DataMigration.Outcome {
        try DataMigration.prepare(folder: folder ?? defaultFolder, legacyFolder: legacyFolder ?? legacy,
                                  defaultFolder: defaultFolder, defaults: defaults, allowEmpty: allowEmpty)
    }

    func exists(_ url: URL) -> Bool { fm.fileExists(atPath: url.path) }

    func testCopiesLegacyStoreAndKeepsOldFolder() throws {
        try makeLegacyStore(in: legacy)
        // Sauvegardes de Comptes 95 déjà présentes dans l'ancien dossier.
        let oldBackups = legacy.appendingPathComponent(Backup.folderName)
        try fm.createDirectory(at: oldBackups.appendingPathComponent("2025-01-01_120000-jour"), withIntermediateDirectories: true)

        let outcome = try prepare()

        XCTAssertEqual(outcome, .migrated)
        XCTAssertEqual(readRow(DataLocation.storeURL(in: defaultFolder)), "fictif")
        XCTAssertTrue(exists(legacy.appendingPathComponent(DataMigration.legacyStoreFileName)))
        XCTAssertTrue(exists(legacy.appendingPathComponent(DataMigration.noteFileName)))
        // Sauvegarde d'avant reprise dans le nouveau dossier, rien de nouveau dans l'ancien.
        let backups = try fm.contentsOfDirectory(atPath: defaultFolder.appendingPathComponent(Backup.folderName).path)
        let pre = try XCTUnwrap(backups.first { $0.hasSuffix("-avant-migration") })
        XCTAssertEqual(readRow(defaultFolder.appendingPathComponent(Backup.folderName).appendingPathComponent(pre)
            .appendingPathComponent(DataMigration.legacyStoreFileName)), "fictif")
        XCTAssertEqual(try fm.contentsOfDirectory(atPath: oldBackups.path), ["2025-01-01_120000-jour"])
        XCTAssertFalse(exists(defaultFolder.appendingPathComponent("MacMoney.store.tmp")))
        XCTAssertTrue(DataMigration.isDone(folder: defaultFolder, defaults: defaults))
        XCTAssertTrue(exists(defaultFolder.appendingPathComponent(DataMigration.markerFileName)))
    }

    func testSecondRunDoesNothing() throws {
        try makeLegacyStore(in: legacy)
        _ = try prepare()
        XCTAssertEqual(try prepare(), .storePresent)
    }

    func testFreshInstallWithoutLegacyMayCreateEmptyBase() throws {
        XCTAssertEqual(try prepare(legacyFolder: dir.appendingPathComponent("absent")), .freshStart)
        XCTAssertFalse(exists(DataLocation.storeURL(in: defaultFolder)))
        // Une fois la base créée et marquée, sa disparition n'est plus jamais un « premier lancement ».
        try fm.createDirectory(at: defaultFolder, withIntermediateDirectories: true)
        DataMigration.markDone(folder: defaultFolder, defaults: defaults)
        XCTAssertThrowsError(try prepare(legacyFolder: dir.appendingPathComponent("absent")))
    }

    func testStorePresentMarksDone() throws {
        try makeLegacyStore(in: defaultFolder)
        try fm.moveItem(at: defaultFolder.appendingPathComponent(DataMigration.legacyStoreFileName),
                        to: DataLocation.storeURL(in: defaultFolder))
        XCTAssertEqual(try prepare(), .storePresent)
        XCTAssertTrue(DataMigration.isDone(folder: defaultFolder, defaults: defaults))
    }

    func testNeverMigratesAgainWhenStoreDisappears() throws {
        try makeLegacyStore(in: legacy)
        _ = try prepare()
        try fm.removeItem(at: DataLocation.storeURL(in: defaultFolder))

        XCTAssertThrowsError(try prepare()) { error in
            guard case .storeMissing = error as? DataMigration.MigrationError else { return XCTFail("\(error)") }
        }
        XCTAssertFalse(exists(DataLocation.storeURL(in: defaultFolder)))
        // Création explicite d'une base vide : autorisée, mais toujours sans reprise.
        XCTAssertEqual(try prepare(allowEmpty: true), .freshStart)
        XCTAssertFalse(exists(DataLocation.storeURL(in: defaultFolder)))
    }

    func testMarkerFileAloneBlocksMigration() throws {
        try makeLegacyStore(in: legacy)
        try fm.createDirectory(at: defaultFolder, withIntermediateDirectories: true)
        fm.createFile(atPath: defaultFolder.appendingPathComponent(DataMigration.markerFileName).path, contents: Data())
        XCTAssertThrowsError(try prepare())
        XCTAssertFalse(exists(DataLocation.storeURL(in: defaultFolder)))
    }

    func testDefaultsMarkerAloneBlocksMigration() throws {
        try makeLegacyStore(in: legacy)
        defaults.set(true, forKey: DataMigration.doneKey)
        XCTAssertThrowsError(try prepare())
        XCTAssertFalse(exists(DataLocation.storeURL(in: defaultFolder)))
    }

    func testNeverMigratesIntoUserChosenFolder() throws {
        try makeLegacyStore(in: legacy)
        let chosen = dir.appendingPathComponent("Choisi")
        try fm.createDirectory(at: chosen, withIntermediateDirectories: true)
        XCTAssertThrowsError(try prepare(folder: chosen)) { error in
            guard case .storeMissing = error as? DataMigration.MigrationError else { return XCTFail("\(error)") }
        }
        XCTAssertFalse(exists(DataLocation.storeURL(in: chosen)))
        XCTAssertEqual(try prepare(folder: chosen, allowEmpty: true), .freshStart)
        XCTAssertFalse(exists(DataLocation.storeURL(in: chosen)))
        XCTAssertEqual(try fm.contentsOfDirectory(atPath: chosen.path), [])
    }

    func testEvictedStoreThrowsAndNeverMigratesOrCreates() throws {
        try makeLegacyStore(in: legacy)
        try fm.createDirectory(at: defaultFolder, withIntermediateDirectories: true)
        fm.createFile(atPath: defaultFolder.appendingPathComponent(".MacMoney.store.icloud").path, contents: Data())
        for allowEmpty in [false, true] {
            XCTAssertThrowsError(try prepare(allowEmpty: allowEmpty)) { error in
                XCTAssertEqual(error as? DataMigration.MigrationError, .storeNotDownloaded)
            }
        }
        XCTAssertFalse(exists(DataLocation.storeURL(in: defaultFolder)))
        XCTAssertNil(try? fm.contentsOfDirectory(atPath: defaultFolder.appendingPathComponent(Backup.folderName).path))
    }

    func testEvictedJournalThrows() throws {
        try makeLegacyStore(in: defaultFolder)
        try fm.moveItem(at: defaultFolder.appendingPathComponent(DataMigration.legacyStoreFileName),
                        to: DataLocation.storeURL(in: defaultFolder))
        fm.createFile(atPath: defaultFolder.appendingPathComponent(".MacMoney.store-wal.icloud").path, contents: Data())
        XCTAssertThrowsError(try prepare()) { error in
            XCTAssertEqual(error as? DataMigration.MigrationError, .storeNotDownloaded)
        }
    }

    func testStoreErrorsAreFrench() {
        XCTAssertTrue(DataMigration.MigrationError.storeNotDownloaded.localizedDescription.contains("pas encore téléchargé depuis iCloud"))
        XCTAssertTrue(DataMigration.MigrationError.storeMissing(defaultFolder).localizedDescription.contains(defaultFolder.path))
    }

    func testSameFolderRenamesByCopy() throws {
        let folder = dir.appendingPathComponent("Perso")
        try makeLegacyStore(in: folder)
        XCTAssertEqual(try prepare(folder: folder, legacyFolder: folder), .migrated)
        XCTAssertEqual(readRow(DataLocation.storeURL(in: folder)), "fictif")
        XCTAssertEqual(readRow(folder.appendingPathComponent(DataMigration.legacyStoreFileName)), "fictif")
    }

    func testSameFolderNoteNeverSuggestsDeleting() throws {
        let folder = dir.appendingPathComponent("Perso")
        try makeLegacyStore(in: folder)
        _ = try prepare(folder: folder, legacyFolder: folder)
        let note = try String(contentsOf: folder.appendingPathComponent(DataMigration.noteFileName), encoding: .utf8)
        XCTAssertTrue(note.contains("Comptes95.store"))
        XCTAssertFalse(note.lowercased().contains("supprim"))
        XCTAssertFalse(note.contains("dossier n'est plus utilisé"))
    }

    func testDifferentFolderNoteNeverSuggestsDeleting() throws {
        try makeLegacyStore(in: legacy)
        _ = try prepare()
        let note = try String(contentsOf: legacy.appendingPathComponent(DataMigration.noteFileName), encoding: .utf8)
        XCTAssertTrue(note.contains("Comptes95.store"))
        XCTAssertTrue(note.contains(DataLocation.storeURL(in: defaultFolder).path))
        XCTAssertTrue(note.contains("Sauvegardes"))
        XCTAssertFalse(note.lowercased().contains("supprim"))
        XCTAssertFalse(note.contains("dossier n'est plus utilisé"))
    }

    /// Les sauvegardes de Comptes 95 (même nommage) ne sont jamais purgées par celles de Mac Money.
    func testSameFolderDailyBackupsNeverPruneComptes95Backups() throws {
        let folder = dir.appendingPathComponent("Perso")
        try makeLegacyStore(in: folder)
        let root = folder.appendingPathComponent(Backup.folderName)
        var old: [String] = []
        for i in 0..<12 {
            let name = String(format: "2025-01-%02d_120000-jour", i + 1)
            old.append(name)
            try fm.createDirectory(at: root.appendingPathComponent(name), withIntermediateDirectories: true)
            fm.createFile(atPath: root.appendingPathComponent(name).appendingPathComponent("Comptes95.store").path, contents: Data())
        }
        _ = try prepare(folder: folder, legacyFolder: folder)
        for i in 0..<3 {
            _ = try Backup.run(storeURL: DataLocation.storeURL(in: folder), reason: "jour",
                               now: Date(timeIntervalSince1970: Double(1_900_000_000 + i * 86_400)), keep: 1)
        }
        let all = try fm.contentsOfDirectory(atPath: root.path)
        for name in old { XCTAssertTrue(all.contains(name), name) }
        XCTAssertTrue(all.contains { $0.hasSuffix("-avant-migration") })
        XCTAssertEqual(all.filter { $0.hasSuffix("-jour") }.count, old.count + 1)
    }

    func testICloudPlaceholderThrowsInsteadOfNothingToDo() throws {
        try fm.createDirectory(at: legacy, withIntermediateDirectories: true)
        fm.createFile(atPath: legacy.appendingPathComponent(".Comptes95.store.icloud").path, contents: Data())
        XCTAssertThrowsError(try prepare()) { error in
            XCTAssertEqual(error as? DataMigration.MigrationError, .legacyNotDownloaded)
        }
        XCTAssertFalse(exists(DataLocation.storeURL(in: defaultFolder)))
    }

    func testStoreFileName() {
        XCTAssertEqual(DataLocation.storeFileName, "MacMoney.store")
    }
}
