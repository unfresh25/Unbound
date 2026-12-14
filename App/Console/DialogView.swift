import SwiftUI
import UnboundCore

/// The small centred panels: failed to open, anti-cheat, foreign Steam and Steam downloading.
/// Options stack vertically with the same focus ring. The menu, the opening screen and Steam's
/// small menu are drawn elsewhere (`ControlCenterView`, `LaunchView`, the Library).
struct DialogView: View {
    let dialog: Dialog

    @Environment(ConsoleModel.self) private var model

    var body: some View {
        let copy = copy(for: dialog.kind)
        VStack(alignment: .leading, spacing: 0) {
            Text(copy.title)
                .font(.system(size: 20, weight: .semibold))
                .foregroundStyle(Color.consoleInk)
                .fixedSize(horizontal: false, vertical: true)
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
                if let installer = installer(for: option) {
                    Text(verbatim: installer.name)
                        .font(.system(size: 15, weight: .semibold))
                        .lineLimit(1)
                    Spacer(minLength: 12)
                    Text(installer.bytes.formatted(.byteCount(style: .file)))
                        .font(.system(size: 13, weight: .medium))
                        .monospacedDigit()
                        .opacity(0.75)
                } else {
                    label(for: option)
                        .font(.system(size: 15, weight: .semibold))
                }
            }
            .padding(.horizontal, installer(for: option) == nil ? 0 : 14)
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
        case .openFailed(let id):
            Copy(title: String(localized: "No se abrió \(name(id))"),
                 message: model.item(id).map { $0.store == nil } == true
                     ? String(localized: "Puede que se esté actualizando o que necesite algo de ti antes de abrirse.")
                     : String(localized: "Puede que Steam esté actualizándose o necesite que inicies sesión."))
        case .antiCheat(let id):
            Copy(title: name(id),
                 message: String(localized: "\(name(id)) parece usar antitrampas y probablemente no funcione en Mac."))
        case .foreignSteam:
            Copy(title: String(localized: "Steam ya está abierto"),
                 message: String(localized: "Steam se abrió sin la configuración de Unbound y los juegos irían peor."))
        case .closeSteamWhileDownloading:
            Copy(title: String(localized: "Steam está descargando"),
                 message: String(localized: "Si lo cierras ahora, la descarga se pausará."))
        case .addGame(let installers):
            Copy(title: String(localized: "Instalar un juego"),
                 message: installers.isEmpty
                     ? String(localized: "No hay instaladores de Windows en Descargas.")
                     : String(localized: "Instaladores de Windows en Descargas."))
        case .confirmUninstall(let id):
            Copy(title: String(localized: "¿Desinstalar \(name(id))?"),
                 message: String(localized: "Se borrarán el juego y sus partidas guardadas."))
        case .confirmUpdate(let version):
            Copy(title: String(localized: "Actualizar a Unbound \(version)"),
                 message: String(localized: "Se descarga y Unbound se cierra y se vuelve a abrir. Si Steam está abierto, también se cierra."))
        case .menu, .opening, .storeOptions:
            Copy(title: "Unbound", message: nil)  // drawn elsewhere
        }
    }

    /// The installer an option of the installers panel stands for.
    private func installer(for option: DialogOption) -> InstallerFile? {
        guard case .installer(let i) = option, case .addGame(let installers) = dialog.kind,
              installers.indices.contains(i) else { return nil }
        return installers[i]
    }

    private func icon(for option: DialogOption) -> ImageResource? {
        option == .openSteam ? .iconPlay : nil
    }

    private func label(for option: DialogOption) -> Text {
        Text(labelKey(for: option))
    }

    private func labelKey(for option: DialogOption) -> LocalizedStringKey {
        switch option {
        case .home: "Inicio"
        case .library: "Biblioteca"
        case .directX12: "DirectX 12"
        case .update: "Actualizar"
        case .openSteam: "Abrir Steam"
        case .closeSteam: "Cerrar Steam"
        case .quit: "Salir de Unbound"
        case .playAnyway:
            if case .antiCheat = dialog.kind { "Intentar igualmente" } else { "Jugar igualmente" }
        case .cancel: "Cancelar"
        case .back: "Volver"
        case .restartSteam: "Reiniciar Steam"
        case .closeAnyway: "Cerrar igualmente"
        case .installer: "Instalador"  // drawn with its name and size instead
        case .chooseFile: "Elegir otro archivo…"
        case .uninstall: "Desinstalar"
        }
    }
}

/// What an open dialog looks like: the opening screen (only the game's art), the control-center
/// menu over the dimmed art, or a small centred panel. Steam's small menu is drawn by the Library.
struct DialogLayer: View {
    @Environment(ConsoleModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            if let dialog = model.navigator.dialog {
                switch dialog.kind {
                case .opening(let id):
                    LaunchView(item: model.item(id))
                        .transition(.opacity.animation(.easeOut(duration: 0.3)))
                case .menu:
                    scrim
                    // A short rise: 24 pt, not the window's height.
                    ControlCenterView(dialog: dialog)
                        .transition(reduceMotion ? .opacity : .offset(y: 24).combined(with: .opacity))
                        .frame(maxHeight: .infinity, alignment: .bottom)
                case .storeOptions:
                    EmptyView()
                default:
                    scrim
                    DialogView(dialog: dialog)
                        .transition(reduceMotion ? .opacity : .scale(scale: 0.96).combined(with: .offset(y: 8)).combined(with: .opacity))
                }
            }
        }
        .animation(.timingCurve(0.23, 1, 0.32, 1, duration: 0.24), value: model.navigator.dialog?.kind)
    }

    private var scrim: some View {
        Color.black.opacity(0.55)
            .ignoresSafeArea()
            .transition(.opacity)
            .onTapGesture { model.handle(.back) }
    }
}
