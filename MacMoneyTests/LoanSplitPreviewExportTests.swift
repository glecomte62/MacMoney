import SwiftData
import SwiftUI
import XCTest
@testable import MacMoney

/// Aperçu visuel (données fictives) de la feuille des ventilations d'une mensualité de prêt et de l'aide
/// « Mensualité de prêt », écrit en PNG dans le dossier MM_PREVIEW_OUT ; ignoré sinon.
@MainActor
final class LoanSplitPreviewExportTests: XCTestCase {
    func testExport() throws {
        guard let out = ProcessInfo.processInfo.environment["MM_PREVIEW_OUT"] else { throw XCTSkip("MM_PREVIEW_OUT non défini") }
        let container = try ModelContainer(for: Schema(SchemaModels.all),
                                           configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        let ctx = container.mainContext
        let a = Account(name: "Courant fictif", kind: .checking, order: 0); ctx.insert(a)
        let loan = Account(name: "Prêt caravane fictif", kind: .loan, order: 1); ctx.insert(loan)
        let root = MacMoney.Category(name: "Crédits & emprunts"); ctx.insert(root)
        let interest = MacMoney.Category(name: "Intérêts prêt"); ctx.insert(interest); interest.parent = root
        let insurance = MacMoney.Category(name: "Assurance prêt"); ctx.insert(insurance); insurance.parent = root
        let terms = LoanTerms(account: loan, parameters: LoanParameters(
            principalCents: 2_000_000, annualRateMillis: 4_500, months: 60, firstDueDate: Day.make(2026, 1, 15),
            offerPaymentCents: Amortization.theoreticalPaymentCents(principalCents: 2_000_000, annualRateMillis: 4_500, months: 60),
            insuranceMode: .fixed, insuranceValue: 1_200))
        ctx.insert(terms)
        try ctx.save()
        let draft = TransactionDraft(date: Day.make(2026, 12, 15), payee: "MENSUALITE CARAVANE", number: "", method: "", memo: "",
                                     status: .none,
                                     splits: [.init(amountCents: -30_000, category: nil, memo: "Capital", transferAccount: loan, linkPeer: true),
                                              .init(amountCents: -8_485, category: interest, memo: "Intérêts")],
                                     transferAccount: nil)
        let t = try TransactionStore.create(draft, in: a, context: ctx)
        let prefs = AppPreferences(defaults: UserDefaults(suiteName: "mm-preview-\(UUID().uuidString)")!)
        let theme = ResolvedTheme.make(.ledger, dark: false)
        let views: [(String, AnyView, CGSize)] = [
            ("ventilations", AnyView(SplitEditorSheet(transaction: t)), CGSize(width: 700, height: 300)),
            ("mensualite-pret", AnyView(LoanSplitPopover(loans: [loan], categories: [root, insurance, interest], totalCents: -38_485,
                                                         date: Day.make(2026, 12, 15), initial: loan, onApply: { _ in })),
             CGSize(width: 480, height: 330)),
            ("contrepartie", AnyView(SplitEditorSheet(transaction: try XCTUnwrap(TransactionStore.splitPeers(of: t, context: ctx).first))),
             CGSize(width: 700, height: 260)),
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
