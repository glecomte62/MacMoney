import AppKit
import SwiftUI

/// Couleurs « RRGGBB » (sRGB, sans transparence).
enum Hex {
    static func parse(_ text: String) -> UInt32? {
        var s = text.trimmingCharacters(in: .whitespaces)
        if s.hasPrefix("#") { s.removeFirst() }
        guard s.count == 6, s.allSatisfy(\.isHexDigit) else { return nil }
        return UInt32(s, radix: 16)
    }

    static func format(_ value: UInt32) -> String { String(format: "%06X", value & 0xFFFFFF) }

    static func from(_ color: Color) -> UInt32? {
        guard let c = NSColor(color).usingColorSpace(.sRGB) else { return nil }
        func byte(_ v: CGFloat) -> UInt32 { UInt32((min(max(v, 0), 1) * 255).rounded()) }
        return byte(c.redComponent) << 16 | byte(c.greenComponent) << 8 | byte(c.blueComponent)
    }
}

extension Color {
    init(hex: UInt32, opacity: Double = 1) {
        self.init(.sRGB, red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255, opacity: opacity)
    }
}

extension UInt32 {
    /// Couleur SwiftUI d'une valeur « 0xRRGGBB ».
    var color: Color { Color(hex: self) }
}

/// Couleurs proposées aux comptes ; un compte sans couleur choisie prend celle de son rang.
enum AccountPalette {
    static let defaults: [UInt32] = [
        0x2E86DE, 0xE67E22, 0x27AE60, 0x8E44AD, 0xC0392B, 0x16A085, 0xD4AC0D, 0x7F8C8D,
        0xE84393, 0x0984E3, 0x6C5CE7, 0x00B894,
    ]
}
