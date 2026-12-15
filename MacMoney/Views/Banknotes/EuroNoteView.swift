import SwiftUI

/// Billet dessiné aux couleurs d'une coupure en euros (évocation, pas une reproduction des billets de la BCE) :
/// fond dégradé, valeur, symbole €, ondes et bande irisée. Dessiné à 460 × 230 puis mis à l'échelle de `width`.
struct EuroNoteView: View {
    var value: Int
    var width: CGFloat = 230

    static func color(_ value: Int) -> UInt32 {
        switch value {
        case 5: 0x7E8C86
        case 10: 0xC8463C
        case 20: 0x3B6FB6
        case 50: 0xE07B39
        case 100: 0x3E9A5B
        case 200: 0xC99A2E
        default: 0x7B5BA6
        }
    }

    var body: some View {
        let main = Self.color(value)
        let deep = Color(hex: Banknotes.mix(main, 0x000000, 0.25))
        let pale = Color(hex: Banknotes.mix(main, 0xFFFFFF, 0.78))
        ZStack(alignment: .topLeading) {
            LinearGradient(colors: [pale, Color(hex: Banknotes.mix(main, 0xFFFFFF, 0.55)), pale],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
            // Ondes fines sur toute la largeur.
            Canvas { ctx, size in
                for k in 0..<9 {
                    var p = Path()
                    let base = 30 + Double(k) * 22
                    p.move(to: CGPoint(x: 0, y: base))
                    for x in stride(from: 0.0, through: size.width, by: 6) {
                        p.addLine(to: CGPoint(x: x, y: base + sin(x / 38 + Double(k) * 0.7) * 9))
                    }
                    ctx.stroke(p, with: .color(deep.opacity(0.16)), lineWidth: 1)
                }
            }
            // Grand cercle de couleur à droite, comme un filigrane.
            Circle().fill(Color(hex: main).opacity(0.28)).frame(width: 200, height: 200).position(x: 360, y: 118)
            Circle().strokeBorder(.white.opacity(0.55), lineWidth: 2).frame(width: 150, height: 150).position(x: 360, y: 118)
            Text("€").font(.system(size: 96, weight: .bold, design: .serif)).foregroundStyle(.white.opacity(0.75))
                .frame(width: 150, height: 150).position(x: 360, y: 112)
            // Bande irisée.
            LinearGradient(colors: [Color(hex: 0xD9C27A), Color(hex: 0xBFE3EA), Color(hex: 0xE6C9EE), Color(hex: 0xD9C27A)],
                           startPoint: .top, endPoint: .bottom)
                .frame(width: 18, height: 230).offset(x: 236).opacity(0.85)
            Text("\(value)").font(.system(size: value >= 100 ? 84 : 104, weight: .heavy, design: .rounded))
                .foregroundStyle(deep).offset(x: 24, y: 22)
            Text("EURO").font(.system(size: 18, weight: .bold, design: .serif)).tracking(6)
                .foregroundStyle(deep.opacity(0.85)).offset(x: 28, y: 176)
            Text("\(value)").font(.system(size: 26, weight: .bold, design: .rounded)).foregroundStyle(deep.opacity(0.7))
                .frame(width: 80, alignment: .trailing).offset(x: 360, y: 186)
        }
        .frame(width: 460, height: 230)
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(deep.opacity(0.25), lineWidth: 2))
        .scaleEffect(width / 460, anchor: .topLeading)
        .frame(width: width, height: width / 2, alignment: .topLeading)
        .accessibilityHidden(true)
    }
}

/// Toile de fond de l'en-tête de l'Accueil : billets aux couleurs de l'euro éparpillés, estompés vers la gauche
/// pour garder les montants lisibles.
struct EuroNotesBackdrop: View {
    @Environment(\.theme) private var theme

    /// Valeur, position (fractions de la zone), rotation, largeur.
    private static let notes: [(Int, CGFloat, CGFloat, Double, CGFloat)] = [
        (500, 0.10, 0.80, -14, 230), (20, 0.30, 0.20, 9, 220), (50, 0.47, 0.78, -6, 250), (10, 0.62, 0.22, 12, 210),
        (100, 0.78, 0.70, -10, 250), (200, 0.93, 0.25, 7, 230), (5, 0.20, 0.45, 4, 190), (50, 0.86, 1.05, 15, 210),
    ]

    var body: some View {
        GeometryReader { geo in
            ZStack {
                ForEach(Array(Self.notes.enumerated()), id: \.offset) { _, n in
                    EuroNoteView(value: n.0, width: n.4)
                        .shadow(color: .black.opacity(0.25), radius: 3, y: 2)
                        .rotationEffect(.degrees(n.3))
                        .position(x: geo.size.width * n.1, y: geo.size.height * n.2)
                }
            }
            .opacity(theme.isDark ? 0.38 : 0.6)
            .saturation(theme.isDark ? 0.8 : 1)
        }
        .overlay {
            // Voile du papier, plus dense à gauche (titre) et en bas (tuiles).
            LinearGradient(colors: [theme.palette.paper.color.opacity(0.8), theme.palette.paper.color.opacity(0.15)],
                           startPoint: .leading, endPoint: .trailing)
        }
        .clipped()
        .allowsHitTesting(false)
    }
}

/// Badge « Taux d'endettement » de l'Accueil.
struct DebtRatioBadge: View {
    var result: DebtRatio.Result
    @Environment(\.theme) private var theme

    var body: some View {
        let p = theme.palette
        let percent = result.percent
        let tint: Color = switch percent.map(DebtRatio.level) {
        case .low: p.credit.color
        case .medium: Color(hex: 0xE08A1E)
        case .high: p.debit.color
        case nil: p.registerSecondaryText.color
        }
        HStack(spacing: 10) {
            ZStack {
                Circle().stroke(tint.opacity(0.22), lineWidth: 5)
                Circle().trim(from: 0, to: min(Double(percent ?? 0) / 100, 1))
                    .stroke(tint, style: StrokeStyle(lineWidth: 5, lineCap: .round)).rotationEffect(.degrees(-90))
                Image(systemName: "percent").font(.system(size: 11, weight: .bold)).foregroundStyle(tint)
            }
            .frame(width: 34, height: 34)
            VStack(alignment: .leading, spacing: 1) {
                Text("Taux d'endettement").font(theme.font(11, weight: .semibold)).foregroundStyle(p.registerSecondaryText.color)
                Text(percent.map { "\($0) %" } ?? "—").font(theme.font(22, weight: .bold)).monospacedDigit().foregroundStyle(tint)
                Text(detail).font(theme.font(10)).foregroundStyle(p.registerSecondaryText.color).lineLimit(1)
            }
        }
        .padding(.horizontal, 14).padding(.vertical, 8)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(p.paper.color.opacity(0.94)))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(tint.opacity(0.6), lineWidth: 1.5))
        .compositingGroup()
        .shadow(color: .black.opacity(theme.style.relief ? 0.15 : 0), radius: 3, y: 1)
        .help(help)
        .accessibilityElement(children: .combine)
    }

    private var period: String {
        guard let f = result.months.first, let l = result.months.last else { return "" }
        return f == l ? f.title : "\(f.title) – \(l.title)"
    }

    private var detail: String {
        "\(Money.format(result.paymentsCents, currency: true)) / \(Money.format(result.incomeCents, currency: true)) par mois"
    }

    private var help: String {
        "Mensualités des crédits (capital vers les comptes de prêt et catégories crédits, emprunts, prêts, intérêts) ÷ salaires et pensions, "
            + "en moyenne sur \(period), d'après les rapports. Repères : jusqu'à 33 % confortable, 33 à 40 % tendu, au-delà élevé."
    }
}
