import SwiftUI
import UnboundCore

/// Home, like a PS5: the focused game's art full-bleed, the time and controller at the top,
/// the genre tabs under them and the selected tab's covers along the bottom.
struct HomeView: View {
    @Environment(ConsoleModel.self) private var model

    var body: some View {
        let nav = model.navigator
        // A new tab replaces the row with a short fade instead of sliding it; keyed by genre so
        // tabs reordering as genres arrive doesn't fade anything.
        let tabKey = nav.tabs[safe: nav.tabIndex].map { $0.genre?.id ?? "" }

        ZStack(alignment: .topLeading) {
            BackdropView(item: model.focusedItem)

            ConsoleTopBar()

            if !nav.homeGames.isEmpty {
                HomeGenreTabs()
                    .padding(.top, 84)
                    .padding(.leading, 118)
                    .padding(.trailing, 34)
                    .frame(maxWidth: .infinity, alignment: .leading)

                // The row hangs from an overlay so its own width (wider than the window) never drives the layout.
                Color.clear
                    .overlay(alignment: .bottomLeading) {
                        GameRail()
                            .id(tabKey)
                            .transition(.opacity)
                    }
                    .padding(.bottom, 120)
                    .animation(.easeOut(duration: 0.15), value: tabKey)
            } else if model.libraryLoaded {
                Text(nav.steamInstalled ? "Instala juegos en Steam y aparecerán aquí" : "Steam no está instalado")
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(Color.consoleSoft)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
    }
}
