import SwiftData
import SwiftUI
import XCTest
@testable import MacMoney

/// Aperçu visuel (données fictives) du détail d'une case de charge fixe reliée à une opération d'un autre compte,
/// écrit en PNG dans le dossier MM_PREVIEW_OUT ; ignoré sinon.
@MainActor
final class FixedChargeLinkPreviewExportTests: XCTestCase {
    func testExport() throws {
        guard let out = ProcessInfo.processInfo.environment["MM_PREVIEW_OUT"] else { throw XCTSkip("MM_PREVIEW_OUT non défini") }
        let container = try ModelContainer(for: Schema(SchemaModels.all), configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        let ctx = container.mainContext
        let factures = Account(name: "Factures fictives", kind: .checking, order: 0); ctx.insert(factures)
        let other = Account(name: "Courant fictif", kind: .checking, order: 1); ctx.insert(other)
        let water = FixedCharge(name: "Eau fictive", kind: .monthly); ctx.insert(water); water.amountCents = 3_000
        let t = MacMoney.Transaction(account: other, date: Day.make(2026, 11, 12), payee: "Régie des eaux fictive"); ctx.insert(t)
        t.setSplits([(-3_000, nil, "")])
        try ctx.save()
        _ = try FixedChargeSource.setup(year: 2026, context: ctx, create: true)
        try FixedChargeSource.setLink(water, year: 2026, month: 11, transactionUID: t.uid, context: ctx)
        let r = try FixedChargeSource.compute(year: 2026, context: ctx, today: Day.make(2026, 12, 15))
        let cell = r.grid[.init(charge: water.uid.uuidString, month: 11)]
        let view = FixedChargeCellEditor(charge: water, year: 2026, month: 11, cell: cell, movement: cell?.movementID.flatMap { r.movements[$0] })
            .environment(\.theme, ResolvedTheme.make(.ledger, dark: false)).modelContainer(container)
        let size = CGSize(width: 440, height: 260)
        let window = NSWindow(contentRect: NSRect(origin: .zero, size: size), styleMask: [.borderless], backing: .buffered, defer: false)
        let host = NSHostingView(rootView: view.frame(width: size.width, height: size.height, alignment: .top)
            .background(ResolvedTheme.make(.ledger, dark: false).palette.paper.color))
        window.contentView = host
        window.orderFront(nil)
        host.layoutSubtreeIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(1.0))
        let rep = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds))
        host.cacheDisplay(in: host.bounds, to: rep)
        window.orderOut(nil)
        try XCTUnwrap(rep.representation(using: .png, properties: [:]))
            .write(to: URL(fileURLWithPath: out).appendingPathComponent("charge-reliee.png"))
    }
}
