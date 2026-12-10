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
                        .foregroundStyle(Color.consoleInk)
                    Text(hint.label)
                        .textCase(.uppercase)
                        .font(.system(size: 12, weight: .semibold))
                        .tracking(0.6)
                        .foregroundStyle(Color.consoleSoft)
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
            if case .opening = dialog.kind { return [Hint(action: .back, label: "Atrás")] }
            return [Hint(action: .back, label: "Cerrar"), Hint(action: .confirm, label: "Elegir")]
        }
        if let page = nav.page {
            let confirm: LocalizedStringKey = page.focus == .play ? "Jugar" : "Elegir"
            return [Hint(action: .back, label: "Atrás"), Hint(action: .confirm, label: confirm)]
        }
        let steamCard = Hint(action: .confirm, label: nav.steamInstalled ? "Abrir Steam" : "Instalar Steam")
        let gameHints = [Hint(action: .options, label: "Página del juego"), Hint(action: .confirm, label: "Jugar")]
        switch nav.section {
        case .home:
            switch nav.homeFocus {
            case .rail: return nav.focusedItemID == nil ? [steamCard] : gameHints
            case .play: return [Hint(action: .back, label: "Atrás"), Hint(action: .confirm, label: "Jugar")]
            case .more: return [Hint(action: .back, label: "Atrás"), Hint(action: .confirm, label: "Página del juego")]
            }
        case .games:
            return nav.focusedItemID == nil ? [] : gameHints
        case .add:
            return [steamCard]
        }
    }
}
