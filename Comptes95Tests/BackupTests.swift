import SQLite3
import SwiftData
import XCTest
@testable import Comptes95

final class BackupTests: XCTestCase {
    var dir: URL!

    override func setUpWithError() throws {
        dir = FileManager.default.temporaryDirectory.appendingPathComponent("c95-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        var db: OpaquePointer?
        XCTAssertEqual(sqlite3_open(dir.appendingPathComponent("Comptes95.store").path, &db), SQLITE_OK)
        XCTAssertEqual(sqlite3_exec(db, "CREATE TABLE t(v TEXT); INSERT INTO t VALUES('fictif');", nil, nil, nil), SQLITE_OK)
        sqlite3_close(db)
    }

    override func tearDownWithError() throws { try? FileManager.default.removeItem(at: dir) }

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

    func testBackupIsSelfContainedDatabase() throws {
        let store = dir.appendingPathComponent("Comptes95.store")
        let out = try Backup.run(storeURL: store, reason: "import", now: Date(timeIntervalSince1970: 1_800_000_000))
        let names = try FileManager.default.contentsOfDirectory(atPath: out.path).sorted()
        XCTAssertEqual(names, ["Comptes95.store"])
        XCTAssertEqual(readRow(out.appendingPathComponent("Comptes95.store")), "fictif")
        XCTAssertTrue(out.lastPathComponent.hasSuffix("-import"))
        XCTAssertEqual(out.deletingLastPathComponent().lastPathComponent, "Sauvegardes")
    }

    func testPruneIgnoresForeignAndTempAndKeepsOthersSeparately() throws {
        let store = dir.appendingPathComponent("Comptes95.store")
        let root = dir.appendingPathComponent("Sauvegardes")
        try FileManager.default.createDirectory(at: root.appendingPathComponent("a-moi"), withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: root.appendingPathComponent("2020-01-01_000000-jour.tmp"), withIntermediateDirectories: true)
        _ = try Backup.run(storeURL: store, reason: "import", now: Date(timeIntervalSince1970: 1_700_000_000), keep: 1)
        for i in 0..<3 { _ = try Backup.run(storeURL: store, reason: "jour", now: Date(timeIntervalSince1970: Double(1_800_000_000 + i * 86_400)), keep: 1) }
        let all = try FileManager.default.contentsOfDirectory(atPath: root.path)
        XCTAssertTrue(all.contains("a-moi"))
        XCTAssertTrue(all.contains("2020-01-01_000000-jour.tmp"))
        XCTAssertEqual(all.filter { $0.hasSuffix("-jour") }.count, 1)
        XCTAssertEqual(all.filter { $0.hasSuffix("-import") }.count, 1)
    }

    func testKeepsOnlyLatest() throws {
        let store = dir.appendingPathComponent("Comptes95.store")
        for i in 0..<5 { _ = try Backup.run(storeURL: store, reason: "jour", now: Date(timeIntervalSince1970: Double(1_800_000_000 + i * 86_400)), keep: 3) }
        let all = try FileManager.default.contentsOfDirectory(atPath: dir.appendingPathComponent("Sauvegardes").path)
        XCTAssertEqual(all.filter { $0.hasSuffix("-jour") }.count, 3)
    }

    func testDailyOnlyOncePerDay() throws {
        let store = dir.appendingPathComponent("Comptes95.store")
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        XCTAssertNotNil(try Backup.dailyIfNeeded(storeURL: store, now: now))
        XCTAssertNil(try Backup.dailyIfNeeded(storeURL: store, now: now.addingTimeInterval(3600)))
        XCTAssertNotNil(try Backup.dailyIfNeeded(storeURL: store, now: now.addingTimeInterval(86_400 * 2)))
    }

    func testMissingStoreIsSkipped() throws {
        XCTAssertNil(try Backup.dailyIfNeeded(storeURL: dir.appendingPathComponent("absent.store"), now: Date()))
    }

    @MainActor
    func testBackupOfOpenSwiftDataStoreContainsRecentWrite() throws {
        let folder = dir.appendingPathComponent("vraie-base")
        let container = try DataLocation.openContainer(folder: folder)   // reste ouvert pendant la sauvegarde
        let ctx = ModelContext(container)
        ctx.insert(Account(name: "Compte sauvegardé fictif", kind: .checking))
        try ctx.save()

        let out = try Backup.run(storeURL: DataLocation.storeURL(in: folder), reason: "test")

        let restored = try DataLocation.openContainer(folder: out)
        let names = try ModelContext(restored).fetch(FetchDescriptor<Account>()).map(\.name)
        XCTAssertEqual(names, ["Compte sauvegardé fictif"])
        withExtendedLifetime(container) {}
    }
}
