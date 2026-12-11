import SwiftUI
import UnboundCore

/// The game page, after the PS5 one: over the shared backdrop (the art, leaning in), the tabs,
/// the store, the name and the current tab sit low on the left; the achievement progress and the
/// large "Jugar" box sit low on the right. On Logros the left block moves up to make room for
/// the list. The parts rise in one after another when the page opens.
struct GamePageView: View {
    let item: LibraryItem
    let page: OpenPage

    @Environment(ConsoleModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shown = false

    /// #FF8A80, Desinstalar.
    static let dangerColor = Color(red: 1, green: 138 / 255, blue: 128 / 255)
    static let margin: CGFloat = 64
    static let edge: CGFloat = 92
    static let ctaWidth: CGFloat = 300
    /// Below this width the Jugar box goes under the left block instead of beside it.
    static let wideWidth: CGFloat = 1000

    var body: some View {
        GeometryReader { geo in
            let wide = geo.size.width >= Self.wideWidth
            let listUp = page.tab == .achievements
            let blockWidth = wide
                ? min(640, geo.size.width - Self.margin - Self.ctaWidth - 80)
                : geo.size.width - 2 * Self.margin
            ZStack(alignment: .topLeading) {
                leftBlock
                    .frame(width: max(blockWidth, 0), alignment: .leading)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: listUp ? .topLeading : .bottomLeading)
                    .padding(.leading, Self.margin)
                    .padding(.top, Self.edge)
                    .padding(.bottom, wide ? Self.edge : Self.edge + 150)
                    .animation(reduceMotion ? nil : .console(0.46), value: listUp)  // Reduce Motion: it just moves, no slide
                    .leavesForLaunch()

                callToAction
                    .frame(width: Self.ctaWidth)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: wide ? .bottomTrailing : .bottomLeading)
                    .padding(wide ? .trailing : .leading, wide ? 40 : Self.margin)
                    .padding(.bottom, Self.edge)
                    .entrance(shown, order: 4, rise: 26, gap: 0.045)
                    .leavesForLaunch()
            }
        }
        .onAppear { shown = true }
    }

    // MARK: - Right

    private var callToAction: some View {
        VStack(spacing: 22) {
            if let progress = model.progress {
                AchievementProgressBar(progress: progress)
            }
            playButton
        }
    }

    private var playButton: some View {
        let focused = page.focus == .playButton
        let shape = RoundedRectangle(cornerRadius: 4, style: .continuous)
        return Button {
            model.focusPage(.playButton)
            model.handle(.confirm)
        } label: {
            HStack {
                Text("Jugar")
                    .textCase(.uppercase)
                    .font(.system(size: 12.5, weight: .heavy))
                    .tracking(1)
                Spacer()
                Circle()
                    .fill(focused ? Color.consoleBackground : Color.consoleInk)
                    .frame(width: 24, height: 24)
                    .overlay {
                        Image(.iconPlay)
                            .resizable()
                            .frame(width: 14, height: 14)
                            .foregroundStyle(focused ? Color.consoleInk : Color.consoleBackground)
                            .offset(x: 1)
                    }
            }
            .foregroundStyle(focused ? Color.consoleBackground : Color.consoleInk)
            .padding(.vertical, 20)
            .padding(.horizontal, 22)
            .background {
                if focused {
                    shape.fill(Color.consoleInk)
                } else {
                    shape.fill(.ultraThinMaterial)
                        .overlay(shape.fill(Color.consoleBackground.opacity(0.35)))
                }
            }
            .overlay(shape.strokeBorder(Color.consoleInk, lineWidth: 2))
            .contentShape(shape)
            .animation(.console(0.16), value: focused)
        }
        .buttonStyle(PressStyle(scale: 0.97))
        .accessibilityAddTraits(focused ? .isSelected : [])
    }

    // MARK: - Left

    private var leftBlock: some View {
        let tabs = model.navigator.pageTabs
        return VStack(alignment: .leading, spacing: 0) {
            GenreTabs(
                titles: tabs.map { Text($0.title) },
                selected: tabs.firstIndex(of: page.tab) ?? 0,
                onSelect: { model.selectPageTab(tabs[$0]) }
            )
            .entrance(shown, order: 0, rise: 26, gap: 0.045)

            HStack(spacing: 7) {
                if item.store != nil {
                    Image(.storeSteam)
                        .resizable()
                        .frame(width: 14, height: 14)
                        .accessibilityHidden(true)
                }
                switch item.origin {
                case .steam(_, .windows): Text(verbatim: "Steam")
                case .steam(_, .mac): Text("Steam · Mac")
                case .macApp: Text("Mac")
                case .windows(_, true, _): Text(verbatim: "GOG")
                case .windows: Text(verbatim: "Windows")
                }
            }
            .textCase(.uppercase)
            .font(.system(size: 11.5, weight: .bold))
            .tracking(0.7)
            .foregroundStyle(Color.consoleMute)
            .padding(.top, 26)
            .entrance(shown, order: 1, rise: 26, gap: 0.045)

            Text(item.name)
                .font(.system(size: 40, weight: .heavy))
                .tracking(-0.8)
                .foregroundStyle(Color.consoleInk)
                .lineLimit(2)
                .padding(.top, 6)
                .accessibilityAddTraits(.isHeader)
                .entrance(shown, order: 2, rise: 26, gap: 0.045)

            // Each tab's body is its own view: switching tabs pushes the new one in from the
            // side the player moved to, and its rows come in one after another.
            ZStack(alignment: .topLeading) {
                PageTabBody(item: item, page: page)
                    .id(page.tab)
                    .transition(tabTransition)
            }
            .padding(.top, 26)
            .entrance(shown, order: 3, rise: 26, gap: 0.045)
        }
    }

    /// In from the side moved to; out with a quick fade (the old body can't know the new direction).
    private var tabTransition: AnyTransition {
        if reduceMotion { return .opacity.animation(.easeOut(duration: 0.15)) }
        let direction = CGFloat(model.navigator.lastDirection)
        let insertion = AnyTransition.offset(x: 44 * direction).combined(with: .opacity).animation(.console(0.34))
        return .asymmetric(insertion: insertion, removal: .opacity.animation(.easeOut(duration: 0.16)))
    }
}

/// One tab of the game page: Jugar (the stats), Logros (filters and the list) or Gestionar.
/// Recreated on every tab change, so its rows can come in one after another.
private struct PageTabBody: View {
    let item: LibraryItem
    let page: OpenPage

    @Environment(ConsoleModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shown = false

    var body: some View {
        Group {
            switch page.tab {
            case .play: GameStats(item: item)
            case .achievements: achievementsTab
            case .manage: manageTab
            }
        }
        .onAppear { shown = true }
    }

    // MARK: Logros

    private var achievementsTab: some View {
        let all = model.pageAchievements ?? []
        let list = page.filter.apply(all)
        let unlocked = all.count(where: \.isUnlocked)
        let focusedIndex: Int? = if case .achievement(let i) = page.focus { i } else { nil }

        return VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 8) {
                filterChip(.all, Text("Todos · \(all.count)"))
                filterChip(.unlocked, Text("Conseguidos · \(unlocked)"))
                filterChip(.locked, Text("Pendientes · \(all.count - unlocked)"))
            }

            ScrollViewReader { proxy in
                ScrollView {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 28 - 20, alignment: .top), count: 2),
                              alignment: .leading, spacing: 4) {
                        ForEach(list.indices, id: \.self) { index in
                            AchievementRow(achievement: list[index], item: item, focused: index == focusedIndex)
                                .entrance(shown, order: min(index, 12), rise: 10, gap: 0.028)
                                .id(index)
                                .onTapGesture { model.focusPage(.achievement(index)) }
                                .accessibilityAddTraits(.isButton)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .contentMargins(.top, 12, for: .scrollContent)
                .contentMargins(.bottom, 48, for: .scrollContent)
                .scrollIndicators(.never)
                .mask {
                    // Soft edges where the list runs under the filters and into the bottom of the window.
                    VStack(spacing: 0) {
                        LinearGradient(colors: [.clear, .black], startPoint: .top, endPoint: .bottom)
                            .frame(height: 12)
                        Color.black
                        LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom)
                            .frame(height: 48)
                    }
                }
                .padding(.horizontal, -10)
                .onChange(of: focusedIndex, initial: true) { _, index in
                    guard let index else { return }
                    withAnimation(reduceMotion ? nil : .timingCurve(0.23, 1, 0.32, 1, duration: 0.2)) {
                        proxy.scrollTo(index)
                    }
                }
            }
        }
    }

    /// The applied filter wears a ring; the focused one turns white, like every focused control.
    private func filterChip(_ filter: AchievementFilter, _ title: Text) -> some View {
        let focused = page.focus == .filter(filter)
        let applied = page.filter == filter
        return title
            .font(.system(size: 12, weight: .semibold))
            .monospacedDigit()
            .foregroundStyle(focused ? Color.consoleBackground : applied ? Color.consoleInk : Color.consoleMute)
            .padding(.horizontal, 10)
            .padding(.vertical, 3)
            .background {
                if focused { Capsule().fill(Color.consoleInk) }
            }
            .overlay {
                if !focused {
                    Capsule().strokeBorder(applied ? Color.consoleSoft : Color.consoleLine, lineWidth: applied ? 1.5 : 0.5)
                }
            }
            .contentShape(Capsule())
            .gesture(TapGesture(count: 2).onEnded {
                model.focusPage(.filter(filter))
                model.handle(.confirm)
            })
            .simultaneousGesture(TapGesture().onEnded { model.focusPage(.filter(filter)) })
            .accessibilityAddTraits(.isButton)
            .accessibilityAddTraits(applied ? .isSelected : [])
            .accessibilityAction {
                model.focusPage(.filter(filter))
                model.handle(.confirm)
            }
    }

    // MARK: Gestionar

    private var manageTab: some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach(Array(page.options.enumerated()), id: \.element) { i, option in
                optionRow(option)
                    .entrance(shown, order: i, rise: 10, gap: 0.028)
            }
        }
    }

    private func optionRow(_ option: PageOption) -> some View {
        let focused = page.focus == .option(option)
        let shape = RoundedRectangle(cornerRadius: 8, style: .continuous)
        return HStack {
            Text(title(of: option))
            Spacer()
            if option == .favorite {
                Text(item.isFavorite ? "Sí" : "No")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(Color.consoleMute)
            }
        }
        .font(.system(size: 14, weight: .semibold))
        .foregroundStyle(option == .uninstall ? GamePageView.dangerColor : Color.consoleInk)
        .padding(.vertical, 14)
        .padding(.horizontal, 18)
        .frame(width: 340)
        .background(.white.opacity(0.05), in: shape)
        .overlay {
            if focused { shape.strokeBorder(Color.consoleInk, lineWidth: 2) }
        }
        .contentShape(shape)
        .gesture(TapGesture(count: 2).onEnded {
            model.focusPage(.option(option))
            model.handle(.confirm)
        })
        .simultaneousGesture(TapGesture().onEnded { model.focusPage(.option(option)) })
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
        .accessibilityAddTraits(focused ? .isSelected : [])
        .accessibilityAction {
            model.focusPage(.option(option))
            model.handle(.confirm)
        }
    }
}

/// The squeeze on press that every console control shares.
struct PressStyle: ButtonStyle {
    var scale: CGFloat = 0.97
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed && !reduceMotion ? scale : 1)
            .animation(.easeOut(duration: 0.15), value: configuration.isPressed)
    }
}

private extension PageTab {
    var title: LocalizedStringKey {
        switch self {
        case .play: "Jugar"
        case .achievements: "Logros"
        case .manage: "Gestionar"
        }
    }
}

extension PageTabBody {
    /// The copy switch names the copy it would change to.
    fileprivate func title(of option: PageOption) -> LocalizedStringKey {
        switch option {
        case .favorite: "Favorito"
        case .files: "Ver archivos"
        case .switchCopy: item.store == .mac ? "Jugar la versión de Windows" : "Jugar la versión de Mac"
        case .uninstall: "Desinstalar"
        case .hide: item.isHidden ? "Mostrar" : "Ocultar"
        }
    }
}
