import SwiftUI
import UnboundCore

/// The game page, as in the reference video: a dark panel on the left with the details and
/// the current tab, the art on the right and a large Play button at the bottom right.
struct GamePageView: View {
    let item: LibraryItem
    let page: OpenPage

    private var focus: PageFocus { page.focus }

    @Environment(ConsoleModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    static let panelColor = Color(red: 22 / 255, green: 24 / 255, blue: 29 / 255)

    var body: some View {
        GeometryReader { geo in
            let panelWidth = geo.size.width * 0.62
            ZStack(alignment: .topLeading) {
                art
                    .frame(width: geo.size.width - panelWidth, height: geo.size.height)
                    .offset(x: panelWidth)
                    .transition(.opacity)

                panel
                    .frame(width: panelWidth, height: geo.size.height, alignment: .topLeading)
                    .background(Self.panelColor)
                    .transition(reduceMotion ? .opacity : .move(edge: .leading).combined(with: .opacity))

                playButton
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
                    .padding(.trailing, 30)
                    .padding(.bottom, 88)
                    .transition(.opacity)
            }
        }
    }

    // MARK: - Parts

    private var art: some View {
        Color.clear
            .overlay {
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
                    .init(color: Self.panelColor.opacity(0), location: 0.3),
                ], startPoint: .leading, endPoint: .trailing)
            }
            .overlay {
                LinearGradient(stops: [
                    .init(color: Color.consoleBackground.opacity(0.85), location: 0),
                    .init(color: Color.consoleBackground.opacity(0), location: 0.45),
                ], startPoint: .bottom, endPoint: .top)
            }
            .accessibilityHidden(true)
    }

    private var panel: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(verbatim: "Steam · Windows")
                .textCase(.uppercase)
                .font(.system(size: 11, weight: .bold))
                .tracking(0.66)
                .foregroundStyle(Color.consoleMute)
                .padding(.bottom, 4)
            Text(item.name)
                .font(.system(size: 36, weight: .heavy))
                .tracking(-0.36)
                .foregroundStyle(Color.consoleInk)
                .lineLimit(2)
                .padding(.bottom, 22)
            tabRow
                .padding(.bottom, 22)
            switch page.tab {
            case .play:
                GameStats(item: item)
            case .achievements:
                if let progress = model.progress {
                    Text(verbatim: "\(progress.unlocked) / \(progress.total)")
                        .font(.system(size: 20, weight: .bold))
                        .monospacedDigit()
                        .foregroundStyle(Color.consoleInk)
                }
            case .manage:
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(PageOption.allCases, id: \.self) { option in
                        optionRow(option)
                    }
                }
            }
        }
        .padding(.top, 118)
        .padding(.horizontal, 52)
    }

    /// Placeholder tabs; the real ones arrive with the page's design.
    private var tabRow: some View {
        HStack(spacing: 18) {
            ForEach(model.navigator.pageTabs, id: \.self) { tab in
                Button {
                    model.selectPageTab(tab)
                } label: {
                    Text(tab.title)
                        .textCase(.uppercase)
                        .font(.system(size: 13, weight: .bold))
                        .tracking(0.65)
                        .foregroundStyle(tab == page.tab ? Color.consoleInk : Color.consoleMute)
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(tab == page.tab ? .isSelected : [])
            }
        }
    }

    private func optionRow(_ option: PageOption) -> some View {
        let focused = focus == .option(option)
        let content = option.content(favorite: item.isFavorite)
        return Button {
            model.focusPage(.option(option))
            model.handle(.confirm)
        } label: {
            HStack(spacing: 16) {
                Image(content.icon)
                    .resizable()
                    .frame(width: 18, height: 18)
                    .frame(width: 36, height: 36)
                    .background(Color(red: 37 / 255, green: 40 / 255, blue: 48 / 255), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                VStack(alignment: .leading, spacing: 1) {
                    Text(content.title)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(Color.consoleInk)
                    Text(content.subtitle)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(Color.consoleMute)
                }
                Spacer(minLength: 0)
            }
            .foregroundStyle(Color.consoleSoft)
            .padding(.vertical, 12)
            .padding(.horizontal, 14)
            .frame(width: 440)
            .background {
                if focused {
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(.white.opacity(0.06))
                        .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(Color.consoleInk, lineWidth: 1.5))
                }
            }
            .contentShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        }
        .buttonStyle(PressStyle(scale: 0.99))
        .accessibilityAddTraits(focused ? .isSelected : [])
    }

    private var playButton: some View {
        let focused = focus == .playButton
        return Button {
            model.focusPage(.playButton)
            model.handle(.confirm)
        } label: {
            HStack {
                Text("Jugar")
                    .textCase(.uppercase)
                    .font(.system(size: 13, weight: .bold))
                    .tracking(0.65)
                Spacer()
                Image(.iconPlay).resizable().frame(width: 20, height: 20)
            }
            .foregroundStyle(focused ? Color.consoleBackground : Color.consoleInk)
            .padding(.horizontal, 20)
            .frame(width: 300, height: 64)
            .background {
                let shape = RoundedRectangle(cornerRadius: 8, style: .continuous)
                if focused {
                    shape.fill(Color.consoleInk)
                } else {
                    shape.fill(.ultraThinMaterial)
                        .overlay(shape.fill(Color.consoleBackground.opacity(0.35)))
                        .overlay(shape.strokeBorder(Color.consoleInk, lineWidth: 1.5))
                }
            }
            .contentShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            .animation(.easeOut(duration: 0.12), value: focused)
        }
        .buttonStyle(PressStyle(scale: 0.97))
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

private extension PageOption {
    struct Content {
        let icon: ImageResource
        let title: LocalizedStringKey
        let subtitle: LocalizedStringKey
    }

    func content(favorite: Bool) -> Content {
        switch self {
        case .favorite:
            Content(icon: .iconStar,
                    title: favorite ? "Quitar de favoritos" : "Añadir a favoritos",
                    subtitle: "Aparece primero en Inicio")
        case .files:
            Content(icon: .iconFolder, title: "Ver archivos", subtitle: "Abre la carpeta del juego en Finder")
        case .uninstall:
            Content(icon: .iconDelete, title: "Desinstalar", subtitle: "Se hace a través de Steam")
        }
    }
}
