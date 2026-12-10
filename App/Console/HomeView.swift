import SwiftUI
import UnboundCore

/// Home: the focused game's art full-bleed, the cover row on top and its details at the bottom left.
/// With the Steam card focused, the details hide and the background goes neutral.
struct HomeView: View {
    @Environment(ConsoleModel.self) private var model

    var body: some View {
        let focused = model.focusedItem
        ZStack(alignment: .topLeading) {
            BackdropView(item: focused)

            GameRail()
                .padding(.top, 74)

            if let focused {
                GameInfo(item: focused, focus: model.navigator.homeFocus)
                    .padding(.leading, 52)
                    .padding(.bottom, 76)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
            }
        }
    }
}
