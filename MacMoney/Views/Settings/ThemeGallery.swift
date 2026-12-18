import SwiftUI

/// Miniature d'une fenêtre Mac Money aux couleurs d'un thème : barre d'outils, barre latérale, registre, bouton.
struct ThemePreviewCard: View {
    var id: ThemeID
    var dark: Bool
    var width: CGFloat = 168

    var body: some View {
        let p = id.palette(dark: dark)
        let style = id.style
        let scale = width / 168
        let accent = p.accent
        VStack(spacing: 0) {
            // Barre d'outils
            HStack(spacing: 4) {
                ForEach(0..<4, id: \.self) { i in
                    RoundedRectangle(cornerRadius: 2.5)
                        .fill([p.prominentBottom, accent, p.credit, p.debit][i].color)
                        .frame(width: 9, height: 9)
                }
                Spacer()
                Capsule().fill((p.toolbarIsDark ? Color.white : Color.black).opacity(0.18)).frame(width: 34, height: 6)
            }
            .padding(.horizontal, 7)
            .frame(height: 20)
            .background(LinearGradient(colors: [p.toolbarTop.color, p.toolbarBottom.color], startPoint: .top, endPoint: .bottom))
            HStack(spacing: 0) {
                // Barre latérale
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(0..<5, id: \.self) { i in
                        HStack(spacing: 3) {
                            if i == 1 { Rectangle().fill(p.sidebarMark.color).frame(width: 2, height: 9) }
                            RoundedRectangle(cornerRadius: 1).fill((i == 1 ? p.sidebarSelectionText : p.sidebarText).color.opacity(0.85))
                                .frame(width: i == 1 ? 22 : 26, height: 3)
                            Spacer(minLength: 2)
                            RoundedRectangle(cornerRadius: 1).fill((i == 3 ? p.sidebarNegative : p.sidebarSecondaryText).color)
                                .frame(width: 10, height: 3)
                        }
                        .padding(.horizontal, 4).frame(height: 11)
                        .background(i == 1 ? p.sidebarSelection.color : .clear)
                    }
                    Spacer(minLength: 0)
                }
                .padding(.top, 5)
                .frame(width: 54)
                .background(LinearGradient(colors: [p.sidebarTop.color, p.sidebarBottom.color], startPoint: .top, endPoint: .bottom))
                // Registre
                VStack(spacing: 0) {
                    ForEach(0..<6, id: \.self) { i in
                        HStack(spacing: 4) {
                            RoundedRectangle(cornerRadius: 1).fill(p.registerSecondaryText.color).frame(width: 12, height: 3)
                            RoundedRectangle(cornerRadius: 1).fill(p.registerText.color).frame(width: 34 - CGFloat(i % 3) * 6, height: 3)
                            Spacer(minLength: 2)
                            RoundedRectangle(cornerRadius: 1).fill((i == 2 ? p.credit : p.debit).color).frame(width: 14, height: 3)
                        }
                        .padding(.leading, style.paperMargin ? 9 : 5).padding(.trailing, 5)
                        .frame(height: 11)
                        .background(i % 2 == 1 ? p.paperAlt.color : p.paper.color)
                        .overlay(alignment: .bottom) { Rectangle().fill(p.paperLine.color).frame(height: 0.5) }
                    }
                    Spacer(minLength: 0)
                    HStack {
                        RoundedRectangle(cornerRadius: min(style.cornerRadius, 5))
                            .fill(LinearGradient(colors: [p.buttonTop.color, p.buttonBottom.color], startPoint: .top, endPoint: .bottom))
                            .overlay(RoundedRectangle(cornerRadius: min(style.cornerRadius, 5)).strokeBorder(p.buttonBorder.color, lineWidth: 0.5))
                            .frame(width: 26, height: 10)
                        Spacer()
                        RoundedRectangle(cornerRadius: min(style.cornerRadius, 5))
                            .fill(LinearGradient(colors: [p.prominentTop.color, p.prominentBottom.color], startPoint: .top, endPoint: .bottom))
                            .frame(width: 30, height: 10)
                    }
                    .padding(5)
                    .background(LinearGradient(colors: [p.inspectorTop.color, p.inspectorBottom.color], startPoint: .top, endPoint: .bottom))
                }
                .background(p.paper.color)
                .overlay(alignment: .leading) {
                    if style.paperMargin { Rectangle().fill(p.paperMargin.color).frame(width: 1).padding(.leading, 6) }
                }
            }
            Rectangle().fill(p.statusBackground.color).frame(height: 6)
        }
        .frame(width: 168, height: 108)
        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 6, style: .continuous).strokeBorder(Color.black.opacity(0.15), lineWidth: 0.5))
        .scaleEffect(scale, anchor: .topLeading)
        .frame(width: width, height: 108 * scale, alignment: .topLeading)
    }
}

/// Galerie des thèmes (Réglages) : un clic choisit le thème ; aperçu clair et sombre côte à côte.
struct ThemeGallery: View {
    @Binding var selection: ThemeID
    var dark: Bool
    var columns = 3

    var body: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 14, alignment: .top), count: columns), spacing: 14) {
            ForEach(ThemeID.allCases) { id in
                Button { selection = id } label: { ThemeGalleryItem(id: id, dark: dark, selected: selection == id) }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Thème \(id.label)")
                    .accessibilityAddTraits(selection == id ? .isSelected : [])
            }
        }
    }
}

struct ThemeGalleryItem: View {
    var id: ThemeID
    var dark: Bool
    var selected: Bool
    var width: CGFloat = 150

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            ThemePreviewCard(id: id, dark: dark, width: width)
                .padding(3)
                .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(selected ? Color.accentColor : .clear, lineWidth: 2.5))
            HStack(spacing: 4) {
                Text(id.label).font(.system(size: 12, weight: selected ? .semibold : .regular))
                Text(id.family.label).font(.system(size: 9)).foregroundStyle(.secondary)
                    .padding(.horizontal, 4).padding(.vertical, 1)
                    .background(Capsule().fill(Color.secondary.opacity(0.15)))
            }
            Text(id.blurb).font(.system(size: 10)).foregroundStyle(.secondary).lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(width: width + 6, alignment: .leading)
    }
}
