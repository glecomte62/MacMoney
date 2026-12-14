import SwiftData
import XCTest
@testable import MacMoney

@MainActor
final class BackupRestoreTests: XCTestCase {
    var dir: URL!

    override func setUpWithError() throws {
        dir = FileManager.default.temporaryDirectory.appendingPathComponent("mm-restore-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws { try? FileManager.default.removeItem(at: dir) }

    /// Base Mac Money fictive dans `folder`, avec les comptes nommés.
    func makeStore(_ folder: URL, accounts: [String]) throws -> URL {
        let container = try DataLocation.openContainer(folder: folder)
        for name in accounts { container.mainContext.insert(Account(name: name, kind: .checking)) }
        try container.mainContext.save()
        return DataLocation.storeURL(in: folder)
    }

    func accountNames(_ folder: URL) throws -> [String] {
        let container = try DataLocation.openContainer(folder: folder)
        return try container.mainContext.fetch(FetchDescriptor<Account>()).map(\.name).sorted()
    }

    func testListExportAndManualBackupsAreKept() throws {
        let store = try makeStore(dir, accounts: ["Compte fictif"])
        try Backup.run(storeURL: store, reason: "manuelle", now: Date(timeIntervalSince1970: 1_800_000_000))
        for i in 0..<12 { try Backup.run(storeURL: store, reason: "avant-import-icompta", now: Date(timeIntervalSince1970: 1_800_000_100 + Double(i))) }
        let list = Backup.list(storeURL: store)
        XCTAssertEqual(list.filter { $0.reason == "manuelle" }.count, 1, "jamais purgée")
        XCTAssertEqual(list.filter { $0.reason == "avant-import-icompta" }.count, 10)
        XCTAssertEqual(list.first?.label, "Avant import icompta")
        XCTAssertEqual(list.last?.label, "Sauvegarde manuelle")
        XCTAssertGreaterThan(list[0].size, 0)

        let exported = dir.appendingPathComponent("Copie fictive.store")
        try Backup.export(storeURL: store, to: exported)
        XCTAssertTrue(Backup.isMacMoneyStore(exported))
    }

    func testRestoreReplacesStoreAtNextOpenAfterSavingCurrent() throws {
        let other = dir.appendingPathComponent("autre", isDirectory: true)
        let source = try makeStore(other, accounts: ["Ancien compte fictif"])
        let data = dir.appendingPathComponent("donnees", isDirectory: true)
        let store = try makeStore(data, accounts: ["Compte actuel fictif"])

        // Comme dans l'app : on restaure une sauvegarde (fichier seul, sans -wal ni -shm).
        let backup = try Backup.run(storeURL: source, reason: "manuelle").appendingPathComponent(DataLocation.storeFileName)
        try Backup.scheduleRestore(from: backup, storeURL: store)
        XCTAssertTrue(Backup.hasPendingRestore(storeURL: store))
        let saved = try XCTUnwrap(Backup.applyPendingRestore(storeURL: store))
        XCTAssertTrue(saved.lastPathComponent.hasSuffix("-avant-restauration"))
        XCTAssertFalse(Backup.hasPendingRestore(storeURL: store))
        XCTAssertEqual(try accountNames(data), ["Ancien compte fictif"])
        // La base d'avant est dans la sauvegarde.
        let back = dir.appendingPathComponent("retour", isDirectory: true)
        try FileManager.default.createDirectory(at: back, withIntermediateDirectories: true)
        try FileManager.default.copyItem(at: saved.appendingPathComponent(DataLocation.storeFileName), to: DataLocation.storeURL(in: back))
        XCTAssertEqual(try accountNames(back), ["Compte actuel fictif"])
        XCTAssertNil(try Backup.applyPendingRestore(storeURL: store), "rien n'attend")
    }

    func testRefusesAFileThatIsNotMacMoney() throws {
        let store = try makeStore(dir, accounts: ["Compte fictif"])
        let junk = dir.appendingPathComponent("texte.store")
        try Data("pas une base".utf8).write(to: junk)
        XCTAssertThrowsError(try Backup.scheduleRestore(from: junk, storeURL: store))
        XCTAssertFalse(Backup.hasPendingRestore(storeURL: store))
    }
}
