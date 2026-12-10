import AppKit
import SwiftUI
import UnboundCore

/// The row of covers at the bottom of Home, for the selected genre tab. The focused cover grows,
/// gets a white ring and the store and name under it; the row slides so focus sits second as
/// soon as there's a game before it, with that game peeking in from the left edge.
struct GameRail: View {
    @Environment(ConsoleModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var secondaryClicks = SecondaryClicks()

    static let tile = CGSize(width: 104, height: 156)
    static let focusedTile = CGSize(width: 132, height: 198)
    static let spacing: CGFloat = 14
    static let leading: CGFloat = 34
    static let cornerRadius: CGFloat = 6
    static let focusCurve = Animation.timingCurve(0.23, 1, 0.32, 1, duration: 0.2)

    var body: some View {
        let nav = model.navigator
        let games = nav.homeGames
        let index = nav.railIndex
        // The ring follows where the controller acts; behind a page or a dialog it steps aside.
        let ringed = nav.page == nil && nav.dialog == nil

        HStack(alignment: .bottom, spacing: Self.spacing) {
            ForEach(Array(games.enumerated()), id: \.element) { i, id in
                if let item = model.item(id) {
                    tile(item, index: i, focused: i == index, ringed: ringed)
                }
            }
        }
        .fixedSize()
        .offset(x: Self.leading - Self.shift(for: index))
        .animation(reduceMotion ? nil : Self.focusCurve, value: index)
        .onAppear { secondaryClicks.start(openPage) }
        .onDisappear { secondaryClicks.stop() }
    }

    /// How far the row slides left so the cover at `index` sits second, with 45 % of the one
    /// before it cut off by the window's edge.
    static func shift(for index: Int) -> CGFloat {
        guard index > 0 else { return 0 }
        return CGFloat(index - 1) * (tile.width + spacing) + tile.width * 0.55
    }

    // MARK: - Tiles

    private func tile(_ item: LibraryItem, index: Int, focused: Bool, ringed: Bool) -> some View {
        let size = focused ? Self.focusedTile : Self.tile
        return GameCover(item: item)
            .frame(width: size.width, height: size.height)
            .coverStyle(focused: focused && ringed, cornerRadius: Self.cornerRadius)
            .overlay(alignment: .bottomLeading) {
                ZStack(alignment: .topLeading) {
                    if focused {
                        StoreLabel(item: item)
                            .transition(.opacity)
                    }
                }
                .alignmentGuide(.bottom) { $0[.top] - 14 }
                .fadeOnlyWhenReducingMotion(value: focused)
            }
            .contentShape(Rectangle())
            .gesture(TapGesture(count: 2).onEnded {
                model.focusRail(index)
                model.handle(.confirm)
            })
            .simultaneousGesture(TapGesture().onEnded { model.focusRail(index) })
            .onHover { inside in
                if inside {
                    secondaryClicks.hovered = index
                } else if secondaryClicks.hovered == index {
                    secondaryClicks.hovered = nil
                }
            }
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isButton)
            .accessibilityAddTraits(focused ? .isSelected : [])
            .accessibilityAction(named: Text("Detalles")) { openPage(index) }
    }

    /// A secondary click does what Y does: focus the cover and open its page.
    private func openPage(_ index: Int) {
        let nav = model.navigator
        guard nav.page == nil, nav.dialog == nil else { return }
        model.focusRail(index)
        model.handle(.options)
    }
}

/// Under the focused cover: where the game comes from, and its name.
private struct StoreLabel: View {
    let item: LibraryItem

    var body: some View {
        HStack(spacing: 8) {
            Image(.storeSteam)
                .resizable()
                .frame(width: 16, height: 16)
                .foregroundStyle(.white.opacity(0.9))
                .accessibilityLabel(Text(verbatim: "Steam"))
            Text(item.name)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Color.consoleSoft)
                .lineLimit(1)
        }
        // A fixed width to truncate into: a long name stops before reaching the button hints.
        .frame(width: 480, alignment: .leading)
        .allowsHitTesting(false)
    }
}

/// Right clicks and control-clicks on a cover. SwiftUI's tap gestures don't tell them apart from
/// a plain click, so a local monitor catches them while the pointer is over a cover.
private final class SecondaryClicks {
    /// The cover under the pointer, if any.
    var hovered: Int?
    private var monitor: Any?

    func start(_ action: @escaping (Int) -> Void) {
        stop()
        monitor = NSEvent.addLocalMonitorForEvents(matching: [.rightMouseDown, .leftMouseDown]) { [weak self] event in
            let secondary = event.type == .rightMouseDown || event.modifierFlags.contains(.control)
            guard secondary, let index = self?.hovered else { return event }
            action(index)
            return nil
        }
    }

    func stop() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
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

extension View {
    /// The rounded cover with its 0.5 pt edge, a crisp shadow, and the 3 pt white ring when focused.
    func coverStyle(focused: Bool, cornerRadius: CGFloat = 10) -> some View {
        modifier(CoverStyle(focused: focused, cornerRadius: cornerRadius))
    }

    /// With Reduce Motion on, changes keyed on `value` inside this view only fade, quickly;
    /// otherwise it takes whatever animation is under way.
    func fadeOnlyWhenReducingMotion(value: some Equatable) -> some View {
        modifier(ReducedMotionFade(value: value))
    }
}

private struct CoverStyle: ViewModifier {
    let focused: Bool
    let cornerRadius: CGFloat

    func body(content: Content) -> some View {
        content
            .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(.white.opacity(0.16), lineWidth: 0.5)
            }
            .overlay {
                ZStack {
                    if focused {
                        RoundedRectangle(cornerRadius: cornerRadius + 3, style: .continuous)
                            .strokeBorder(Color.consoleInk, lineWidth: 3)
                            .padding(-3)
                    }
                }
                .fadeOnlyWhenReducingMotion(value: focused)
            }
            .shadow(color: .black.opacity(focused ? 0.55 : 0.4), radius: focused ? 14 : 8, y: focused ? 10 : 6)
    }
}

private struct ReducedMotionFade<Value: Equatable>: ViewModifier {
    let value: Value

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content.transaction(value: value) { transaction in
            if reduceMotion { transaction.animation = .easeOut(duration: 0.15) }
        }
    }
}

extension Array {
    subscript(safe index: Int) -> Element? {
        indices.contains(index) ? self[index] : nil
    }
}
