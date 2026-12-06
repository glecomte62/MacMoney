import SwiftUI

struct Win95Toolbar: View {
    struct Item: Identifiable {
        var id: String
        var title: String
        var symbol: String
        var enabled: Bool
    }

    var items: [Item]
    @Binding var selection: String

    var body: some View {
        HStack(spacing: 3) {
            ForEach(items) { item in
                Button { selection = item.id } label: {
                    VStack(spacing: 2) {
                        Image(systemName: item.symbol).font(.system(size: 18)).symbolRenderingMode(.multicolor)
                        Text(item.title).font(Win95.fontSmall)
                    }
                    .frame(width: 70, height: 42)
                    .foregroundStyle(item.enabled ? Color.black : Win95.shadow)
                    .background(selection == item.id ? Color(white: 0.83) : Win95.face)
                    .win95Bevel(selection == item.id ? .sunken : .raised)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(!item.enabled)
                .help(item.enabled ? item.title : "\(item.title) — bientôt")
                .accessibilityLabel(item.title)
            }
            Spacer()
        }
        .padding(4)
        .background(Win95.face)
        .overlay(alignment: .bottom) { Rectangle().fill(Win95.shadow).frame(height: 1) }
    }
}

struct Win95Tabs: View {
    var titles: [String]
    @Binding var selection: Int
    var overflow: [String] = []
    var onOverflow: (Int) -> Void = { _ in }

    var body: some View {
        HStack(alignment: .bottom, spacing: 2) {
            ForEach(Array(titles.enumerated()), id: \.offset) { i, title in
                Text(title)
                    .font(i == selection ? Win95.fontBold : Win95.font)
                    .padding(.horizontal, 10).padding(.vertical, 3)
                    .background(Win95.face)
                    .win95Bevel(.raised)
                    .offset(y: i == selection ? 1 : 3)
                    .onTapGesture { selection = i }
                    .accessibilityAddTraits(i == selection ? [.isButton, .isSelected] : .isButton)
            }
            if !overflow.isEmpty {
                Menu("▸ \(overflow.count) autres") {
                    ForEach(Array(overflow.enumerated()), id: \.offset) { i, name in Button(name) { onOverflow(i) } }
                }
                .menuStyle(.borderlessButton)
                .font(Win95.font)
                .fixedSize()
                .padding(.horizontal, 6)
            }
            Spacer()
        }
        .padding(.horizontal, 6).padding(.top, 4)
        .background(Win95.face)
    }
}

struct Win95StatusBar: View {
    var cells: [String]

    var body: some View {
        HStack(spacing: 4) {
            ForEach(Array(cells.enumerated()), id: \.offset) { _, text in
                Text(text).font(Win95.font).lineLimit(1)
                    .padding(.horizontal, 6).padding(.vertical, 2)
                    .win95Bevel(.sunken, width: 1)
            }
            Spacer()
        }
        .padding(4)
        .background(Win95.face)
    }
}
