import AppKit
import SwiftUI
import UnboundCore

/// The row of covers at the bottom of Home, for the selected genre tab. The focused cover grows,
/// gets a white ring and the store and name under it; the row slides so focus sits second as
/// soon as there's a game before it, with that game peeking in from the left edge.
struct GameRail: View {
    @Environment(ConsoleModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var targets = SecondaryClickTargets()

    static let tile = CGSize(width: 104, height: 156)
    static let focusedTile = CGSize(width: 132, height: 198)
    static let spacing: CGFloat = 14
    static let leading: CGFloat = 34
    static let cornerRadius: CGFloat = 6
    static let focusCurve = Animation.timingCurve(0.23, 1, 0.32, 1, duration: 0.2)
    /// The rail's own space: it stays put while the row slides inside it.
    private nonisolated static let space = "GameRail"

    var body: some View {
        let nav = model.navigator
        let games = nav.homeGames
        let index = nav.railIndex
        // The ring follows where the controller acts; behind a page or a dialog it steps aside.
        let ringed = nav.page == nil && nav.dialog == nil

        ZStack(alignment: .bottomLeading) {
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
        }
        .coordinateSpace(.named(Self.space))
        .background { SecondaryClickCatcher(targets: targets) }
        .onAppear { targets.open = openPage }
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
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .named(Self.space)) } action: { frame in
                targets.frames[item.id] = frame
            }
            .onDisappear { targets.frames[item.id] = nil }
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isButton)
            .accessibilityAddTraits(focused ? .isSelected : [])
            .accessibilityAction(named: Text("Detalles")) { openPage(item.id) }
    }

    /// A secondary click does what Y does: focus the cover and open its page. False when Home
    /// isn't the one listening (a page or dialog is open) or the game has left the row.
    @discardableResult
    private func openPage(_ id: String) -> Bool {
        let nav = model.navigator
        guard nav.page == nil, nav.dialog == nil, let index = nav.homeGames.firstIndex(of: id) else { return false }
        model.focusRail(index)
        model.handle(.options)
        return true
    }
}

/// Under the focused cover: where the game comes from, and its name.
private struct StoreLabel: View {
    let item: LibraryItem

    var body: some View {
        HStack(spacing: 8) {
            // A Mac app comes from no store; its cover already says "Mac".
            if item.store != nil {
                Image(.storeSteam)
                    .resizable()
                    .frame(width: 16, height: 16)
                    .foregroundStyle(.white.opacity(0.9))
                    .accessibilityLabel(Text(verbatim: "Steam"))
            }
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

/// Where each cover is, by game id, in the rail's own space, and what a secondary click on one does.
private final class SecondaryClickTargets {
    var frames: [String: CGRect] = [:]
    /// Opens the game's page; false when it didn't (and the click should go on as usual).
    var open: (String) -> Bool = { _ in false }

    func game(at point: CGPoint) -> String? {
        frames.first { $0.value.contains(point) }?.key
    }
}

/// Right clicks and control-clicks on a cover, which SwiftUI's tap gestures don't tell apart from
/// a plain click. An invisible view the size of the rail watches the console window's clicks and
/// finds the cover under the click itself, so a row that slid under a still pointer can't fool it.
private struct SecondaryClickCatcher: NSViewRepresentable {
    let targets: SecondaryClickTargets

    func makeNSView(context: Context) -> CatcherView {
        CatcherView(targets: targets)
    }

    func updateNSView(_ view: CatcherView, context: Context) {
        view.targets = targets
    }

    static func dismantleNSView(_ view: CatcherView, coordinator: ()) {
        view.stopWatching()
    }

    final class CatcherView: NSView {
        var targets: SecondaryClickTargets
        private var monitor: Any?

        init(targets: SecondaryClickTargets) {
            self.targets = targets
            super.init(frame: .zero)
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

        // Top-left origin, like SwiftUI, so the covers' frames compare directly.
        override var isFlipped: Bool { true }

        // Only watches; every click still lands on the covers.
        override func hitTest(_ point: NSPoint) -> NSView? { nil }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            if window == nil { stopWatching() } else { startWatching() }
        }

        private func startWatching() {
            stopWatching()
            monitor = NSEvent.addLocalMonitorForEvents(matching: [.rightMouseDown, .leftMouseDown]) { [weak self] event in
                guard let self else { return event }
                return handle(event) ? nil : event
            }
        }

        func stopWatching() {
            if let monitor { NSEvent.removeMonitor(monitor) }
            monitor = nil
        }

        isolated deinit {
            stopWatching()
        }

        /// True when the click was a secondary click on a cover in this window and opened its page.
        private func handle(_ event: NSEvent) -> Bool {
            let secondary = event.type == .rightMouseDown || event.modifierFlags.contains(.control)
            guard secondary, let window, event.window === window else { return false }
            let point = convert(event.locationInWindow, from: nil)
            guard bounds.contains(point), let id = targets.game(at: point) else { return false }
            return targets.open(id)
        }
    }
}

/// A vertical cover, or one made from the name over the background's colour when Steam has none.
/// A Mac app's shows its icon, or its maker's art, with the name over it: neither carries it.
/// The owner's own cover carries its name, usually on top, so the mark goes to the bottom there.
/// A hidden game's is dimmed.
struct GameCover: View {
    let item: LibraryItem

    @Environment(ConsoleModel.self) private var model

    var body: some View {
        let isOwn = model.ownCovers.contains(item.id)
        // An overlay on a flexible clear view: art of other proportions is cropped to the cover
        // instead of stretching the layout, which would cut the mark and the name.
        Color.clear
            .overlay {
                ArtworkImage(kind: .capsule, item: item) {
                    PaletteGradient(item: item, source: .hero) { color in
                        LinearGradient(colors: [color, color.darkened(0.6)], startPoint: .topLeading, endPoint: .bottomTrailing)
                    }
                    .overlay {
                        if item.store == nil { icon } else { name }
                    }
                }
            }
            .clipped()
            .overlay {
                if item.store == nil, !isOwn {
                    name.background(alignment: .bottom) {
                        LinearGradient(colors: [.black.opacity(0.8), .clear], startPoint: .bottom, endPoint: .center)
                    }
                }
            }
            .opacity(item.isHidden ? 0.45 : 1)
            .background(Color.consoleBackground)
            .overlay(alignment: isOwn ? .bottomLeading : .topLeading) {
                if item.isHidden {
                    CoverMark(text: "Oculto")
                } else if item.isMac {
                    CoverMark(text: "Mac")
                } else if item.hasAntiCheat {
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

    private var name: some View {
        Text(item.name)
            .font(.system(size: 15, weight: .heavy))
            .foregroundStyle(Color.consoleInk)
            .lineLimit(4)
            .padding(10)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
    }

    @ViewBuilder
    private var icon: some View {
        if let icon = AppIcon.image(for: item) {
            GeometryReader { geo in
                Image(decorative: icon, scale: 1)
                    .resizable()
                    .scaledToFit()
                    .frame(width: geo.size.width * 0.62)
                    .shadow(color: .black.opacity(0.35), radius: 4, y: 3)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .offset(y: -geo.size.height * 0.07)  // the name sits below
            }
        }
    }
}

/// The small mark on a cover: "Mac" for a native game, "Oculto" for a hidden one.
private struct CoverMark: View {
    let text: LocalizedStringKey

    var body: some View {
        Text(text)
            .textCase(.uppercase)
            .font(.system(size: 11, weight: .semibold))
            .tracking(0.6)
            .foregroundStyle(.white)
            .padding(.horizontal, 7)
            .padding(.vertical, 2)
            .background(.black.opacity(0.55), in: Capsule())
            .overlay(Capsule().strokeBorder(.white.opacity(0.14), lineWidth: 0.5))
            .padding(7)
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
