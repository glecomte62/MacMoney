import SwiftData
import SwiftUI
import XCTest
@testable import MacMoney

/// Aperçu (données fictives) du compte titres : registre avec la fiche d'un achat, panneau Portefeuille, Accueil,
/// clair et sombre, écrit en PNG dans MM_PREVIEW_OUT ; ignoré sinon.
@MainActor
final class PortfolioPreviewExportTests: XCTestCase {
    func testExport() throws {
        guard let out = ProcessInfo.processInfo.environment["MM_PREVIEW_OUT"] else { throw XCTSkip("MM_PREVIEW_OUT non défini") }
        let container = try ModelContainer(for: Schema(SchemaModels.all), configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        let ctx = container.mainContext
        let a = Account(name: "Titres fictif", kind: .investment, order: 0); ctx.insert(a); a.key = "titres"
        let courant = Account(name: "Courant fictif", kind: .checking, order: 1); ctx.insert(courant); courant.key = "courant"
        try ctx.save()
        let today = Day.normalize(Date())
        func day(_ offset: Int) -> Date { Day.calendar.date(byAdding: .day, value: offset, to: today)! }
        let depot = try TransactionStore.create(TransactionDraft(date: day(-60), payee: "Versement fictif", number: "", method: "", memo: "",
                                                                 status: .cleared, splits: [.init(amountCents: 500_000, category: nil, memo: "")],
                                                                 transferAccount: courant, pendingCategoryPath: nil, countsInReports: false,
                                                                 isRefund: false), in: a, context: ctx)
        _ = depot
        let usd = try PortfolioStore.createSecurity(in: a, name: "Société fictive", symbol: "FICT", isin: "", currency: "USD", context: ctx)
        let eur = try PortfolioStore.createSecurity(in: a, name: "ETF Monde fictif", symbol: "MONDE", isin: "", currency: "EUR", context: ctx)
        let old = try PortfolioStore.createSecurity(in: a, name: "Ancienne fictive", symbol: "OLD", isin: "", currency: "USD", context: ctx)
        _ = try PortfolioStore.createSecurity(in: a, name: "Inutilisée fictive", symbol: "VIDE", isin: "", currency: "EUR", context: ctx)
        func trade(_ kind: SecurityTradeKind, _ s: Security, _ d: Int, q: Int, price: Int, fx: Int, fees: Int = 0) throws -> MacMoney.Transaction {
            let cents = PortfolioMath.proposedAmountCents(kind: kind, quantityE8: q, unitPriceMicros: price, feesMicros: fees, fxRateMicros: fx)
            let entry = TradeEntry(kind: kind, quantity: PortfolioMath.format(q, scale: 8, maxFraction: 8))
            let category = kind == .dividend ? try PortfolioStore.dividendCategory(context: ctx) : nil
            let t = try TransactionStore.create(TransactionDraft(date: day(d), payee: entry.autoPayee(symbol: s.label), number: "", method: "",
                                                                 memo: "", status: .none, splits: [.init(amountCents: cents, category: category, memo: "")],
                                                                 transferAccount: nil, pendingCategoryPath: nil,
                                                                 countsInReports: kind == .dividend ? nil : false, isRefund: false), in: a, context: ctx)
            try PortfolioStore.apply(TradeDraft(kind: kind, security: s, quantityE8: q, unitPriceMicros: price, feesMicros: fees, fxRateMicros: fx),
                                     to: t, context: ctx)
            return t
        }
        let e8 = 100_000_000
        let buy = try trade(.buy, usd, -50, q: 10 * e8, price: 180_000_000, fx: 1_080_000, fees: 1_000_000)
        _ = try trade(.buy, usd, -20, q: 25 * e8 / 10, price: 195_500_000, fx: 1_090_000)
        _ = try trade(.buy, eur, -45, q: 12 * e8, price: 98_000_000, fx: 1_000_000)
        _ = try trade(.dividend, usd, -10, q: 0, price: 2_400_000, fx: 1_100_000, fees: 360_000)
        _ = try trade(.buy, old, -40, q: 5 * e8, price: 20_000_000, fx: 1_080_000, fees: 1_000_000)
        _ = try trade(.sell, old, -15, q: 5 * e8, price: 17_000_000, fx: 1_070_000, fees: 1_000_000)
        try PortfolioStore.setRate("USD", micros: 1_085_000, date: today, context: ctx)
        try PortfolioStore.setPrice(usd, micros: 212_350_000, date: today, context: ctx)
        try PortfolioStore.setPrice(eur, micros: 103_420_000, date: day(-9), context: ctx)

        let prefs = AppPreferences(defaults: UserDefaults(suiteName: "mm-preview-\(UUID().uuidString)")!)
        let shots: [(String, Bool, AnyView, CGSize)] = [
            ("portefeuille-clair", false, AnyView(VStack(spacing: 0) { PortfolioHeaderView(account: a); PortfolioView(account: a, onOpenTransaction: { _ in }) }),
             CGSize(width: 1100, height: 520)),
            ("portefeuille-sombre", true, AnyView(VStack(spacing: 0) { PortfolioHeaderView(account: a); PortfolioView(account: a, onOpenTransaction: { _ in }) }),
             CGSize(width: 1100, height: 520)),
            ("fiche-achat", false, AnyView(TransactionInspector(account: a, transaction: buy, revision: 0, onSaved: { _ in }, onEditSplits: { _ in })),
             CGSize(width: 1100, height: 240)),
            ("fiche-nouvelle", false, AnyView(TransactionInspector(account: a, transaction: nil, revision: 0, onSaved: { _ in }, onEditSplits: { _ in })),
             CGSize(width: 1100, height: 240)),
            ("titres-operations", false, AnyView(SecurityTradesSheet(security: usd, onOpen: { _ in })), CGSize(width: 560, height: 360)),
            ("accueil", false, AnyView(HomeView(onOpenAccount: { _ in })), CGSize(width: 1100, height: 700)),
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
