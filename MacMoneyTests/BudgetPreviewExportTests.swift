import SwiftData
import SwiftUI
import XCTest
@testable import MacMoney

/// Aperçu (données fictives) de l'écran Budget, clair et sombre, écrit en PNG dans MM_PREVIEW_OUT ; ignoré sinon.
@MainActor
final class BudgetPreviewExportTests: XCTestCase {
    func testExport() throws {
        guard let out = ProcessInfo.processInfo.environment["MM_PREVIEW_OUT"] else { throw XCTSkip("MM_PREVIEW_OUT non défini") }
        let container = try ModelContainer(for: Schema(SchemaModels.all), configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        let ctx = container.mainContext
        let a = Account(name: "Courant fictif", kind: .checking, order: 0); ctx.insert(a)
        let l = Account(name: "Livret fictif", kind: .savings, order: 1); ctx.insert(l)
        let vivre = MacMoney.Category(name: "Reste à vivre"); ctx.insert(vivre)
        let now = ReportMonth(containing: Date())
        var cats: [MacMoney.Category] = []
        for (name, cap) in [("Courses", 45_000), ("Horeca", 15_000), ("Voiture", 20_000), ("Frais journaliers", 10_000)] {
            let c = MacMoney.Category(name: name, parent: vivre); ctx.insert(c); cats.append(c)
            try BudgetStore.add(category: c, capCents: cap, context: ctx, today: now.previous.start)
        }
        for (i, c) in cats.enumerated() {
            for (m, d, cents) in [(now, 3, -9_000 * (i + 1)), (now, 9, -4_500), (now.previous, 12, -7_000 * (i + 1))] {
                let t = MacMoney.Transaction(account: a, date: Day.make(m.year, m.month, d), payee: "Commerce fictif"); ctx.insert(t)
                t.setSplits([(cents, c, "")])
            }
        }
        try ctx.save()
        let prefs = AppPreferences(defaults: UserDefaults(suiteName: "mm-preview-\(UUID().uuidString)")!)
        for (name, dark, month) in [("budget-clair", false, now), ("budget-sombre", true, now), ("budget-mois-passe", false, now.previous)] {
            let size = CGSize(width: 1000, height: 640)
            let root = BudgetView(initialMonth: month).environment(prefs).environment(DataCache(observe: false))
                .environment(\.theme, ResolvedTheme.make(.ledger, dark: dark)).modelContainer(container)
            let window = NSWindow(contentRect: NSRect(origin: .zero, size: size), styleMask: [.borderless], backing: .buffered, defer: false)
            let host = NSHostingView(rootView: root.frame(width: size.width, height: size.height, alignment: .top))
            window.contentView = host
            window.orderFront(nil)
            host.layoutSubtreeIfNeeded()
            RunLoop.main.run(until: Date().addingTimeInterval(1.0))
            host.layoutSubtreeIfNeeded()
            let rep = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds))
            host.cacheDisplay(in: host.bounds, to: rep)
            window.orderOut(nil)
            try XCTUnwrap(rep.representation(using: .png, properties: [:]))
                .write(to: URL(fileURLWithPath: out).appendingPathComponent("\(name).png"))
        }
    }
}
