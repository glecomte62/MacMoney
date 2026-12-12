import AppKit
import Foundation

/// Icône d'un compte : symbole SF ou image (logo), réduite à une vignette carrée.
enum AccountIcon {
    /// Côté de la vignette enregistrée (assez pour un affichage net en 2x).
    static let pixels = 128

    /// Symboles proposés en premier pour un compte.
    static let accountSymbols = [
        "building.columns.fill", "banknote.fill", "creditcard.fill", "wallet.bifold.fill", "dollarsign.circle.fill",
        "eurosign.circle.fill", "chart.line.uptrend.xyaxis", "house.fill", "car.fill", "briefcase.fill",
        "graduationcap.fill", "heart.fill", "gift.fill", "airplane", "cart.fill", "folder.fill",
    ]

    /// Symboles du compte puis catalogue des catégories (recherche en français), sans doublon.
    static func symbolChoices(search: String) -> [String] {
        let query = search.trimmingCharacters(in: .whitespaces)
        let bankTerms = ["banque", "compte", "argent", "carte", "epargne", "épargne", "portefeuille"]
        let own = query.isEmpty || bankTerms.contains(where: { CategoryPath.key($0).contains(CategoryPath.key(query)) })
            ? accountSymbols : []
        var seen = Set<String>()
        return (own + SymbolCatalog.search(query)).filter { seen.insert($0).inserted }
    }

    /// Image lue (PNG, JPEG, ICO, HEIC, PDF…) → PNG carré `pixels` × `pixels`, centrée, fond transparent ; nil si illisible.
    static func thumbnail(from data: Data) -> Data? {
        guard !data.isEmpty, let image = NSImage(data: data), image.isValid else { return nil }
        // Plus grande représentation disponible (une icône .ico en contient plusieurs).
        let best = image.representations.max { $0.pixelsWide * $0.pixelsHigh < $1.pixelsWide * $1.pixelsHigh }
        // Images vectorielles (PDF, SVG) : pas de pixels, on prend la taille en points.
        let w = (best?.pixelsWide ?? 0) > 0 ? CGFloat(best!.pixelsWide) : image.size.width
        let h = (best?.pixelsHigh ?? 0) > 0 ? CGFloat(best!.pixelsHigh) : image.size.height
        guard w > 0, h > 0 else { return nil }
        let side = CGFloat(pixels)
        guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels, bitsPerSample: 8,
                                         samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                                         bytesPerRow: 0, bitsPerPixel: 0) else { return nil }
        let scale = min(side / w, side / h)
        let target = NSRect(x: (side - w * scale) / 2, y: (side - h * scale) / 2, width: w * scale, height: h * scale)
        NSGraphicsContext.saveGraphicsState()
        defer { NSGraphicsContext.restoreGraphicsState() }
        guard let ctx = NSGraphicsContext(bitmapImageRep: rep) else { return nil }
        NSGraphicsContext.current = ctx
        ctx.imageInterpolation = .high
        NSColor.clear.setFill()
        NSRect(x: 0, y: 0, width: side, height: side).fill()
        image.draw(in: target, from: .zero, operation: .sourceOver, fraction: 1)
        ctx.flushGraphics()
        return rep.representation(using: .png, properties: [:])
    }
}
