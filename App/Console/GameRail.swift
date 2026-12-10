import SwiftUI
import UnboundCore

/// The row of covers at the top of Home. The focused cover grows and gets a white ring;
/// the row slides so focus sits in the second slot as soon as there's something before it.
struct GameRail: View {
    @Environment(ConsoleModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    static let tile = CGSize(width: 96, height: 144)
    static let focusedTile = CGSize(width: 128, height: 192)
    static let spacing: CGFloat = 12
    static let leading: CGFloat = 26

    var body: some View {
        let nav = model.navigator
        let index = focusedIndex(nav)
        let inRail = if case .rail = nav.homeFocus { true } else { false }
        let step = Self.tile.width + Self.spacing
        let shift = CGFloat(max(0, index - 1)) * step

        ZStack(alignment: .topLeading) {
            HStack(alignment: .top, spacing: Self.spacing) {
                ForEach(Array(nav.rail.enumerated()), id: \.offset) { i, entry in
                    tile(entry, index: i, focused: inRail && i == index)
                }
            }
            .offset(x: Self.leading - shift)
            .animation(reduceMotion ? nil : .timingCurve(0.2, 0.8, 0.2, 1, duration: 0.25), value: shift)

            if inRail {
                label(for: nav.rail[safe: index])
                    .offset(x: Self.leading + CGFloat(index) * step - shift + Self.focusedTile.width + 14, y: 156)
                    .animation(reduceMotion ? nil : .timingCurve(0.2, 0.8, 0.2, 1, duration: 0.25), value: index)
            }

            if nav.steamInstalled, model.items.isEmpty {
                Text("Instala juegos en Steam y aparecerán aquí")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(Color.consoleSoft)
                    .offset(x: Self.leading, y: Self.focusedTile.height + 16)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .frame(height: 210, alignment: .top)
    }

    private func focusedIndex(_ nav: ConsoleNavigator) -> Int {
        if case .rail(let i) = nav.homeFocus { return i }
        guard let id = nav.focusedItemID else { return 0 }
        return nav.rail.firstIndex(of: .game(id)) ?? 0
    }

    // MARK: - Tiles

    @ViewBuilder
    private func tile(_ entry: RailEntry, index: Int, focused: Bool) -> some View {
        let size = focused ? Self.focusedTile : Self.tile
        Group {
            switch entry {
            case .game(let id):
                if let item = model.item(id) {
                    GameCover(item: item)
                }
            case .steam:
                SteamCard(installed: model.navigator.steamInstalled)
            }
        }
        .frame(width: size.width, height: size.height)
        .coverStyle(focused: focused)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.18), value: focused)
        .contentShape(Rectangle())
        .gesture(TapGesture(count: 2).onEnded {
            model.focusHome(.rail(index))
            model.handle(.confirm)
        })
        .simultaneousGesture(TapGesture().onEnded { model.focusHome(.rail(index)) })
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
        .accessibilityAddTraits(focused ? .isSelected : [])
    }

    @ViewBuilder
    private func label(for entry: RailEntry?) -> some View {
        switch entry {
        case .game(let id)?:
            if let item = model.item(id) {
                HStack(spacing: 8) {
                    Text(verbatim: "STEAM")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(Color.consoleMute)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 1)
                        .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(Color.consoleLine, lineWidth: 0.5))
                    Text(item.name)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(Color.consoleInk)
                        .lineLimit(1)
                }
                .fixedSize()
            }
        case .steam? where model.navigator.steamInstalled:
            Text("Instalar o comprar juegos")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(Color.consoleInk)
                .fixedSize()
        default:
            EmptyView()
        }
    }
}

/// A vertical cover, or one made from the name over the background's colour when Steam has none.
struct GameCover: View {
    let item: LibraryItem

    var body: some View {
        ArtworkImage(kind: .capsule, item: item) {
            PaletteGradient(item: item, source: .hero) { color in
                LinearGradient(colors: [color, color.darkened(0.6)], startPoint: .topLeading, endPoint: .bottomTrailing)
            }
            .overlay(alignment: .bottomLeading) {
                Text(item.name)
                    .font(.system(size: 15, weight: .heavy))
                    .foregroundStyle(Color.consoleInk)
                    .lineLimit(4)
                    .padding(10)
            }
        }
        .overlay(alignment: .topLeading) {
            if item.hasAntiCheat {
                Text("Antitrampas")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(Color(red: 42 / 255, green: 29 / 255, blue: 0))
                    .padding(.horizontal, 5)
                    .padding(.vertical, 1)
                    .background(Color.consoleWarning, in: RoundedRectangle(cornerRadius: 4))
                    .padding(7)
            }
        }
        .accessibilityLabel(item.name)
    }
}

struct SteamCard: View {
    let installed: Bool

    var body: some View {
        VStack(spacing: 8) {
            Image(installed ? .iconStore : .iconDownload)
                .resizable()
                .frame(width: 30, height: 30)
            Text(installed ? "Abrir\nSteam" : "Instalar\nSteam")
                .font(.system(size: 12, weight: .semibold))
                .multilineTextAlignment(.center)
        }
        .foregroundStyle(Color.consoleSoft)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(red: 32 / 255, green: 35 / 255, blue: 42 / 255))
    }
}

extension View {
    /// The rounded cover with its 0.5 pt edge, a crisp shadow, and the white ring when focused.
    func coverStyle(focused: Bool) -> some View {
        clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(.white.opacity(0.16), lineWidth: 0.5)
            }
            .overlay {
                if focused {
                    RoundedRectangle(cornerRadius: 13, style: .continuous)
                        .strokeBorder(Color.consoleInk, lineWidth: 3)
                        .padding(-3)
                }
            }
            .shadow(color: .black.opacity(focused ? 0.55 : 0.4), radius: focused ? 14 : 8, y: focused ? 10 : 6)
    }
}

extension Array {
    subscript(safe index: Int) -> Element? {
        indices.contains(index) ? self[index] : nil
    }
}
