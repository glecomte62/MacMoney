import SwiftUI

enum Win95 {
    static let face = Color(red: 192 / 255, green: 192 / 255, blue: 192 / 255)
    static let light = Color.white
    static let shadow = Color(red: 128 / 255, green: 128 / 255, blue: 128 / 255)
    static let darkShadow = Color(red: 64 / 255, green: 64 / 255, blue: 64 / 255)
    static let navy = Color(red: 0, green: 0, blue: 128 / 255)
    static let ledgerAlt = Color(red: 232 / 255, green: 244 / 255, blue: 232 / 255)
    static let debit = Color(red: 160 / 255, green: 0, blue: 0)
    static let credit = Color(red: 0, green: 96 / 255, blue: 0)
    static let font = Font.custom("Tahoma", size: 11)
    static let fontBold = Font.custom("Tahoma", size: 11).bold()
    static let fontSmall = Font.custom("Tahoma", size: 10)
}

enum BevelStyle { case raised, sunken }

/// Relief Windows 95 : deux traits clairs en haut/gauche et sombres en bas/droite (inversés si creusé).
struct Bevel: ViewModifier {
    var style: BevelStyle
    var width: CGFloat = 2

    func body(content: Content) -> some View {
        content.overlay(
            GeometryReader { g in
                let i = width / 2
                let w = g.size.width - i, h = g.size.height - i
                let topLeft = style == .raised ? Win95.light : Win95.shadow
                let bottomRight = style == .raised ? Win95.darkShadow : Win95.light
                Path { p in
                    p.move(to: CGPoint(x: i, y: h)); p.addLine(to: CGPoint(x: i, y: i)); p.addLine(to: CGPoint(x: w, y: i))
                }.stroke(topLeft, lineWidth: width)
                Path { p in
                    p.move(to: CGPoint(x: w, y: i)); p.addLine(to: CGPoint(x: w, y: h)); p.addLine(to: CGPoint(x: i, y: h))
                }.stroke(bottomRight, lineWidth: width)
            }
            .allowsHitTesting(false)
        )
    }
}

extension View {
    func win95Bevel(_ style: BevelStyle = .raised, width: CGFloat = 2) -> some View { modifier(Bevel(style: style, width: width)) }
}

struct Win95ButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(Win95.font)
            .foregroundStyle(isEnabled ? Color.black : Win95.shadow)
            .padding(.horizontal, 10).padding(.vertical, 3)
            .frame(minWidth: 70)
            .background(Win95.face)
            .win95Bevel(configuration.isPressed ? .sunken : .raised)
            .offset(x: configuration.isPressed ? 1 : 0, y: configuration.isPressed ? 1 : 0)
    }
}

struct Win95Panel<Content: View>: View {
    var style: BevelStyle = .raised
    @ViewBuilder var content: Content

    var body: some View {
        content
            .background(style == .sunken ? Color.white : Win95.face)
            .win95Bevel(style)
    }
}

/// Champ de saisie creusé.
struct Win95Field: View {
    var placeholder: String
    @Binding var text: String
    var alignment: TextAlignment = .leading

    var body: some View {
        TextField(placeholder, text: $text)
            .textFieldStyle(.plain)
            .font(Win95.font)
            .multilineTextAlignment(alignment)
            .padding(.horizontal, 3).padding(.vertical, 2)
            .background(Color.white)
            .win95Bevel(.sunken)
    }
}
