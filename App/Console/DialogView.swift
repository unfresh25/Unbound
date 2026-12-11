import SwiftUI
import UnboundCore

/// The small centred panels: Opening…, failed to open, anti-cheat, foreign Steam,
/// Steam downloading and the Unbound menu. Options stack vertically with the same focus ring.
struct DialogView: View {
    let dialog: Dialog

    @Environment(ConsoleModel.self) private var model

    var body: some View {
        let copy = copy(for: dialog.kind)
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 12) {
                if case .opening = dialog.kind {
                    ProgressView()
                        .controlSize(.small)
                        .tint(Color.consoleInk)
                }
                Text(copy.title)
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(Color.consoleInk)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if let message = copy.message {
                Text(message)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(Color.consoleSoft)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 6)
            }
            VStack(spacing: 6) {
                ForEach(Array(dialog.options.enumerated()), id: \.offset) { i, option in
                    optionButton(option, index: i)
                }
            }
            .padding(.top, 20)
        }
        .padding(24)
        .frame(width: 420, alignment: .leading)
        .background {
            let shape = RoundedRectangle(cornerRadius: 14, style: .continuous)
            shape.fill(.regularMaterial)
                .overlay(shape.fill(Color.consoleBackground.opacity(0.45)))
                .overlay(shape.strokeBorder(.white.opacity(0.16), lineWidth: 0.5))
                .shadow(color: .black.opacity(0.5), radius: 8, y: 6)
        }
        .environment(\.colorScheme, .dark)
    }

    private func optionButton(_ option: DialogOption, index: Int) -> some View {
        let focused = dialog.focused == index
        return Button {
            model.focusDialog(index)
            model.handle(.confirm)
        } label: {
            HStack(spacing: 10) {
                if let icon = icon(for: option) {
                    Image(icon)
                        .resizable()
                        .frame(width: 20, height: 20)
                }
                Text(label(for: option))
                    .font(.system(size: 15, weight: .semibold))
            }
            .foregroundStyle(focused ? Color.consoleBackground : Color.consoleInk)
                .frame(maxWidth: .infinity, minHeight: 44)
                .background {
                    let shape = RoundedRectangle(cornerRadius: 10, style: .continuous)
                    if focused {
                        shape.fill(Color.consoleInk)
                    } else {
                        shape.fill(.white.opacity(0.08))
                            .overlay(shape.strokeBorder(Color.consoleLine, lineWidth: 0.5))
                    }
                }
                .contentShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                .animation(.easeOut(duration: 0.12), value: focused)
        }
        .buttonStyle(PressStyle())
        .accessibilityAddTraits(focused ? .isSelected : [])
    }

    // MARK: - Copy

    private struct Copy {
        let title: String
        let message: String?
    }

    private func name(_ id: String) -> String {
        model.item(id)?.name ?? String(localized: "el juego")
    }

    private func copy(for kind: DialogKind) -> Copy {
        switch kind {
        case .menu:
            Copy(title: "Unbound", message: nil)
        case .opening(let id):
            Copy(title: String(localized: "Abriendo \(name(id))…"), message: nil)
        case .openFailed(let id):
            Copy(title: String(localized: "No se abrió \(name(id))"),
                 message: String(localized: "Puede que Steam esté actualizándose o necesite que inicies sesión."))
        case .antiCheat(let id):
            Copy(title: name(id),
                 message: String(localized: "\(name(id)) parece usar antitrampas y probablemente no funcione en Mac."))
        case .foreignSteam:
            Copy(title: String(localized: "Steam ya está abierto"),
                 message: String(localized: "Steam se abrió sin la configuración de Unbound y los juegos irían peor."))
        case .closeSteamWhileDownloading:
            Copy(title: String(localized: "Steam está descargando"),
                 message: String(localized: "Si lo cierras ahora, la descarga se pausará."))
        case .storeOptions:
            Copy(title: "Steam", message: nil)
        }
    }

    private func icon(for option: DialogOption) -> ImageResource? {
        switch option {
        case .library: .iconLibrary
        case .openSteam: .iconPlay
        case .closeSteam: .iconClose
        case .quit: .iconQuit
        default: nil
        }
    }

    private func label(for option: DialogOption) -> LocalizedStringKey {
        switch option {
        case .home: "Inicio"
        case .library: "Biblioteca"
        case .openSteam: "Abrir Steam"
        case .closeSteam: "Cerrar Steam"
        case .quit: "Salir de Unbound"
        case .playAnyway:
            if case .antiCheat = dialog.kind { "Intentar igualmente" } else { "Jugar igualmente" }
        case .cancel: "Cancelar"
        case .back: "Volver"
        case .restartSteam: "Reiniciar Steam"
        case .closeAnyway: "Cerrar igualmente"
        }
    }
}

/// Dims the screen behind a dialog and brings it in with a short scale and fade.
struct DialogLayer: View {
    @Environment(ConsoleModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            if let dialog = model.navigator.dialog {
                Color.black.opacity(0.55)
                    .ignoresSafeArea()
                    .transition(.opacity)
                    .onTapGesture { model.handle(.back) }
                DialogView(dialog: dialog)
                    .transition(reduceMotion ? .opacity : .scale(scale: 0.96).combined(with: .opacity))
            }
        }
        .animation(.timingCurve(0.23, 1, 0.32, 1, duration: 0.2), value: model.navigator.dialog?.kind)
    }
}
