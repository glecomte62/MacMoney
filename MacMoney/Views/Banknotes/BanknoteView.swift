import SwiftUI

/// Billet « Mac Money » (style Moderne), dessiné à 460 × 230 puis mis à l'échelle de `width`.
struct BanknoteView: View {
    var value: Int
    var width: CGFloat = 230
    @Environment(\.theme) private var theme

    var body: some View {
        let c = Banknotes.colors(value, dark: theme.isDark)
        let main = Color(hex: c.main)
        let ink = Color(hex: c.ink)
        let big = value >= 100
        ZStack(alignment: .topLeading) {
            Color(hex: c.pale)
            Path { p in
                p.move(to: CGPoint(x: 270, y: 0)); p.addLine(to: CGPoint(x: 460, y: 0))
                p.addLine(to: CGPoint(x: 460, y: 230)); p.addLine(to: CGPoint(x: 190, y: 230)); p.closeSubpath()
            }
            .fill(main)
            Circle().fill(.white.opacity(0.08)).frame(width: 180, height: 180).position(x: 400, y: 40)
            Circle().fill(.white.opacity(0.08)).frame(width: 112, height: 112).position(x: 400, y: 40)
            LinearGradient(colors: [Color(hex: 0xC9E8F2), Color(hex: 0xE9D5F2), Color(hex: 0xF6E6C4), Color(hex: 0xCDEBDD)],
                           startPoint: .top, endPoint: .bottom)
                .frame(width: 22, height: 230).offset(x: 208)
            Text("MAC MONEY").font(.system(size: 14, weight: .bold, design: .rounded)).tracking(3)
                .foregroundStyle(ink).offset(x: 28, y: 30)
            Text("\(value)").font(.system(size: big ? 92 : 128, weight: .bold, design: .rounded)).tracking(-4)
                .foregroundStyle(ink).offset(x: 20, y: big ? 58 : 34)
            Text("\(Banknotes.words(value)) UNITÉS").font(.system(size: 11, weight: .semibold)).tracking(1.5)
                .foregroundStyle(ink.opacity(0.8)).offset(x: 28, y: 192)
            RoundedRectangle(cornerRadius: 14).strokeBorder(.white, lineWidth: 2.5).frame(width: 66, height: 54).offset(x: 350, y: 124)
            Text("MM").font(.system(size: 24, weight: .bold, design: .rounded)).foregroundStyle(.white)
                .frame(width: 66, height: 54).offset(x: 350, y: 124)
            Text("\(value)").font(.system(size: 26, weight: .bold, design: .rounded)).foregroundStyle(.white)
                .frame(width: 120, alignment: .trailing).offset(x: 312, y: 20)
            Text(Banknotes.serial(value)).font(.system(size: 10, weight: .semibold)).tracking(2)
                .foregroundStyle(.white.opacity(0.85)).offset(x: 260, y: 194)
            VStack(alignment: .leading, spacing: 8) {
                Capsule().fill(.white.opacity(0.35)).frame(width: 70, height: 2)
                Capsule().fill(.white.opacity(0.35)).frame(width: 52, height: 2)
                Capsule().fill(.white.opacity(0.35)).frame(width: 62, height: 2)
            }
            .offset(x: 262, y: 92)
            tint
        }
        .frame(width: 460, height: 230)
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .scaleEffect(width / 460, anchor: .topLeading)
        .frame(width: width, height: width / 2, alignment: .topLeading)
        .accessibilityElement()
        .accessibilityLabel("Billet de \(value) unités Mac Money")
    }

    /// Livre coloré : papier ancien ; Aqua : reflet ; macOS : rien.
    @ViewBuilder private var tint: some View {
        switch theme.id.family {
        case .ledger: Color(hex: 0xC8A56A).opacity(theme.isDark ? 0.06 : 0.12).blendMode(.multiply)
        case .aqua:
            LinearGradient(colors: [.white.opacity(0.45), .white.opacity(0)], startPoint: .top, endPoint: .center)
        case .modern: Color.clear
        }
    }
}

/// Billet froissé et grisé : total négatif.
struct CrumpledBanknoteView: View {
    var width: CGFloat = 160
    @Environment(\.theme) private var theme

    var body: some View {
        VStack(spacing: 6) {
            BanknoteView(value: 10, width: width)
                .saturation(0.15)
                .overlay {
                    Path { p in
                        let w = width, h = width / 2
                        p.move(to: CGPoint(x: w * 0.30, y: 0)); p.addLine(to: CGPoint(x: w * 0.42, y: h * 0.45)); p.addLine(to: CGPoint(x: w * 0.35, y: h))
                        p.move(to: CGPoint(x: w * 0.68, y: 0)); p.addLine(to: CGPoint(x: w * 0.60, y: h * 0.55)); p.addLine(to: CGPoint(x: w * 0.72, y: h))
                        p.move(to: CGPoint(x: 0, y: h * 0.40)); p.addLine(to: CGPoint(x: w, y: h * 0.58))
                    }
                    .stroke(.black.opacity(0.18), lineWidth: 1.2)
                }
                // Déformation à plat (une perspective 3D sort de son cadre au rendu hors écran).
                .transformEffect(CGAffineTransform(a: 1, b: 0.05, c: -0.14, d: 0.92, tx: width * 0.07, ty: 0))
                .rotationEffect(.degrees(-6))
            Text("à découvert").font(theme.font(11)).foregroundStyle(theme.palette.debit.color)
        }
        .accessibilityElement()
        .accessibilityLabel("Billet froissé : total à découvert")
    }
}

/// Liasse de l'accueil : de 1 à 5 billets selon le palier ; palier 0 → billet froissé.
struct BanknoteStackView: View {
    var tier: Int
    var width: CGFloat = 160

    var body: some View {
        if tier <= 0 {
            CrumpledBanknoteView(width: width)
        } else {
            let values = Banknotes.stackValues(tier: tier)
            ZStack(alignment: .bottomLeading) {
                ForEach(Array(values.enumerated()), id: \.offset) { i, v in
                    BanknoteView(value: v, width: width)
                        .shadow(color: .black.opacity(0.18), radius: 2, y: 1)
                        .rotationEffect(.degrees(Double(i % 2 == 0 ? -1 : 1) * Double(i) * 2.5))
                        .offset(x: CGFloat(i) * 8, y: -CGFloat(i) * 5)
                }
            }
            .frame(width: width + 40, height: width / 2 + 30, alignment: .bottomLeading)
            .accessibilityElement()
            .accessibilityLabel("Liasse de \(values.count) billet\(values.count > 1 ? "s" : "")")
        }
    }
}
