import SwiftUI
import UnboundCore

/// Home, like a PS5: over the shared backdrop (the focused game's art), the time and controller
/// at the top, the genre tabs under them and the selected tab's covers along the bottom.
struct HomeView: View {
    @Environment(ConsoleModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let nav = model.navigator
        // A new tab pushes the row in from the side the player moved to; keyed by genre so tabs
        // reordering as genres arrive don't move anything.
        let tabKey = nav.tabs[safe: nav.tabIndex].map { $0.genre?.id ?? "" }

        ZStack(alignment: .topLeading) {
            ConsoleTopBar()

            Group {
                if !nav.homeGames.isEmpty {
                    HomeGenreTabs()
                        .padding(.top, 84)
                        .padding(.leading, 118)
                        .padding(.trailing, 34)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .leavesForLaunch()

                    // The row hangs from an overlay so its own width (wider than the window) never drives the layout.
                    Color.clear
                        .overlay(alignment: .bottomLeading) {
                            GameRail()
                                .id(tabKey)
                                .transition(railTransition)
                        }
                        .padding(.bottom, 120)
                        .animation(.easeOut(duration: 0.15), value: tabKey)
                        .leavesForLaunch()
                } else if model.libraryLoaded {
                    Text(nav.steamInstalled ? "Instala juegos en Steam y aparecerán aquí" : "Steam no está instalado")
                        .font(.system(size: 15, weight: .medium))
                        .foregroundStyle(Color.consoleSoft)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .leavesForLaunch()
                }
            }
            .stepsAsideForPage()
        }
    }
}

extension HomeView {
    /// In from the side moved to (RB: from the right); the old row fades out quickly, since it
    /// can't know the new direction.
    var railTransition: AnyTransition {
        if reduceMotion { return .opacity.animation(.easeOut(duration: 0.15)) }
        let direction = CGFloat(model.navigator.lastDirection)
        let insertion = AnyTransition.offset(x: 60 * direction).combined(with: .opacity).animation(.console(0.32))
        return .asymmetric(insertion: insertion, removal: .opacity.animation(.easeIn(duration: 0.14)))
    }
}

/// Home's idle trailer, drawn on the shared backdrop's art and under its shading.
struct HomeTrailerLayer: View {
    @Environment(ConsoleModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            if let url = model.trailerURL {
                IdleTrailer(url: url)
                    .id(url)
                    .transition(.asymmetric(insertion: .identity, removal: .opacity))
            }
        }
        .animation(.easeOut(duration: reduceMotion ? 0.15 : 0.2), value: model.trailerURL)
    }
}

/// The trailer stays invisible until its first frame is ready, then fades over the art in 400 ms;
/// a link that never plays shows nothing. With Reduce Motion both fades are shorter, like the art's.
private struct IdleTrailer: View {
    let url: URL

    @Environment(ConsoleModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var ready = false

    var body: some View {
        TrailerView(url: url, onReady: { ready = true }, onEnd: { failed in model.trailerEnded(url, failed: failed) })
            .opacity(ready ? 1 : 0)
            .animation(.easeOut(duration: reduceMotion ? 0.2 : 0.4), value: ready)
    }
}
