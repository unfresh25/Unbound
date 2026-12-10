import SwiftUI
import UnboundCore

/// The game page, as in `pagina-juego.html`: a dark column on the left (64 %) with the tabs,
/// the store, the name and the current tab; the art on the right with the achievement
/// progress and the large "Jugar" box, the same on every tab.
struct GamePageView: View {
    let item: LibraryItem
    let page: OpenPage

    @Environment(ConsoleModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// #15171C, the left column.
    static let panelColor = Color(red: 21 / 255, green: 23 / 255, blue: 28 / 255)
    /// #FF8A80, Desinstalar.
    static let dangerColor = Color(red: 1, green: 138 / 255, blue: 128 / 255)

    var body: some View {
        GeometryReader { geo in
            let leftWidth = (geo.size.width * 0.64).rounded()
            let rightWidth = geo.size.width - leftWidth
            ZStack(alignment: .topLeading) {
                art
                    .frame(width: rightWidth, height: geo.size.height)
                    .offset(x: leftWidth)
                    .transition(.opacity)

                leftColumn
                    .frame(width: leftWidth, height: geo.size.height, alignment: .topLeading)
                    .background(Self.panelColor)
                    .transition(reduceMotion ? .opacity : .move(edge: .leading).combined(with: .opacity))

                callToAction
                    .frame(width: rightWidth - 68)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
                    .padding(.trailing, 34)
                    .padding(.bottom, 84)
                    .transition(.opacity)

                ConsoleTopBar()
                    .transition(.opacity)
            }
        }
    }

    // MARK: - Right column

    /// The hero cut at centre-right, fading into the column on its left and darker towards the bottom.
    private var art: some View {
        Color.clear
            .overlay(alignment: Alignment(horizontal: .heroFocus, vertical: .center)) {
                ArtworkImage(kind: .hero, item: item) {
                    PaletteGradient(item: item, source: .capsule) { color in
                        LinearGradient(colors: [color, color.darkened(0.6)], startPoint: .top, endPoint: .bottom)
                    }
                }
            }
            .clipped()
            .overlay {
                LinearGradient(stops: [
                    .init(color: Self.panelColor, location: 0),
                    .init(color: Self.panelColor.opacity(0), location: 0.18),
                ], startPoint: .leading, endPoint: .trailing)
            }
            .overlay {
                LinearGradient(stops: [
                    .init(color: Color.consoleBackground.opacity(0.85), location: 0),
                    .init(color: Color.consoleBackground.opacity(0), location: 0.55),
                ], startPoint: .bottom, endPoint: .top)
            }
            .accessibilityHidden(true)
    }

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
            .animation(.easeOut(duration: 0.12), value: focused)
        }
        .buttonStyle(PressStyle(scale: 0.97))
        .accessibilityAddTraits(focused ? .isSelected : [])
    }

    // MARK: - Left column

    private var leftColumn: some View {
        let tabs = model.navigator.pageTabs
        return VStack(alignment: .leading, spacing: 0) {
            GenreTabs(
                titles: tabs.map { Text($0.title) },
                selected: tabs.firstIndex(of: page.tab) ?? 0,
                onSelect: { model.selectPageTab(tabs[$0]) }
            )
            .padding(.top, 64)

            HStack(spacing: 7) {
                Image(.storeSteam)
                    .resizable()
                    .frame(width: 15, height: 15)
                    .accessibilityHidden(true)
                Text(verbatim: "Steam")
            }
            .textCase(.uppercase)
            .font(.system(size: 12, weight: .bold))
            .tracking(0.48)
            .foregroundStyle(Color.consoleMute)
            .padding(.top, 42)

            Text(item.name)
                .font(.system(size: 38, weight: .heavy))
                .tracking(-0.76)
                .foregroundStyle(Color.consoleInk)
                .lineLimit(2)
                .padding(.top, 6)
                .padding(.bottom, 30)
                .accessibilityAddTraits(.isHeader)

            switch page.tab {
            case .play: playTab
            case .achievements: achievementsTab
            case .manage: manageTab
            }
        }
        .padding(.leading, 64)
        .padding(.trailing, 48)
    }

    // MARK: Jugar

    private var playTab: some View {
        let recent = model.pageAchievements?.filter(\.isUnlocked).prefix(3) ?? []
        return VStack(alignment: .leading, spacing: 0) {
            GameStats(item: item)
                .padding(.bottom, 34)
            if !recent.isEmpty {
                sectionTitle("Últimos logros")
                    .padding(.bottom, 14 - 9)
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(recent) { achievement in
                        AchievementRow(achievement: achievement, item: item)
                    }
                }
                .frame(maxWidth: 560 + 20, alignment: .leading)
                // The rows keep 10 pt for a focus ring; their icons line up with the title.
                .padding(.horizontal, -10)
            }
        }
    }

    private func sectionTitle(_ title: LocalizedStringKey) -> some View {
        Text(title)
            .textCase(.uppercase)
            .font(.system(size: 10.5, weight: .bold))
            .tracking(0.74)
            .foregroundStyle(Color.consoleMute)
    }

    // MARK: Logros

    private var achievementsTab: some View {
        let all = model.pageAchievements ?? []
        let shown = page.filter.apply(all)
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
                        ForEach(shown.indices, id: \.self) { index in
                            AchievementRow(achievement: shown[index], item: item, focused: index == focusedIndex)
                                .id(index)
                                .onTapGesture { model.focusPage(.achievement(index)) }
                                .accessibilityAddTraits(.isButton)
                        }
                    }
                    .frame(maxWidth: 960 + 20, alignment: .leading)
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
            ForEach(PageOption.allCases, id: \.self) { option in
                optionRow(option)
            }
        }
    }

    private func optionRow(_ option: PageOption) -> some View {
        let focused = page.focus == .option(option)
        let shape = RoundedRectangle(cornerRadius: 8, style: .continuous)
        return HStack {
            Text(option.title)
            Spacer()
            if option == .favorite {
                Text(item.isFavorite ? "Sí" : "No")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(Color.consoleMute)
            }
        }
        .font(.system(size: 14, weight: .semibold))
        .foregroundStyle(option == .uninstall ? Self.dangerColor : Color.consoleInk)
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

private extension HorizontalAlignment {
    /// 62 % across, on both the art and its frame: the CSS `background-position: 62%`.
    enum HeroFocus: AlignmentID {
        static func defaultValue(in context: ViewDimensions) -> CGFloat { context.width * 0.62 }
    }

    static let heroFocus = HorizontalAlignment(HeroFocus.self)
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

private extension PageOption {
    var title: LocalizedStringKey {
        switch self {
        case .favorite: "Favorito"
        case .files: "Ver archivos"
        case .uninstall: "Desinstalar"
        }
    }
}
