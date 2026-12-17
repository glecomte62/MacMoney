import SwiftUI

/// Petit logo arrondi d'un bénéficiaire (rien s'il n'en a pas, ou hors de l'application : tests, aperçus).
struct PayeeLogoView: View {
    var payees: [String]
    var size: CGFloat = 14
    @Environment(PayeeLogos.self) private var logos: PayeeLogos?

    var body: some View {
        switch logos?.logo(for: payees) {
        case .image(let image):
            Image(nsImage: image).resizable().interpolation(.high).scaledToFit()
                .frame(width: size, height: size)
                .clipShape(RoundedRectangle(cornerRadius: size * 0.22, style: .continuous))
                .accessibilityHidden(true)
        case .symbol(let name):
            Image(systemName: name).font(.system(size: size * 0.8)).frame(width: size, height: size)
                .accessibilityHidden(true)
        case nil:
            EmptyView()
        }
    }
}
