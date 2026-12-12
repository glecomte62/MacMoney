import SwiftData
import XCTest
@testable import MacMoney

@MainActor
final class FFMOImporterTests: XCTestCase {
    /// Classeur fictif au format FFMO (mêmes blocs et titres), compressé avec `ditto`.
    static func makeWorkbook(name: String = "FFMO_FICTIF_2026.xlsm") throws -> URL {
        let fm = FileManager.default
        let root = fm.temporaryDirectory.appendingPathComponent("ffmo-\(UUID().uuidString)", isDirectory: true)
        let src = root.appendingPathComponent("src", isDirectory: true)
        try fm.createDirectory(at: src.appendingPathComponent("xl/worksheets"), withIntermediateDirectories: true)
        try fm.createDirectory(at: src.appendingPathComponent("xl/_rels"), withIntermediateDirectories: true)
        let strings = ["Frais fixes fictifs", "Frais fixes Mensuels obligatoires ", "Énergie fictive", "Internet fictif",
                       "Total Frais Fixes Mensuels obligatoires", "Frais obligatoires durant l'année", "Taxe fictive",
                       "Assurance fictive", "Moyenne frais annuels", "Montant Sur Compte Debut Mois", "Mettre Mensuellement Sur Compte", "Jan"]
        let sst = "<sst xmlns=\"http://schemas.openxmlformats.org/spreadsheetml/2006/main\">" + strings.map { "<si><t>\($0)</t></si>" }.joined() + "</sst>"
        func s(_ ref: String, _ i: Int) -> String { "<c r=\"\(ref)\" t=\"s\"><v>\(i)</v></c>" }
        func n(_ ref: String, _ v: Double) -> String { "<c r=\"\(ref)\"><v>\(v)</v></c>" }
        func f(_ ref: String, _ formula: String, _ v: Double) -> String { "<c r=\"\(ref)\"><f>\(formula)</f><v>\(v)</v></c>" }
        let cols = ["E", "F", "G", "H", "I", "J", "K", "L", "M", "N", "O", "P"]
        var rows: [String] = []
        rows.append("<row r=\"1\">\(s("B1", 0))</row>")
        rows.append("<row r=\"2\">\(s("B2", 1))</row>")
        rows.append("<row r=\"3\">\(s("B3", 2))\(n("D3", 90))" + cols.enumerated().map { n("\($1)3", $0 == 1 ? 95.5 : 90) }.joined() + "</row>")
        rows.append("<row r=\"4\">\(s("B4", 3))\(n("D4", 40))" + cols.map { n("\($0)4", 40) }.joined() + "</row>")
        rows.append("<row r=\"6\">\(s("B6", 4))\(f("D6", "SUM(D3:D5)", 130))</row>")
        rows.append("<row r=\"7\">\(s("B7", 5))\(s("E7", 11))</row>")
        rows.append("<row r=\"8\">\(s("B8", 6))\(n("E8", 120))\(n("K8", 120))</row>")
        rows.append("<row r=\"9\">\(s("B9", 7))</row>")
        rows.append("<row r=\"11\">\(s("B11", 8))\(f("D11", "SUM(E11:P11)/12", 20))</row>")
        rows.append("<row r=\"13\">\(s("B13", 9))\(n("E13", 500))</row>")
        rows.append("<row r=\"14\">\(s("B14", 10))" + cols.map { n("\($0)14", 150) }.joined() + "</row>")
        let sheet = "<worksheet xmlns=\"http://schemas.openxmlformats.org/spreadsheetml/2006/main\"><sheetData>\(rows.joined())</sheetData></worksheet>"
        let workbook = """
        <workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships">
        <sheets><sheet name="FraisFixesMensuels" sheetId="1" r:id="rId1"/></sheets></workbook>
        """
        let rels = """
        <Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
        <Relationship Id="rId1" Type="worksheet" Target="worksheets/sheet1.xml"/></Relationships>
        """
        try sst.write(to: src.appendingPathComponent("xl/sharedStrings.xml"), atomically: true, encoding: .utf8)
        try sheet.write(to: src.appendingPathComponent("xl/worksheets/sheet1.xml"), atomically: true, encoding: .utf8)
        try workbook.write(to: src.appendingPathComponent("xl/workbook.xml"), atomically: true, encoding: .utf8)
        try rels.write(to: src.appendingPathComponent("xl/_rels/workbook.xml.rels"), atomically: true, encoding: .utf8)
        let out = root.appendingPathComponent(name)
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/ditto")
        p.arguments = ["-c", "-k", src.path, out.path]
        try p.run(); p.waitUntilExit()
        return out
    }

    func testParseFindsBlocksByTitle() throws {
        let url = try Self.makeWorkbook()
        let sheet = try XCTUnwrap(XLSXReader.read(url)["FraisFixesMensuels"])
        XCTAssertEqual(sheet["D6"], .number(130))
        let p = try FFMOImporter.parse(sheet)
        XCTAssertEqual(p.monthly.map(\.name), ["Énergie fictive", "Internet fictif"])
        XCTAssertEqual(p.monthly[0].planned, 9_000)
        XCTAssertEqual(p.monthly[0].amounts[2], 9_550)
        XCTAssertEqual(p.annual.map(\.name), ["Taxe fictive", "Assurance fictive"])
        XCTAssertEqual(p.annual[0].amounts, [1: 12_000, 7: 12_000])
        XCTAssertEqual(p.opening, 50_000)
        XCTAssertEqual(p.deposits.count, 12)
        XCTAssertThrowsError(try FFMOImporter.parse([:]))
    }

    func testRunImportsElapsedActualsOnlyAndIsIdempotent() throws {
        let url = try Self.makeWorkbook()
        let container = try ModelContainer(for: Schema(SchemaModels.all), configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        let ctx = container.mainContext
        let today = Day.make(2026, 3, 15)
        let r = try FFMOImporter.run(source: url, context: ctx, today: today)
        XCTAssertEqual(r, .init(year: 2026, monthly: 2, annual: 2, updated: 0, actuals: 5))   // 2 × (janv., févr.) + taxe janv.
        let charges = try FixedChargeSource.charges(ctx)
        XCTAssertEqual(charges.count, 4)
        XCTAssertEqual(charges.first { $0.name == "Assurance fictive" }?.active, false)
        let setup = try XCTUnwrap(FixedChargeSource.setup(year: 2026, context: ctx))
        XCTAssertEqual(setup.openingCents, 50_000)
        XCTAssertEqual(setup.deposits[5], 15_000)
        let res = try FixedChargeSource.compute(year: 2026, context: ctx, today: today)
        let elec = try XCTUnwrap(charges.first { $0.name == "Énergie fictive" })
        XCTAssertEqual(res.grid[.init(charge: elec.uid.uuidString, month: 2)]?.state, .mismatch)
        XCTAssertEqual(res.grid[.init(charge: elec.uid.uuidString, month: 3)]?.state, .expected)
        XCTAssertEqual(res.monthlyDeposit, 15_000)
        let again = try FFMOImporter.run(source: url, context: ctx, today: today)
        XCTAssertEqual(again.updated, 4)
        XCTAssertEqual(try FixedChargeSource.charges(ctx).count, 4)
        XCTAssertEqual(FFMOImporter.year(fileName: "FFMO.xlsm", today: today), 2026)
    }
}
