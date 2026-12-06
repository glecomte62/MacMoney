import XCTest
@testable import Comptes95

final class IComptaReaderTests: XCTestCase {
    func testReadsAllTables() throws {
        let url = try IComptaFixture.make()
        defer { try? FileManager.default.removeItem(at: url) }
        let data = try IComptaReader.read(url)
        XCTAssertEqual(data.groups.map(\.name), ["Banque fictive"])
        XCTAssertEqual(data.accounts.map(\.name), ["Courant fictif", "Épargne fictive", "Ancien compte"])
        XCTAssertEqual(data.accounts[0].type, "ICAccountType.CheckingAccount")
        XCTAssertEqual(data.accounts[0].parentID, "G1")
        XCTAssertEqual(data.accounts[0].warningBalance, "100")
        XCTAssertTrue(data.accounts[2].hidden)
        XCTAssertFalse(data.accounts[2].includedInTotal)
        XCTAssertEqual(data.categories.count, 4)
        XCTAssertEqual(data.transactions.count, 8)
        XCTAssertEqual(data.splits.count, 8)
        let t3 = try XCTUnwrap(data.transactions.first { $0.id == "T3" })
        XCTAssertEqual(t3.valueDate, "2026-12-06")
        XCTAssertEqual(t3.number, "123")
        XCTAssertEqual(t3.comment, "memo")
        let s4a = try XCTUnwrap(data.splits.first { $0.id == "S4a" })
        XCTAssertEqual(s4a.linkedSplitID, "S4b")
        XCTAssertNil(s4a.categoryID)
    }

    func testRejectsNonIComptaFile() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("vide-\(UUID().uuidString).cdb")
        try Data("pas une base".utf8).write(to: url)
        defer { try? FileManager.default.removeItem(at: url) }
        XCTAssertThrowsError(try IComptaReader.read(url))
    }
}
