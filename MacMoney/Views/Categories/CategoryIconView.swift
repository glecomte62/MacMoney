import SwiftUI

/// Icône d'une catégorie, dans sa couleur (sinon couleur secondaire du thème).
struct CategoryIconView: View {
    var symbol: String
    var colorHex: UInt32?
    var size: CGFloat = 12
    @Environment(\.theme) private var theme

    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: size, weight: .semibold))
            .foregroundStyle((colorHex ?? theme.palette.registerSecondaryText).color)
            .frame(width: size + 6, height: size + 4)
    }
}

extension CategoryIconView {
    init(category: Category, size: CGFloat = 12) {
        self.init(symbol: category.displaySymbol, colorHex: category.displayColorHex, size: size)
    }
}
