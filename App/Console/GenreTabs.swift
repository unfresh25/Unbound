import SwiftUI
import UnboundCore

/// A row of capsule tabs between the shoulder buttons that move through them. The chosen tab
/// wears a blue ring. When the row is wider than the space it has, it's cut at the right and
/// scrolls so the chosen tab stays in view.
struct GenreTabs: View {
    let titles: [Text]
    let selected: Int
    var onSelect: (Int) -> Void

    @Environment(ConsoleModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var ringSpace

    /// #4AA3FF, the ring on the chosen tab.
    static let ring = Color(red: 74 / 255, green: 163 / 255, blue: 255 / 255)

    var body: some View {
        HStack(spacing: 6) {
            ButtonGlyphView(glyph: model.input.glyph(for: .previousSection))
            ViewThatFits(in: .horizontal) {
                row
                ScrollViewReader { proxy in
                    ScrollView(.horizontal) {
                        row
                    }
                    .scrollIndicators(.never)
                    .onChange(of: selected, initial: true) { _, index in
                        withAnimation(reduceMotion ? nil : .timingCurve(0.23, 1, 0.32, 1, duration: 0.2)) {
                            proxy.scrollTo(index)
                        }
                    }
                }
            }
            ButtonGlyphView(glyph: model.input.glyph(for: .nextSection))
        }
    }

    private var row: some View {
        HStack(spacing: 6) {
            ForEach(titles.indices, id: \.self) { index in
                tab(index)
            }
        }
        // One ring, sliding to the chosen tab.
        .animation(reduceMotion ? nil : .console(0.3), value: selected)
    }

    private func tab(_ index: Int) -> some View {
        let isSelected = index == selected
        return titles[index]
            .textCase(.uppercase)
            .font(.system(size: 12, weight: .bold))
            .tracking(0.72)
            .lineLimit(1)
            .foregroundStyle(isSelected ? Color.consoleInk : Color.consoleSoft)
            .padding(.horizontal, 12)
            .padding(.vertical, 4)
            .overlay {
                if isSelected {
                    Capsule().strokeBorder(Self.ring, lineWidth: 1.5)
                        .matchedGeometryEffect(id: "ring", in: ringSpace)
                }
            }
            .contentShape(Capsule())
            .onTapGesture {
                if !isSelected { onSelect(index) }
            }
            .id(index)
            .accessibilityAddTraits(.isButton)
            .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

/// Home's genre tabs: "Todos" first, then the installed games' genres.
struct HomeGenreTabs: View {
    @Environment(ConsoleModel.self) private var model

    var body: some View {
        let nav = model.navigator
        GenreTabs(
            titles: nav.tabs.map { tab in tab.genre.map { Text(verbatim: $0.name) } ?? Text("Todos") },
            selected: nav.tabIndex,
            onSelect: model.selectTab
        )
    }
}
