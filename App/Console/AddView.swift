import SwiftUI
import UnboundCore

/// Add: for now, only the Steam card. Opens Steam's real window to buy, install or sign in,
/// or installs Steam when it's missing.
struct AddView: View {
    @Environment(ConsoleModel.self) private var model

    var body: some View {
        let installed = model.navigator.steamInstalled
        ZStack {
            BackdropView(item: nil)
            VStack(spacing: 18) {
                SteamCard(installed: installed)
                    .frame(width: GameRail.focusedTile.width, height: GameRail.focusedTile.height)
                    .coverStyle(focused: model.navigator.dialog == nil)
                    .contentShape(Rectangle())
                    .onTapGesture { model.handle(.confirm) }
                    .accessibilityAddTraits(.isButton)
                Text(installed ? "Instalar o comprar juegos" : "Steam no está instalado")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(Color.consoleInk)
            }
        }
    }
}
