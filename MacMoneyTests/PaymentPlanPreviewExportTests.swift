import SwiftData
import SwiftUI
import XCTest
@testable import MacMoney

/// Aperçu (données fictives) de l'écran Plans de paiement et de la feuille de création, clair et sombre, écrit en PNG
/// dans MM_PREVIEW_OUT ; ignoré sinon.
@MainActor
final class PaymentPlanPreviewExportTests: XCTestCase {
    func testExport() throws {
        guard let out = ProcessInfo.processInfo.environment["MM_PREVIEW_OUT"] else { throw XCTSkip("MM_PREVIEW_OUT non défini") }
        let container = try ModelContainer(for: Schema(SchemaModels.all), configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        let ctx = container.mainContext
        let a = Account(name: "Courant fictif", kind: .checking, order: 0); ctx.insert(a); a.key = "courant"
        try ctx.save()
        // Première mensualité un mois avant aujourd'hui : une payée, une en retard, les autres prévues.
        let start = Day.calendar.date(byAdding: .month, value: -1, to: Day.normalize(Date()))!
        let rows = zip(PaymentPlanMath.monthlyDates(first: start, count: 7), PaymentPlanMath.split(totalCents: 118_506, count: 7))
            .map { (date: $0.0, amountCents: $0.1) }
        let plan = try PaymentPlanStore.create(PaymentPlanStore.Draft(name: "Taxe fictive", payee: "Receveur fictif", iban: "BE00 0000 0000 0000",
                                                                      reference: "+++000/0000/00000+++", categoryPath: "Taxes › Taxe fictive",
                                                                      accountKey: "courant", totalCents: 118_506, rows: rows), context: ctx)
        PaymentPlanStore.transaction(of: plan.ordered[0], context: ctx)?.isPlanned = false
        try ctx.save()
        let prefs = AppPreferences(defaults: UserDefaults(suiteName: "mm-preview-\(UUID().uuidString)")!)
        let shots: [(String, Bool, AnyView, CGSize)] = [
            ("plans-clair", false, AnyView(PaymentPlansView(creating: .constant(false), onOpenTransaction: { _, _ in })), CGSize(width: 1000, height: 640)),
            ("plans-sombre", true, AnyView(PaymentPlansView(creating: .constant(false), onOpenTransaction: { _, _ in })), CGSize(width: 1000, height: 640)),
            ("plan-creation", false, AnyView(PaymentPlanEditorSheet(plan: nil)), CGSize(width: 560, height: 700)),
            ("plan-cloture", false, AnyView(PaymentPlanCloseSheet(plan: plan)), CGSize(width: 480, height: 300)),
        ]
        for (name, dark, view, size) in shots {
            let root = view.environment(prefs).environment(DataCache(observe: false))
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
