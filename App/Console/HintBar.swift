import SwiftUI
import UnboundCore

/// The buttons that do something right now, with the connected controller's glyphs
/// (or keys when there's no controller).
struct HintBar: View {
    @Environment(ConsoleModel.self) private var model

    var body: some View {
        HStack(spacing: 24) {
            ForEach(Array(currentHints.enumerated()), id: \.offset) { _, hint in
                HStack(spacing: 7) {
                    ButtonGlyphView(glyph: model.input.glyph(for: hint.action))
                    Text(hint.label)
                        .textCase(.uppercase)
                        .font(.system(size: 11, weight: .semibold))
                        .tracking(0.77)
                        .foregroundStyle(.white)
                }
            }
        }
        .frame(height: 52)
    }

    private struct Hint {
        let action: ConsoleAction
        let label: LocalizedStringKey
    }

    private var currentHints: [Hint] {
        if model.installFailed { return [Hint(action: .back, label: "Volver"), Hint(action: .confirm, label: "Elegir")] }
        if model.installStep != nil { return [] }
        return hints(for: model.navigator)
    }

    private func hints(for nav: ConsoleNavigator) -> [Hint] {
        if let dialog = nav.dialog {
            switch dialog.kind {
            case .opening: return []  // only the game's art while it opens
            case .menu: return [Hint(action: .back, label: "Volver"), Hint(action: .confirm, label: "Elegir")]
            default: return [Hint(action: .back, label: "Cerrar"), Hint(action: .confirm, label: "Elegir")]
            }
        }
        if let page = nav.page {
            let back = Hint(action: .back, label: "Volver")
            let menu = Hint(action: .menu, label: "Menú")
            switch page.focus {
            case .playButton: return [back, menu, Hint(action: .confirm, label: "Jugar")]
            case .filter: return [back, menu, Hint(action: .confirm, label: "Filtrar")]
            case .option: return [back, menu, Hint(action: .confirm, label: "Elegir")]
            case .achievement: return [back, menu]
            }
        }
        let menu = Hint(action: .menu, label: "Menú")
        let gameHints = [Hint(action: .options, label: "Detalles"), Hint(action: .confirm, label: "Jugar")]
        switch nav.screen {
        case .home:
            guard nav.steamInstalled else { return [menu, Hint(action: .confirm, label: "Instalar Steam")] }
            return nav.focusedItemID == nil ? [menu] : [menu] + gameHints
        case .library:
            let back = Hint(action: .back, label: "Atrás")
            if nav.libraryStoreFocused {
                let steam = nav.steamInstalled
                    ? [Hint(action: .options, label: "Opciones"), Hint(action: .confirm, label: "Abrir Steam")]
                    : [Hint(action: .confirm, label: "Instalar Steam")]
                return [back] + steam
            }
            return nav.focusedItemID == nil ? [back] : [back] + gameHints
        }
    }
}
