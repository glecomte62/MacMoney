import SwiftUI
import XCTest
@testable import MacMoney

@MainActor
final class ThemedComponentsTests: XCTestCase {
    static func render(_ view: some View, size: CGSize = CGSize(width: 700, height: 320)) -> NSBitmapImageRep? {
        let host = NSHostingView(rootView: view.frame(width: size.width, height: size.height))
        host.frame = NSRect(origin: .zero, size: size)
        host.layoutSubtreeIfNeeded()
        guard let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds) else { return nil }
        host.cacheDisplay(in: host.bounds, to: rep)
        return rep
    }

    static var allThemes: [ResolvedTheme] {
        ThemeID.allCases.flatMap { id in [false, true].map { ResolvedTheme.make(id, dark: $0) } }
    }

    func testComponentsRenderInEveryTheme() {
        for theme in Self.allThemes {
            let view = VStack(spacing: 0) {
                HStack {
                    Button("Annuler") {}.buttonStyle(ThemedButtonStyle())
                    Button("Enregistrer") {}.buttonStyle(ThemedButtonStyle(prominent: true))
                    ThemedField(placeholder: "Bénéficiaire", text: .constant("Fictif"))
                }
                .padding(8).frame(maxWidth: .infinity).themedSurface(.inspector)
                Text("Registre").frame(maxWidth: .infinity, maxHeight: .infinity).background(PaperBackground())
                ThemedStatusBar(cells: ["Pointé : 1,00 €", "Solde : 2,00 €"])
            }
            .environment(\.theme, theme)
            XCTAssertNotNil(Self.render(view), "\(theme.id) \(theme.palette == theme.id.palette(dark: true) ? "sombre" : "clair")")
        }
    }

    func testPaperColorIsDrawn() throws {
        let theme = ResolvedTheme.make(.ledger, dark: false)
        let rep = try XCTUnwrap(Self.render(PaperBackground().environment(\.theme, theme), size: CGSize(width: 80, height: 40)))
        let c = try XCTUnwrap(rep.colorAt(x: 60, y: 20)?.usingColorSpace(.sRGB))
        XCTAssertEqual(c.redComponent, 0xFF / 255.0, accuracy: 0.03)
        XCTAssertEqual(c.blueComponent, 0xF6 / 255.0, accuracy: 0.03)
    }
}
