import SwiftUI
import XCTest
@testable import MacMoney

/// Planche des thèmes (clair et sombre) en PNG dans MM_PREVIEW_OUT ; ignoré sinon.
@MainActor
final class ThemeGalleryPreviewExportTests: XCTestCase {
    func testExport() throws {
        guard let out = ProcessInfo.processInfo.environment["MM_PREVIEW_OUT"] else { throw XCTSkip("MM_PREVIEW_OUT non défini") }
        for dark in [false, true] {
            let view = VStack(alignment: .leading, spacing: 12) {
                Text(dark ? "Thèmes — mode sombre" : "Thèmes — mode clair").font(.system(size: 18, weight: .semibold))
                ThemeGallery(selection: .constant(.ledger), dark: dark, columns: 5)
            }
            .padding(20)
            .frame(width: 900, height: 860, alignment: .topLeading)
            .background(dark ? Color(white: 0.16) : Color.white)
            .environment(\.colorScheme, dark ? .dark : .light)
            let renderer = ImageRenderer(content: view)
            renderer.scale = 2
            let image = try XCTUnwrap(renderer.nsImage)
            let rep = try XCTUnwrap(NSBitmapImageRep(data: try XCTUnwrap(image.tiffRepresentation)))
            try XCTUnwrap(rep.representation(using: .png, properties: [:]))
                .write(to: URL(fileURLWithPath: out).appendingPathComponent(dark ? "themes-sombre.png" : "themes-clair.png"))
        }
    }
}
