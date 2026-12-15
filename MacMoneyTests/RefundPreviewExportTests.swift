import SwiftData
import SwiftUI
import XCTest
@testable import MacMoney

/// Aperçu visuel (données fictives) de la liste des opérations d'une catégorie et de la fiche d'un remboursement,
/// écrit en PNG dans le dossier MM_PREVIEW_OUT ; ignoré sinon.
@MainActor
final class RefundPreviewExportTests: XCTestCase {
    func testExport() throws {
        guard let out = ProcessInfo.processInfo.environment["MM_PREVIEW_OUT"] else { throw XCTSkip("MM_PREVIEW_OUT non défini") }
        let container = try ModelContainer(for: Schema(SchemaModels.all), configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        let ctx = container.mainContext
        let a = Account(name: "Courant fictif", kind: .checking, order: 0); ctx.insert(a)
        let health = MacMoney.Category(name: "Santé"); ctx.insert(health)
        let me = MacMoney.Category(name: "Santé fictive"); ctx.insert(me); me.parent = health
        try ctx.save()
        var refund: MacMoney.Transaction?
        for (d, amount, payee, isRefund) in [(3, -6_500, "Pharmacie fictive", false), (8, -18_378, "Hôpital fictif", false),
                                             (12, 20_000, "Mutuelle fictive", true), (14, 6_576, "Remboursement INAMI fictif", false)] {
            var entry = RegisterEntry(date: Day.make(2026, 12, d), number: "", payee: payee, category: "Santé › Santé fictive", memo: "",
                                      debit: amount < 0 ? Money.format(-amount) : "", credit: amount > 0 ? Money.format(amount) : "")
            entry.isRefund = isRefund
            let t = try TransactionStore.create(try entry.draft(account: a, context: ctx), in: a, context: ctx)
            if isRefund { refund = t }
        }
        let prefs = AppPreferences(defaults: UserDefaults(suiteName: "mm-preview-\(UUID().uuidString)")!)
        let theme = ResolvedTheme.make(.ledger, dark: false)
        let month = ReportMonth(containing: Day.make(2026, 12, 1))
        let data = ReportData.make(accounts: [a], categories: [health, me], grouping: .sub, months: [month], dark: false,
                                   today: Day.make(2026, 12, 20))
        let views: [(String, AnyView, CGSize)] = [
            ("arbre", AnyView(CategoryTreeTable(data: data, onOpen: { _ in })), CGSize(width: 900, height: 160)),
            ("operations-categorie", AnyView(CategoryOperationsSheet(
                title: "Santé › Santé fictive", period: "Décembre 2026",
                entries: Reports.operations(data.operations, treeKey: "Santé › Santé fictive", from: month.start, to: month.end),
                onOpen: { _ in })), CGSize(width: 860, height: 420)),
            ("fiche-remboursement", AnyView(TransactionInspector(account: a, transaction: refund, revision: 0, onSaved: { _ in },
                                                                 onEditSplits: { _ in })), CGSize(width: 1100, height: 240)),
        ]
        for (name, view, size) in views {
            let root = view.environment(prefs).environment(DataCache(observe: false)).environment(\.theme, theme)
                .modelContainer(container)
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
