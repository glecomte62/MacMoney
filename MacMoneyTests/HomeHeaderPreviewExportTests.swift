import SwiftData
import SwiftUI
import XCTest
@testable import MacMoney

/// Aperçu visuel (données fictives) de l'en-tête de l'Accueil (billets en fond, taux d'endettement), écrit en PNG
/// dans le dossier MM_PREVIEW_OUT ; ignoré sinon.
@MainActor
final class HomeHeaderPreviewExportTests: XCTestCase {
    func testExport() throws {
        guard let out = ProcessInfo.processInfo.environment["MM_PREVIEW_OUT"] else { throw XCTSkip("MM_PREVIEW_OUT non défini") }
        let container = try ModelContainer(for: Schema(SchemaModels.all), configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        let ctx = container.mainContext
        let g1 = AccountGroup(name: "COMPTES", order: 0); ctx.insert(g1)
        let g2 = AccountGroup(name: "EPARGNE", order: 1); ctx.insert(g2)
        let g3 = AccountGroup(name: "PRETS", order: 2); ctx.insert(g3)
        let a = Account(name: "Courant fictif", kind: .checking, group: g1, order: 0); ctx.insert(a)
        let s = Account(name: "Livret fictif", kind: .savings, group: g2, order: 1); ctx.insert(s)
        let loan = Account(name: "Prêt fictif", kind: .loan, group: g3, order: 2); ctx.insert(loan)
        loan.openingBalanceCents = -12_000_000
        s.openingBalanceCents = 850_000
        let salary = MacMoney.Category(name: "SALAIRE", kind: .income); ctx.insert(salary)
        let credit = MacMoney.Category(name: "CREDITS & EMPRUNTS"); ctx.insert(credit)
        try ctx.save()
        let now = ReportMonth(containing: Date())
        for back in 1...3 {
            let m = now.adding(-back)
            let pay = Transaction(account: a, date: Day.make(m.year, m.month, 25), payee: "Employeur fictif"); ctx.insert(pay)
            pay.setSplits([(320_000, salary, "")])
            let monthly = Transaction(account: a, date: Day.make(m.year, m.month, 5), payee: "Banque fictive"); ctx.insert(monthly)
            monthly.setSplits([(-115_000, credit, "")])
        }
        try ctx.save()
        let prefs = AppPreferences(defaults: UserDefaults(suiteName: "mm-preview-\(UUID().uuidString)")!)
        for (name, dark) in [("clair", false), ("sombre", true)] {
            let view = HomeView(onOpenAccount: { _ in })
                .environment(prefs).environment(DataCache(observe: false))
                .environment(\.theme, ResolvedTheme.make(.ledger, dark: dark))
                .environment(\.colorScheme, dark ? .dark : .light)
                .modelContainer(container)
            let size = CGSize(width: 1300, height: 420)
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
                .write(to: URL(fileURLWithPath: out).appendingPathComponent("accueil-\(name).png"))
        }
    }
}
