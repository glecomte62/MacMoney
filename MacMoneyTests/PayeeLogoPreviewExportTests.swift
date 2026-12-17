import AppKit
import SwiftData
import SwiftUI
import XCTest
@testable import MacMoney

/// Aperçu (données fictives) du registre avec logos de bénéficiaires, écrit en PNG dans MM_PREVIEW_OUT ; ignoré sinon.
@MainActor
final class PayeeLogoPreviewExportTests: XCTestCase {
    static func badge(_ color: NSColor, _ letter: String) -> Data {
        let image = NSImage(size: NSSize(width: 64, height: 64))
        image.lockFocus()
        color.setFill(); NSBezierPath(roundedRect: NSRect(x: 0, y: 0, width: 64, height: 64), xRadius: 12, yRadius: 12).fill()
        (letter as NSString).draw(at: NSPoint(x: 18, y: 10), withAttributes: [.font: NSFont.boldSystemFont(ofSize: 40), .foregroundColor: NSColor.white])
        image.unlockFocus()
        return NSBitmapImageRep(data: image.tiffRepresentation!)!.representation(using: .png, properties: [:])!
    }

    func testExport() throws {
        guard let out = ProcessInfo.processInfo.environment["MM_PREVIEW_OUT"] else { throw XCTSkip("MM_PREVIEW_OUT non défini") }
        let container = try ModelContainer(for: Schema(SchemaModels.all), configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        let ctx = container.mainContext
        let a = Account(name: "Courant fictif", kind: .checking, order: 0); ctx.insert(a)
        let food = MacMoney.Category(name: "Courses fictives"); ctx.insert(food)
        for (d, payee, cents) in [(17, "SUPERMARCHE FICTIF VILLE", -7_142), (17, "Personne Fictive", -900), (16, "Cafe Fictif", -70),
                                  (16, "TRAIN FICTIF Parking", -640), (15, "SUPERMARCHE FICTIF GARE", -1_960)] {
            let t = MacMoney.Transaction(account: a, date: Day.make(2026, 12, d), payee: payee); ctx.insert(t)
            t.setSplits([(cents, food, "")])
        }
        try ctx.save()
        let logos = PayeeLogos(fetcher: nil)
        logos.attach(container)
        try logos.setManual(pattern: "supermarche", domain: "", imageData: Self.badge(.systemRed, "S"), symbolName: nil, disabled: false)
        try logos.setManual(pattern: "train", domain: "", imageData: Self.badge(.systemBlue, "T"), symbolName: nil, disabled: false)
        try logos.setManual(pattern: "cafe", domain: "", imageData: nil, symbolName: "cup.and.saucer.fill", disabled: false)
        let model = RegisterModel()
        model.reload(account: a, context: ctx)
        let rows = model.rows
        let prefs = AppPreferences(defaults: UserDefaults(suiteName: "mm-preview-\(UUID().uuidString)")!)
        for (name, dark) in [("logos-clair", false), ("logos-sombre", true)] {
            let size = CGSize(width: 900, height: 260)
            let root = RegisterTable(rows: rows, selection: .constant(nil), sortOrder: .constant([KeyPathComparator(\RegisterRowData.order)]),
                                     customization: .constant(TableColumnCustomization()), onToggleCleared: { _ in }, onDelete: { _ in })
                .environment(logos).environment(prefs).environment(DataCache(observe: false))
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
