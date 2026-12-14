import SwiftUI
import UnboundCore

/// The first-launch setup and the D3DMetal guide: one sentence about where things are, what it
/// means, and the choices in a row, over the plain backdrop.
struct SetupView: View {
    @Environment(ConsoleModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            Color.consoleBackground
            Color.neutralArtGradient
            if let content {
                VStack(spacing: 0) {
                    Image(content.icon)
                        .resizable()
                        .frame(width: 40, height: 40)
                        .foregroundStyle(Color.consoleSoft)
                        .accessibilityHidden(true)
                    Text(content.title)
                        .font(.system(size: 32, weight: .medium))
                        .tracking(-0.5)
                        .foregroundStyle(Color.consoleInk)
                        .padding(.top, 24)
                    Text(content.detail)
                        .font(.system(size: 17, weight: .medium))
                        .lineSpacing(4)
                        .foregroundStyle(Color.consoleSoft)
                        .padding(.top, 12)
                    if let note = content.note {
                        Text(note)
                            .font(.system(size: 13, weight: .medium))
                            .lineSpacing(2)
                            .foregroundStyle(Color.consoleMute)
                            .padding(.top, 12)
                    }
                    footer(content)
                        .frame(height: 50)
                        .padding(.top, 36)
                }
                .multilineTextAlignment(.center)
                .frame(width: 620)
                .id(content.id)
                .transition(stepTransition)
            }
        }
        .animation(.console(0.36), value: content?.id)
        .ignoresSafeArea()
    }

    /// The next step rises as the last one fades; with Reduce Motion they only fade.
    private var stepTransition: AnyTransition {
        .asymmetric(
            insertion: reduceMotion ? .opacity : .offset(y: 18).combined(with: .opacity),
            removal: .opacity.animation(.easeOut(duration: 0.12)))
    }

    @ViewBuilder
    private func footer(_ content: Content) -> some View {
        switch content.footer {
        case .progress(let value):
            ProgressView(value: value)
                .progressViewStyle(.linear)
                .tint(Color.consoleInk)
                .frame(width: 380)
                .animation(.easeOut(duration: 0.3), value: value)
        case .working:
            ProgressView()
                .progressViewStyle(.linear)
                .tint(Color.consoleInk)
                .frame(width: 380)
        case .options(let titles, let focused):
            HStack(spacing: 12) {
                ForEach(Array(titles.enumerated()), id: \.offset) { i, title in
                    Button { model.chooseSetupOption(i) } label: {
                        Text(title)
                            .font(.system(size: 15, weight: .bold))
                            .padding(.horizontal, 26)
                            .frame(minWidth: 140, minHeight: 46)
                    }
                    .buttonStyle(ConsoleButtonStyle(focused: focused == i, shape: .capsule))
                    .accessibilityAddTraits(focused == i ? .isSelected : [])
                }
            }
            .fixedSize()
        }
    }

    // MARK: - Words

    private enum Footer {
        case progress(Double)
        case working
        case options([LocalizedStringKey], focused: Int)
    }

    private struct Content {
        /// Stays the same while only the progress or the focus changes.
        let id: String
        var icon: ImageResource = .iconDownload
        let title: LocalizedStringKey
        let detail: LocalizedStringKey
        var note: LocalizedStringKey?
        let footer: Footer
    }

    private var content: Content? {
        if let guide = model.setup.guide { return content(for: guide) }
        return model.setup.screen.flatMap { content(for: $0) }
    }

    private func content(for screen: SetupScreen) -> Content? {
        let options = Footer.options(screen.options.map(title(for:)), focused: screen.focused)
        switch screen.step {
        case .welcome:
            return Content(id: "welcome", icon: .iconController, title: "Te damos la bienvenida a Unbound",
                           detail: "Tus juegos de Windows y de Mac, en un solo sitio. Primero hay que descargar Wine, que es lo que abre los de Windows.",
                           note: screen.rosettaInstalled ? nil : "También se instalará Rosetta, de Apple. Al empezar aceptas su licencia.",
                           footer: options)
        case .rosetta:
            return Content(id: "rosetta", title: "Instalando Rosetta…", detail: "Puede tardar unos minutos.", footer: .working)
        case .runtimes(let value):
            return Content(id: "runtimes", title: "Descargando Wine…", detail: "Puede tardar unos minutos.", footer: .progress(value))
        case .failed(.rosetta):
            return Content(id: "rosetta failed", icon: .iconAlert, title: "No se pudo instalar Rosetta",
                           detail: "Revisa tu conexión e inténtalo otra vez.", footer: options)
        case .failed(.runtimes):
            return Content(id: "runtimes failed", icon: .iconAlert, title: "No se pudo descargar Wine",
                           detail: "Revisa tu conexión e inténtalo otra vez.", footer: options)
        case .d3dMetal:
            return nil
        case .steam:
            return Content(id: "steam", icon: .storeSteam, title: "¿Tienes juegos en Steam?",
                           detail: "Unbound instala el Steam de Windows. Luego inicias sesión en su ventana.", footer: options)
        case .done:
            return Content(id: "done", icon: .iconCheck, title: "Todo listo", detail: doneDetail, footer: options)
        }
    }

    private var doneDetail: LocalizedStringKey {
        if model.steam != nil { return "Inicia sesión en la ventana de Steam y tus juegos aparecerán en Inicio." }
        if model.macSteam != nil { return "Los juegos de tu Steam de Mac ya están en Inicio." }
        return "En la Biblioteca puedes instalar Steam o un juego cuando quieras."
    }

    private func content(for guide: D3DMetalGuide) -> Content {
        let options = Footer.options(guide.options.map(title(for:)), focused: guide.focused)
        switch guide.step {
        case .intro:
            return Content(id: "guide", icon: .iconCube, title: "Juegos de DirectX 12",
                           detail: "Necesitan D3DMetal, que es de Apple y Unbound no puede incluir. Descarga «Evaluation environment for Windows games» con tu cuenta de Apple y Unbound hace el resto.",
                           note: "La licencia de Apple permite usarlo para desarrollar, probar o evaluar juegos.", footer: options)
        case .waitingForDownload:
            return Content(id: "guide download", title: "Esperando la descarga…",
                           detail: "Descarga «Evaluation environment for Windows games» en tu carpeta Descargas. Unbound la abrirá al terminar.",
                           footer: options)
        case .waitingForDisk:
            return Content(id: "guide disk", icon: .iconCube, title: "Acepta la licencia de Apple",
                           detail: "macOS está abriendo el disco. Unbound sigue cuando la aceptes.", footer: options)
        case .copying:
            return Content(id: "guide copying", icon: .iconCube, title: "Copiando D3DMetal…", detail: "Tarda unos segundos.", footer: .working)
        case .installed:
            return Content(id: "guide installed", icon: .iconCheck, title: "DirectX 12 está listo",
                           detail: "Ya puedes borrar la descarga. Si Steam está abierto, Unbound te pedirá reiniciarlo al jugar.", footer: options)
        case .failed:
            return Content(id: "guide failed", icon: .iconAlert, title: "No se pudo copiar D3DMetal",
                           detail: "Comprueba que queda espacio en el disco e inténtalo otra vez.", footer: options)
        }
    }

    private func title(for option: SetupScreen.Option) -> LocalizedStringKey {
        switch option {
        case .start: "Empezar"
        case .retry: "Reintentar"
        case .installSteam: "Instalar Steam"
        case .skip: "Ahora no"
        case .enter: "Entrar"
        }
    }

    private func title(for option: D3DMetalGuide.Option) -> LocalizedStringKey {
        switch option {
        case .openPage: "Abrir la página de Apple"
        case .alreadyDownloaded: "Ya lo descargué"
        case .openDisk: "Abrir el disco otra vez"
        case .retry: "Reintentar"
        case .skip: "Ahora no"
        case .done: "Continuar"
        }
    }
}
