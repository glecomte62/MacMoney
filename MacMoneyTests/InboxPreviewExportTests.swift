import SwiftData
import SwiftUI
import XCTest
@testable import MacMoney

/// Aperçu visuel (données fictives) de la boîte « À valider » avec un doublon probable et ses opérations
/// similaires, écrit en PNG dans le dossier MM_PREVIEW_OUT ; ignoré sinon.
@MainActor
final class InboxPreviewExportTests: XCTestCase {
    func testExport() throws {
        guard let out = ProcessInfo.processInfo.environment["MM_PREVIEW_OUT"] else { throw XCTSkip("MM_PREVIEW_OUT non défini") }
        let container = try ModelContainer(for: Schema(SchemaModels.all),
                                           configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        let ctx = container.mainContext
        let a = Account(name: "Courant fictif", kind: .checking, order: 0); ctx.insert(a)
        let food = MacMoney.Category(name: "Alimentation"); ctx.insert(food)
        for (d, m, amount, ref) in [(2, 12, -640, "A1"), (24, 11, -640, "A2"), (10, 11, -712, "A3"), (28, 10, -640, "A4")] {
            let t = Transaction(account: a, date: Day.make(2026, m, d), payee: "Boulangerie fictive"); ctx.insert(t)
            t.setSplits([(amount, food, "")]); t.status = .cleared; t.sourceID = "ref:" + ref
        }
        try ctx.save()
        _ = try ImportInbox.stage([
            ImportLine(date: Day.make(2026, 12, 3), amountCents: -640, payee: "BOULANGERIE FICTIVE", memo: "Pain"),
            ImportLine(date: Day.make(2026, 12, 11), amountCents: 150_000, payee: "EMPLOYEUR FICTIF", reference: "R9"),
        ], into: a, origin: .file, context: ctx)
        let prefs = AppPreferences(defaults: UserDefaults(suiteName: "mm-preview-\(UUID().uuidString)")!)
        for (name, dark) in [("clair", false), ("sombre", true)] {
            let view = InboxSection(account: a, onChanged: {})
                .environment(prefs).environment(DataCache(observe: false))
                .environment(\.theme, ResolvedTheme.make(.ledger, dark: dark))
                .environment(\.colorScheme, dark ? .dark : .light)
                .modelContainer(container)
            let size = CGSize(width: 1150, height: 330)
            let window = NSWindow(contentRect: NSRect(origin: .zero, size: size), styleMask: [.borderless], backing: .buffered, defer: false)
            let host = NSHostingView(rootView: view.frame(width: size.width, height: size.height, alignment: .top))
            window.contentView = host
            window.orderFront(nil)
            host.layoutSubtreeIfNeeded()
            RunLoop.main.run(until: Date().addingTimeInterval(1.0))
            host.layoutSubtreeIfNeeded()
            let rep = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds))
            host.cacheDisplay(in: host.bounds, to: rep)
            window.orderOut(nil)
            try XCTUnwrap(rep.representation(using: .png, properties: [:]))
                .write(to: URL(fileURLWithPath: out).appendingPathComponent("a-valider-\(name).png"))
        }
    }
}
