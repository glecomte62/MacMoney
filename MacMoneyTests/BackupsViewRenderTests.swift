import SwiftData
import SwiftUI
import XCTest
@testable import MacMoney

/// L'écran Sauvegardes se dessine (avec des sauvegardes fictives) ; aperçu PNG dans MM_PREVIEW_OUT si défini.
@MainActor
final class BackupsViewRenderTests: XCTestCase {
    func testRendersList() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("mm-bview-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: dir) }
        let container = try DataLocation.openContainer(folder: dir)
        container.mainContext.insert(Account(name: "Compte fictif", kind: .checking)); try container.mainContext.save()
        let store = DataLocation.storeURL(in: dir)
        try Backup.run(storeURL: store, reason: "jour", now: Date(timeIntervalSince1970: 1_800_000_000))
        try Backup.run(storeURL: store, reason: "manuelle", now: Date(timeIntervalSince1970: 1_800_000_500))
        let view = BackupsView(storeURL: store)
            .environment(\.theme, ResolvedTheme.make(.ledger, dark: false))
            .modelContainer(container)
        let start = Date()
        let rep = try XCTUnwrap(ThemedComponentsTests.render(view, size: CGSize(width: 1100, height: 500)))
        XCTAssertLessThan(Date().timeIntervalSince(start), 5)
        if let out = ProcessInfo.processInfo.environment["MM_PREVIEW_OUT"] {
            try XCTUnwrap(rep.representation(using: .png, properties: [:]))
                .write(to: URL(fileURLWithPath: out).appendingPathComponent("sauvegardes.png"))
        }
    }
}
