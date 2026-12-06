import SwiftUI
import XCTest
@testable import Comptes95

@MainActor
final class Win95SmokeTests: XCTestCase {
    func render(_ view: some View, size: CGSize = CGSize(width: 600, height: 200)) -> NSBitmapImageRep? {
        let host = NSHostingView(rootView: view.frame(width: size.width, height: size.height))
        host.frame = NSRect(origin: .zero, size: size)
        host.layoutSubtreeIfNeeded()
        guard let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds) else { return nil }
        host.cacheDisplay(in: host.bounds, to: rep)
        return rep
    }

    func testComponentsRender() {
        let view = VStack(spacing: 0) {
            Win95Toolbar(items: [.init(id: "a", title: "Registre", symbol: "book.fill", enabled: true),
                                 .init(id: "b", title: "Budget", symbol: "chart.bar.fill", enabled: false)],
                         selection: .constant("a"))
            Win95Tabs(titles: ["Courant", "Épargne"], selection: .constant(0))
            Win95Panel(style: .sunken) { Text("Contenu").font(Win95.font) }
            Win95StatusBar(cells: ["Pointé : 1,00", "Solde : 2,00"])
            Button("OK") {}.buttonStyle(Win95ButtonStyle())
        }
        XCTAssertNotNil(render(view))
    }

    func testFaceColorIsClassicGray() {
        let c = NSColor(Win95.face).usingColorSpace(.sRGB)!
        XCTAssertEqual(c.redComponent, 192.0 / 255.0, accuracy: 0.01)
    }
}
