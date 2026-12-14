import SwiftUI
import UnboundCore

/// The console window: the current screen full-bleed and the button hints at the bottom right. Keyboard input goes through the same actions as the controller.
struct ConsoleRootView: View {
    @Environment(ConsoleModel.self) private var model
    @FocusState private var focused: Bool
    @State private var height: CGFloat = 800

    var body: some View {
        ZStack {
            Color.consoleBackground
            BackdropView(item: model.focusedItem, style: backdropStyle, direction: model.navigator.lastDirection) {
                HomeTrailerLayer()
            }
            ZStack { section }
                .animation(.timingCurve(0.23, 1, 0.32, 1, duration: 0.4), value: model.navigator.screen)
            // One bar for every screen, so it stays still while Home and the Library swap.
            ConsoleTopBar()
                .frame(maxHeight: .infinity, alignment: .top)
                .allowsHitTesting(false)
        }
        .overlay { page }
        .overlay { DialogLayer() }
        .overlay {
            if model.setup.isShowing { SetupView().transition(.opacity) }
        }
        .animation(.easeOut(duration: 0.2), value: model.setup.isShowing)
        .overlay {
            if model.isInstallingSteam { InstallSteamView().transition(.opacity) }
        }
        .animation(.easeOut(duration: 0.2), value: model.isInstallingSteam)
        .overlay {
            if let screen = model.gameInstall { InstallGameView(screen: screen).transition(.opacity) }
        }
        .animation(.easeOut(duration: 0.2), value: model.gameInstall == nil)
        // An installer dropped on the console installs.
        .dropDestination(for: URL.self) { urls, _ in model.dropInstaller(urls) }
        .overlay(alignment: .bottom) {
            if let notice = model.notice {
                Text(notice)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(Color.consoleInk)
                    .padding(.horizontal, 20)
                    .frame(height: 44)
                    .background(.regularMaterial, in: Capsule())
                    .overlay(Capsule().strokeBorder(.white.opacity(0.16), lineWidth: 0.5))
                    .padding(.bottom, 72)
                    .transition(.opacity)
            }
        }
        .animation(.easeOut(duration: 0.2), value: model.notice)
        .overlay(alignment: .bottomTrailing) {
            HintBar()
                .padding(.trailing, 34)
                .leavesForLaunch()
        }
        .ignoresSafeArea()
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height = $0 }
        .environment(\.consoleHeight, height)
        // Moving the mouse over the window counts as input for the idle trailer.
        .onContinuousHover { _ in model.noteInput() }
        .preferredColorScheme(.dark)
        .focusable()
        .focusEffectDisabled()
        .focused($focused)
        .onKeyPress { press in
            model.noteInput()
            guard let action = model.input.keyboardAction(for: press) else { return .ignored }
            model.handle(action)
            return .handled
        }
        .onAppear { focused = true }
        .task { await model.start() }
    }

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @ViewBuilder
    private var section: some View {
        switch model.navigator.screen {
        case .home:
            HomeView()
                .transition(screenTransition(offset: -40, staged: false))
        case .library:
            LibraryView()
                .transition(screenTransition(offset: 40, staged: true))
        }
    }

    /// Home lives above, the Library below: each comes in and leaves the same way. A staged
    /// screen brings its own parts in one by one, so it only needs the way out.
    private func screenTransition(offset: CGFloat, staged: Bool) -> AnyTransition {
        if reduceMotion { return .opacity.animation(.easeOut(duration: 0.18)) }
        let move = AnyTransition.offset(y: offset).combined(with: .opacity)
        let insertion = staged ? AnyTransition.identity : move.animation(.timingCurve(0.23, 1, 0.32, 1, duration: 0.4))
        return .asymmetric(insertion: insertion, removal: move.animation(.easeIn(duration: 0.2)))
    }

    private var backdropStyle: BackdropStyle {
        let nav = model.navigator
        if let page = nav.page { return page.tab == .achievements ? .pageList : .page }
        return nav.screen == .home ? .home : .library
    }

    /// Over the screen it came from, which steps aside while it's open; B returns to the same
    /// game. The page brings its own parts in; it leaves by sinking a little and fading.
    private var page: some View {
        ZStack {
            if let open = model.navigator.page, let item = model.item(open.itemID) {
                GamePageView(item: item, page: open)
                    .id(open.itemID)
                    .transition(.asymmetric(
                        insertion: .identity,
                        removal: reduceMotion
                            ? .opacity.animation(.easeOut(duration: 0.15))
                            : .offset(y: 26).combined(with: .opacity).animation(.easeIn(duration: 0.18))))
            }
        }
        .animation(.console(0.3), value: model.navigator.page?.itemID)
    }
}

extension Color {
    /// #0A0B0E, the console's ground.
    static let consoleBackground = Color(red: 10 / 255, green: 11 / 255, blue: 14 / 255)
    /// #F4F5F7, primary text and the focus ring.
    static let consoleInk = Color(red: 244 / 255, green: 245 / 255, blue: 247 / 255)
    /// #D8DBE0, secondary text.
    static let consoleSoft = Color(red: 216 / 255, green: 219 / 255, blue: 224 / 255)
    /// #A3A8B1, labels and inactive tabs.
    static let consoleMute = Color(red: 163 / 255, green: 168 / 255, blue: 177 / 255)
    /// White at 14 %, the 0.5 pt edges.
    static let consoleLine = Color.white.opacity(0.14)
    /// #FFCF70, the anti-cheat warning.
    static let consoleWarning = Color(red: 1, green: 207 / 255, blue: 112 / 255)
}
