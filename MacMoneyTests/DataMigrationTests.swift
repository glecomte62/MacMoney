import SQLite3
import XCTest
@testable import MacMoney

final class DataMigrationTests: XCTestCase {
    var dir: URL!

    override func setUpWithError() throws {
        dir = FileManager.default.temporaryDirectory.appendingPathComponent("mm-mig-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws { try? FileManager.default.removeItem(at: dir) }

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

    func testCopiesLegacyStoreAndKeepsOldFolder() throws {
        let legacy = dir.appendingPathComponent("Comptes95")
        let new = dir.appendingPathComponent("MacMoney")
        try makeLegacyStore(in: legacy)

        let outcome = try DataMigration.migrateIfNeeded(legacyFolder: legacy, newFolder: new)

        XCTAssertEqual(outcome, .migrated)
        XCTAssertEqual(readRow(DataLocation.storeURL(in: new)), "fictif")
        XCTAssertTrue(FileManager.default.fileExists(atPath: legacy.appendingPathComponent(DataMigration.legacyStoreFileName).path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: legacy.appendingPathComponent(DataMigration.noteFileName).path))
        let backups = try FileManager.default.contentsOfDirectory(atPath: legacy.appendingPathComponent(Backup.folderName).path)
        XCTAssertTrue(backups.contains { $0.hasSuffix("-avant-migration") })
        XCTAssertFalse(FileManager.default.fileExists(atPath: new.appendingPathComponent("MacMoney.store.tmp").path))
    }

    func testSecondRunDoesNothing() throws {
        let legacy = dir.appendingPathComponent("Comptes95")
        let new = dir.appendingPathComponent("MacMoney")
        try makeLegacyStore(in: legacy)
        _ = try DataMigration.migrateIfNeeded(legacyFolder: legacy, newFolder: new)
        XCTAssertEqual(try DataMigration.migrateIfNeeded(legacyFolder: legacy, newFolder: new), .alreadyMigrated)
    }

    func testNothingToDoWithoutLegacyStore() throws {
        let outcome = try DataMigration.migrateIfNeeded(legacyFolder: dir.appendingPathComponent("absent"),
                                                        newFolder: dir.appendingPathComponent("MacMoney"))
        XCTAssertEqual(outcome, .nothingToDo)
    }

    func testSameFolderRenamesByCopy() throws {
        let folder = dir.appendingPathComponent("Perso")
        try makeLegacyStore(in: folder)
        XCTAssertEqual(try DataMigration.migrateIfNeeded(legacyFolder: folder, newFolder: folder), .migrated)
        XCTAssertEqual(readRow(DataLocation.storeURL(in: folder)), "fictif")
        XCTAssertEqual(readRow(folder.appendingPathComponent(DataMigration.legacyStoreFileName)), "fictif")
    }

    func testSameFolderNoteNeverSuggestsDeletingFolder() throws {
        let folder = dir.appendingPathComponent("Perso")
        try makeLegacyStore(in: folder)
        _ = try DataMigration.migrateIfNeeded(legacyFolder: folder, newFolder: folder)
        let note = try String(contentsOf: folder.appendingPathComponent(DataMigration.noteFileName), encoding: .utf8)
        XCTAssertTrue(note.contains("Comptes95.store"))
        XCTAssertFalse(note.contains("dossier n'est plus utilisé"))
    }

    func testICloudPlaceholderThrowsInsteadOfNothingToDo() throws {
        let legacy = dir.appendingPathComponent("Comptes95")
        let new = dir.appendingPathComponent("MacMoney")
        try FileManager.default.createDirectory(at: legacy, withIntermediateDirectories: true)
        FileManager.default.createFile(atPath: legacy.appendingPathComponent(".Comptes95.store.icloud").path, contents: Data())
        XCTAssertThrowsError(try DataMigration.migrateIfNeeded(legacyFolder: legacy, newFolder: new)) { error in
            XCTAssertEqual(error as? DataMigration.MigrationError, .legacyNotDownloaded)
        }
        XCTAssertFalse(FileManager.default.fileExists(atPath: DataLocation.storeURL(in: new).path))
    }

    func testStoreFileName() {
        XCTAssertEqual(DataLocation.storeFileName, "MacMoney.store")
    }
}
