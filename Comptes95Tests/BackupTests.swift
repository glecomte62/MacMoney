import XCTest
@testable import Comptes95

final class BackupTests: XCTestCase {
    var dir: URL!

    override func setUpWithError() throws {
        dir = FileManager.default.temporaryDirectory.appendingPathComponent("c95-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        for ext in ["", "-wal", "-shm"] {
            try Data("x\(ext)".utf8).write(to: dir.appendingPathComponent("Comptes95.store\(ext)"))
        }
    }

    override func tearDownWithError() throws { try? FileManager.default.removeItem(at: dir) }

    func testBackupCopiesStoreFiles() throws {
        let store = dir.appendingPathComponent("Comptes95.store")
        let out = try Backup.run(storeURL: store, reason: "import", now: Date(timeIntervalSince1970: 1_800_000_000))
        let names = try FileManager.default.contentsOfDirectory(atPath: out.path).sorted()
        XCTAssertEqual(names, ["Comptes95.store", "Comptes95.store-shm", "Comptes95.store-wal"])
        XCTAssertTrue(out.lastPathComponent.hasSuffix("-import"))
        XCTAssertEqual(out.deletingLastPathComponent().lastPathComponent, "Sauvegardes")
    }

    func testKeepsOnlyLatest() throws {
        let store = dir.appendingPathComponent("Comptes95.store")
        for i in 0..<5 { _ = try Backup.run(storeURL: store, reason: "jour", now: Date(timeIntervalSince1970: Double(1_800_000_000 + i * 86_400)), keep: 3) }
        let all = try FileManager.default.contentsOfDirectory(atPath: dir.appendingPathComponent("Sauvegardes").path)
        XCTAssertEqual(all.count, 3)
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
}
