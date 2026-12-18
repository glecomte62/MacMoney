import SwiftData
import SwiftUI
import XCTest
@testable import MacMoney

/// Aperçu visuel (données fictives) du registre et de la fiche en mode virement, écrit en PNG dans le dossier
/// MM_PREVIEW_OUT ; ignoré sinon.
@MainActor
final class RegisterPreviewExportTests: XCTestCase {
    func testExport() throws {
        guard let out = ProcessInfo.processInfo.environment["MM_PREVIEW_OUT"] else { throw XCTSkip("MM_PREVIEW_OUT non défini") }
        // Thème de l'aperçu : MM_PREVIEW_THEME (identifiant, ex. « ciel »), sinon Livre coloré.
        let themeID = ProcessInfo.processInfo.environment["MM_PREVIEW_THEME"].flatMap(ThemeID.init(rawValue:)) ?? .ledger
        let container = try ModelContainer(for: Schema(SchemaModels.all),
                                           configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        let ctx = container.mainContext
        let a = Account(name: "Courant fictif", kind: .checking, order: 0); ctx.insert(a)
        let s = Account(name: "Épargne fictive", kind: .savings, order: 1); ctx.insert(s)
        let loan = Account(name: "Prêt fictif", kind: .loan, order: 2); ctx.insert(loan)
        let cats = ["Alimentation", "Énergie", "Loisirs", "Santé", "Transport"].map { n -> MacMoney.Category in
            let c = MacMoney.Category(name: n); ctx.insert(c); return c
        }
        for i in 0..<14 {
            let t = Transaction(account: a, date: Day.make(2026, 12, 1 + i), payee: "Commerce fictif \(i + 1)"); ctx.insert(t)
            t.setSplits([(-(1_000 + i * 137), cats[i % cats.count], "")])
        }
        try ctx.save()
        let draft = TransactionDraft(date: Day.make(2026, 12, 15), payee: "Mise de côté", number: "", method: "", memo: "",
                                     status: .none, splits: [.init(amountCents: -20_000, category: nil, memo: "")],
                                     transferAccount: s, countsInReports: false)
        let transfer = try TransactionStore.create(draft, in: a, context: ctx)
        let model = RegisterModel()
        model.reload(account: a, context: ctx)
        var rows = model.rows.sorted { $0.order > $1.order }
        for i in rows.indices { rows[i].stripe = i % 2 == 1 }
        let prefs = AppPreferences(defaults: UserDefaults(suiteName: "mm-preview-\(UUID().uuidString)")!)
        a.transactions.prefix(5).forEach { $0.status = .cleared }
        try ctx.save()
        prefs.sidebarBalance = .both
        let sidebar = SidebarView(destination: .constant(.home), onEditAccount: { _ in }, onNewAccount: {})
            .environment(prefs).environment(DataCache(observe: false)).environment(\.theme, ResolvedTheme.make(themeID, dark: false))
            .modelContainer(container)
        let srep = try XCTUnwrap(ThemedComponentsTests.render(sidebar, size: CGSize(width: 320, height: 420)))
        try XCTUnwrap(srep.representation(using: .png, properties: [:]))
            .write(to: URL(fileURLWithPath: out).appendingPathComponent("barre-laterale.png"))
        for (name, dark) in [("clair", false), ("sombre", true)] {
            let theme = ResolvedTheme.make(themeID, dark: dark)
            let view = VStack(spacing: 0) {
                RegisterTable(rows: rows, selection: .constant(rows[3].id), sortOrder: .constant([KeyPathComparator(\RegisterRowData.order, order: .reverse)]),
                              customization: .constant(TableColumnCustomization()), onToggleCleared: { _ in }, onDelete: { _ in })
                TransactionInspector(account: a, transaction: transfer, revision: 0, onSaved: { _ in }, onEditSplits: { _ in })
                    .frame(height: 240)
            }
            .environment(prefs).environment(DataCache(observe: false)).environment(\.theme, theme)
            .environment(\.colorScheme, dark ? .dark : .light)
            .modelContainer(container)
            let size = CGSize(width: 1150, height: 720)
            let window = NSWindow(contentRect: NSRect(origin: .zero, size: size), styleMask: [.borderless], backing: .buffered, defer: false)
            let host = NSHostingView(rootView: view.frame(width: size.width, height: size.height))
            window.contentView = host
            window.orderFront(nil)
            host.layoutSubtreeIfNeeded()
            RunLoop.main.run(until: Date().addingTimeInterval(1.0))
            host.layoutSubtreeIfNeeded()
            let rep = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds))
            host.cacheDisplay(in: host.bounds, to: rep)
            window.orderOut(nil)
            try XCTUnwrap(rep.representation(using: .png, properties: [:]))
                .write(to: URL(fileURLWithPath: out).appendingPathComponent("registre-\(name).png"))
        }
    }
}
