import PDFKit
import XCTest
@testable import MacMoney

/// Impression du registre : lignes réparties sur des pages A4, PDF lisible avec le nom du compte et les montants.
@MainActor
final class RegisterPrintTests: XCTestCase {
    private func rows(_ n: Int) -> [RegisterRowData] {
        (0..<n).map { i in
            RegisterRowData(id: UUID(), date: Day.make(2026, 12, 1 + i % 28), number: "", payee: "Bénéficiaire fictif \(i)",
                            category: "Vie courante › Courses", memo: i % 3 == 0 ? "note" : "",
                            amountCents: i % 5 == 0 ? 150_000 : -(1_000 + i), status: i % 2 == 0 ? .cleared : .none,
                            balanceCents: 500_000 - i * 1_000, isPlanned: i == 1)
        }
    }

    func testChunks() {
        XCTAssertEqual(RegisterPrint.chunks([]).count, 1, "une page vide plutôt que rien")
        XCTAssertEqual(RegisterPrint.chunks(rows(44)).map(\.count), [44])
        XCTAssertEqual(RegisterPrint.chunks(rows(100)).map(\.count), [44, 44, 12])
    }

    func testPDF() throws {
        let header = RegisterPrint.Header(account: "Compte fictif", bank: "Banque Exemple", search: "",
                                          summary: Ledger.Summary(final: 412_345, today: 400_000, cleared: 390_000, unclearedCount: 3),
                                          printed: Day.make(2026, 12, 14))
        let url = try RegisterPrint.pdf(header: header, rows: rows(100), theme: ResolvedTheme.make(.ledger, dark: false))
        defer { try? FileManager.default.removeItem(at: url) }
        let doc = try XCTUnwrap(PDFDocument(url: url))
        XCTAssertEqual(doc.pageCount, 3)
        let first = doc.page(at: 0)?.string ?? ""
        XCTAssertTrue(first.contains("Compte fictif"))
        XCTAssertTrue(first.contains("Banque Exemple"))
        XCTAssertTrue(first.contains("100 opérations"))
        XCTAssertTrue(first.contains("Page 1 / 3"))
        // Espaces des milliers : insécables dans le PDF, à ignorer pour comparer.
        let compact = { (s: String) in s.unicodeScalars.filter { !CharacterSet.whitespaces.contains($0) }.map(String.init).joined() }
        XCTAssertTrue(compact(first).contains(compact(Money.format(150_000))))
        if let out = ProcessInfo.processInfo.environment["MM_PREVIEW_OUT"] {
            try FileManager.default.copyItem(at: url, to: URL(fileURLWithPath: out).appendingPathComponent("registre-imprime.pdf"))
        }
    }
}
