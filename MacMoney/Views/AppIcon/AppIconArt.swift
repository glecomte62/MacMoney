import AppKit
import SwiftUI

/// Icône « Registre et trésor », dessinée sur 1024 × 1024 : registre relié cuir, billet glissé dedans,
/// pile de pièces d'or. `simplified` (16 et 32 px) : sans filets ni lettres, formes plus franches.
struct AppIconArt: View {
    var simplified = false

    var body: some View {
        ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: 185, style: .continuous)
                .fill(LinearGradient(colors: [Color(hex: 0xFFF4DC), Color(hex: 0xEBCB92)], startPoint: .top, endPoint: .bottom))
                .frame(width: 824, height: 824).offset(x: 100, y: 100)
            ZStack(alignment: .topLeading) {
                note
                book
                coins
            }
            .compositingGroup()
            .shadow(color: Color(hex: 0x3B1E0E).opacity(0.35), radius: simplified ? 8 : 16, y: simplified ? 8 : 14)
        }
        .frame(width: 1024, height: 1024, alignment: .topLeading)
    }

    private var note: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 14).fill(Color(hex: 0x3F6B4E))
            if !simplified {
                RoundedRectangle(cornerRadius: 8).strokeBorder(Color(hex: 0xCFE3D3), lineWidth: 5).padding(16)
                Circle().strokeBorder(Color(hex: 0xCFE3D3), lineWidth: 6).frame(width: 88, height: 88).offset(x: -75, y: -30)
                Text("50").font(.system(size: 96, weight: .bold, design: .serif)).foregroundStyle(Color(hex: 0xE6F1E8)).offset(x: 95, y: -26)
            }
        }
        .frame(width: 330, height: simplified ? 220 : 200)
        .rotationEffect(.degrees(-9))
        .offset(x: 380, y: simplified ? 140 : 140)
    }

    private var book: some View {
        ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: 40)
                .fill(LinearGradient(colors: [Color(hex: 0x9A3B26), Color(hex: 0x5E2014)], startPoint: .topLeading, endPoint: .bottomTrailing))
                .frame(width: 540, height: 560)
            RoundedRectangle(cornerRadius: 30).fill(Color(hex: 0x4A160D)).frame(width: 76, height: 560)
            RoundedRectangle(cornerRadius: 6).fill(Color(hex: 0xF6E8C8)).frame(width: 22, height: 500).offset(x: 540, y: 30)
            if simplified {
                RoundedRectangle(cornerRadius: 18).strokeBorder(Color(hex: 0xE8C064), lineWidth: 26)
                    .frame(width: 300, height: 140).offset(x: 142, y: 150)
            } else {
                Rectangle().fill(Color(hex: 0xE8C064)).frame(width: 420, height: 8).offset(x: 102, y: 26)
                Rectangle().fill(Color(hex: 0xE8C064)).frame(width: 420, height: 8).offset(x: 102, y: 526)
                RoundedRectangle(cornerRadius: 16).strokeBorder(Color(hex: 0xE8C064), lineWidth: 10)
                    .frame(width: 300, height: 130).offset(x: 142, y: 150)
                Text("MM").font(.system(size: 96, weight: .bold, design: .serif)).foregroundStyle(Color(hex: 0xE8C064))
                    .frame(width: 300, height: 130).offset(x: 142, y: 150)
            }
        }
        .offset(x: 228, y: 270)
    }

    private var coins: some View {
        let gold = LinearGradient(colors: [Color(hex: 0xFFE9A0), Color(hex: 0xD59A28)], startPoint: .topLeading, endPoint: .bottomTrailing)
        let faces: [CGFloat] = simplified ? [811, 760] : [811, 773, 735]
        return ZStack(alignment: .topLeading) {
            Ellipse().fill(Color(hex: 0xA26A14)).frame(width: 280, height: 88).offset(x: 550, y: 801)
            ForEach(Array(faces.enumerated()), id: \.offset) { i, y in
                let below: CGFloat = i == 0 ? 845 : faces[i - 1]
                Rectangle().fill(Color(hex: 0x9A6312)).frame(width: 280, height: below - y).offset(x: 550, y: y)
                // Tranche : liseré sombre en bas de chaque pièce, pour bien les séparer.
                Ellipse().stroke(Color(hex: 0x6E430A), lineWidth: simplified ? 10 : 5).frame(width: 280, height: 88).offset(x: 550, y: below - 44)
                Ellipse().fill(gold).frame(width: 280, height: 88).offset(x: 550, y: y - 44)
                Ellipse().strokeBorder(Color(hex: 0xF9DC7C), lineWidth: simplified ? 8 : 4).frame(width: 280, height: 88).offset(x: 550, y: y - 44)
            }
            if !simplified {
                Ellipse().strokeBorder(Color(hex: 0xF9DC7C), lineWidth: 4).frame(width: 280, height: 88).offset(x: 550, y: 691)
                Ellipse().strokeBorder(Color(hex: 0xB7801C), lineWidth: 6).frame(width: 192, height: 56).offset(x: 594, y: 707)
            }
        }
    }
}

@MainActor
enum AppIconExport {
    struct Slot { var pixels: Int; var file: String; var points: String; var scale: String }

    /// Jeu d'icônes macOS (16 à 512 points, 1x et 2x).
    static let slots: [Slot] = [
        .init(pixels: 16, file: "icon_16x16.png", points: "16x16", scale: "1x"),
        .init(pixels: 32, file: "icon_16x16@2x.png", points: "16x16", scale: "2x"),
        .init(pixels: 32, file: "icon_32x32.png", points: "32x32", scale: "1x"),
        .init(pixels: 64, file: "icon_32x32@2x.png", points: "32x32", scale: "2x"),
        .init(pixels: 128, file: "icon_128x128.png", points: "128x128", scale: "1x"),
        .init(pixels: 256, file: "icon_128x128@2x.png", points: "128x128", scale: "2x"),
        .init(pixels: 256, file: "icon_256x256.png", points: "256x256", scale: "1x"),
        .init(pixels: 512, file: "icon_256x256@2x.png", points: "256x256", scale: "2x"),
        .init(pixels: 512, file: "icon_512x512.png", points: "512x512", scale: "1x"),
        .init(pixels: 1024, file: "icon_512x512@2x.png", points: "512x512", scale: "2x"),
    ]

    static func png(size: Int) -> Data? {
        let s = CGFloat(size)
        let art = AppIconArt(simplified: size <= 32)
            .scaleEffect(s / 1024, anchor: .topLeading)
            .frame(width: s, height: s, alignment: .topLeading)
        let renderer = ImageRenderer(content: art)
        renderer.scale = 1
        renderer.proposedSize = ProposedViewSize(width: s, height: s)
        guard let cg = renderer.cgImage else { return nil }
        return NSBitmapImageRep(cgImage: cg).representation(using: .png, properties: [:])
    }

    static func write(to folder: URL) throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        for slot in slots {
            guard let data = png(size: slot.pixels) else { throw CocoaError(.fileWriteUnknown) }
            try data.write(to: folder.appendingPathComponent(slot.file), options: .atomic)
        }
        let images = slots.map { ["filename": $0.file, "idiom": "mac", "scale": $0.scale, "size": $0.points] }
        let json: [String: Any] = ["images": images, "info": ["author": "xcode", "version": 1]]
        let data = try JSONSerialization.data(withJSONObject: json, options: [.prettyPrinted, .sortedKeys])
        try data.write(to: folder.appendingPathComponent("Contents.json"), options: .atomic)
    }
}
