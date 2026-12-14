import SwiftUI
import UnboundCore

/// The buttons that do something right now, with the connected controller's glyphs
/// (or keys when there's no controller).
struct HintBar: View {
    @Environment(ConsoleModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let hints = currentHints
        HStack(spacing: 24) {
            ForEach(hints, id: \.id) { hint in
                HStack(spacing: 7) {
                    ButtonGlyphView(glyph: model.input.glyph(for: hint.action))
                    Text(hint.label)
                        .textCase(.uppercase)
                        .font(.system(size: 11, weight: .semibold))
                        .tracking(0.77)
                        .foregroundStyle(.white)
                }
                .transition(hintTransition)
            }
        }
        .frame(height: 52)
        // With Reduce Motion the hints that stay jump to their place; new ones only fade in.
        .animation(reduceMotion ? nil : .console(0.2), value: hints.map(\.id))
    }

    /// A new hint rises 6 points as it appears; one that goes just fades, quicker.
    private var hintTransition: AnyTransition {
        let insertion: AnyTransition = reduceMotion ? .opacity : .offset(y: 6).combined(with: .opacity)
        return .asymmetric(insertion: insertion.animation(.console(0.2)), removal: .opacity.animation(.easeOut(duration: 0.12)))
    }

    private struct Hint {
        let action: ConsoleAction
        let label: LocalizedStringKey

        /// Same button and same words: the same hint, so it stays put when the others change.
        var id: String { "\(action)|\(label)" }
    }

    private var currentHints: [Hint] {
        if model.installFailed { return [Hint(action: .back, label: "Volver"), Hint(action: .confirm, label: "Elegir")] }
        if model.installStep != nil { return [] }
        switch model.gameInstall {
        case .working: return model.gameInstallCancelling ? [] : [Hint(action: .confirm, label: "Cancelar")]
        case .choosing: return [Hint(action: .back, label: "Cancelar"), Hint(action: .confirm, label: "Elegir")]
        case .failed: return [Hint(action: .confirm, label: "Volver")]
        case nil: break
        }
        if model.setup.isShowing {
            let waiting = model.setup.guide.map(\.options.isEmpty) ?? model.setup.screen.map(\.options.isEmpty) ?? true
            return waiting ? [] : [Hint(action: .confirm, label: "Elegir")]
        }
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
            // Without Windows Steam, A installs it, unless a Mac game is there to play.
            guard nav.steamInstalled || nav.focusedItemID != nil else {
                return [menu, Hint(action: .confirm, label: "Instalar Steam")]
            }
            return nav.focusedItemID == nil ? [menu] : [menu] + gameHints
        case .library:
            let back = Hint(action: .back, label: "Atrás")
            if nav.libraryAddFocused {
                return [back, Hint(action: .confirm, label: "Instalar un juego")]
            }
            if nav.libraryStore == .mac {
                return [back, Hint(action: .options, label: "Opciones"), Hint(action: .confirm, label: "Abrir Steam")]
            }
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
