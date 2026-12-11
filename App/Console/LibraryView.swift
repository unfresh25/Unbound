import SwiftUI
import UnboundCore

/// The Library screen: every installed game as a vertical cover: favourites first, then A–Z.
/// The background is the focused game's art, darker than on Home so the grid reads well.
struct LibraryView: View {
    @Environment(ConsoleModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    static let tile = CGSize(width: 150, height: 225)
    static let spacing: CGFloat = 24
    static let gutter: CGFloat = 52

    var body: some View {
        let nav = model.navigator
        ZStack(alignment: .topLeading) {
            BackdropView(item: model.focusedItem, dim: 0.85)

            ConsoleTopBar()

            Text("Biblioteca")
                .font(.system(size: 20, weight: .semibold))
                .foregroundStyle(Color.consoleInk)
                .padding(.top, 84)
                .padding(.leading, Self.gutter)
                .accessibilityAddTraits(.isHeader)

            if nav.library.isEmpty {
                Text(nav.steamInstalled ? "Instala juegos en Steam y aparecerán aquí" : "Steam no está instalado")
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(Color.consoleSoft)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                GeometryReader { geo in
                    let columns = Self.columns(for: geo.size.width)
                    ScrollViewReader { proxy in
                        ScrollView(.vertical) {
                            LazyVGrid(
                                columns: Array(repeating: GridItem(.fixed(Self.tile.width), spacing: Self.spacing), count: columns),
                                alignment: .leading,
                                spacing: Self.spacing
                            ) {
                                ForEach(Array(nav.library.enumerated()), id: \.element) { i, id in
                                    cell(id: id, index: i, focused: i == nav.libraryIndex && nav.page == nil)
                                }
                            }
                            .padding(.horizontal, Self.gutter)
                            .padding(.top, 132)
                            .padding(.bottom, 96)
                        }
                        .scrollIndicators(.never)
                        .onChange(of: nav.libraryIndex, initial: true) { _, index in
                            guard nav.library.indices.contains(index) else { return }
                            withAnimation(reduceMotion ? nil : .easeOut(duration: 0.2)) {
                                proxy.scrollTo(nav.library[index], anchor: .center)
                            }
                        }
                    }
                    .onChange(of: columns, initial: true) { _, columns in
                        model.setLibraryColumns(columns)
                    }
                }
            }
        }
    }

    static func columns(for width: CGFloat) -> Int {
        max(1, Int((width - 2 * gutter + spacing) / (tile.width + spacing)))
    }

    @ViewBuilder
    private func cell(id: String, index: Int, focused: Bool) -> some View {
        if let item = model.item(id) {
            GameCover(item: item)
                .frame(width: Self.tile.width, height: Self.tile.height)
                .coverStyle(focused: focused)
                .animation(reduceMotion ? nil : .easeOut(duration: 0.18), value: focused)
                .contentShape(Rectangle())
                .gesture(TapGesture(count: 2).onEnded {
                    model.focusLibrary(index)
                    model.handle(.confirm)
                })
                .simultaneousGesture(TapGesture().onEnded { model.focusLibrary(index) })
                .accessibilityAddTraits(.isButton)
                .accessibilityAddTraits(focused ? .isSelected : [])
                .id(id)
        }
    }
}
