import SwiftUI
import UnboundCore

/// Covers the console while a Windows game installs: what is happening and Cancelar; the list of
/// programs when the installer left several; or what went wrong and Volver.
struct InstallGameView: View {
    let screen: GameInstallScreen

    @Environment(ConsoleModel.self) private var model

    var body: some View {
        ZStack {
            Color.consoleBackground
            Color.neutralArtGradient
            VStack(spacing: 18) {
                Image(.iconDownload)
                    .resizable()
                    .frame(width: 34, height: 34)
                    .foregroundStyle(Color.consoleSoft)
                switch screen {
                case .working(let name, let step): working(name: name, step: step)
                case .choosing(let choice, let focused): choosing(choice, focused: focused)
                case .failed(let name, let reason): failed(name: name, reason: reason)
                }
            }
            .frame(width: 460)
        }
        .ignoresSafeArea()
    }

    // MARK: - Working

    private func working(name: String, step: GameInstallStep) -> some View {
        let title = model.gameInstallCancelling ? String(localized: "Cancelando…") : title(for: step, name: name)
        return VStack(spacing: 14) {
            Text(title)
                .font(.system(size: 20, weight: .semibold))
                .foregroundStyle(Color.consoleInk)
                .multilineTextAlignment(.center)
                .contentTransition(.opacity)
                .animation(.easeOut(duration: 0.2), value: title)
            Group {
                if case .preparing(let p) = step {
                    ProgressView(value: p)
                } else {
                    ProgressView()  // the installer doesn't say how far it is
                }
            }
            .progressViewStyle(.linear)
            .tint(Color.consoleInk)
            Text(detail(for: step))
                .multilineTextAlignment(.center)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(Color.consoleMute)
                .monospacedDigit()
            if !model.gameInstallCancelling {
                Button { model.handleGameInstallScreen(.confirm) } label: {
                    Text("Cancelar")
                        .font(.system(size: 15, weight: .bold))
                        .padding(.horizontal, 28)
                        .frame(minWidth: 140, minHeight: 46)
                }
                .buttonStyle(ConsoleButtonStyle(focused: true, shape: .capsule))
                .padding(.top, 10)
            }
        }
    }

    private func title(for step: GameInstallStep, name: String) -> String {
        switch step {
        case .preparing: String(localized: "Preparando…")
        case .creatingBottle: String(localized: "Preparando \(name)…")
        case .installing, .unchanged: String(localized: "Instalando \(name)…")
        case .waitingForInstaller: String(localized: "Sigue los pasos del instalador")
        case .finding: String(localized: "Buscando el juego…")
        }
    }

    private func detail(for step: GameInstallStep) -> String {
        switch step {
        case .installing(let copied?):
            String(localized: "\(copied.formatted(.byteCount(style: .file))) copiados")
        case .unchanged:
            String(localized: "El tamaño de la carpeta lleva al menos 3 minutos sin cambiar. Puedes esperar o cancelar la instalación.")
        case .waitingForInstaller:
            String(localized: "Su ventana está abierta aparte. Unbound sigue cuando termine.")
        default:
            String(localized: "Puede tardar unos minutos.")
        }
    }

    // MARK: - Choosing

    private func choosing(_ choice: PendingGameChoice, focused: Int) -> some View {
        VStack(spacing: 8) {
            Text("¿Cuál es el juego?")
                .font(.system(size: 20, weight: .semibold))
                .foregroundStyle(Color.consoleInk)
            Text("\(choice.name) instaló varios programas.")
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(Color.consoleSoft)
            VStack(spacing: 6) {
                ForEach(Array(choice.candidates.enumerated()), id: \.offset) { i, candidate in
                    row(index: i, focused: focused == i) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(verbatim: (candidate.exe as NSString).lastPathComponent)
                                .font(.system(size: 15, weight: .semibold))
                            Text(verbatim: candidate.folder)
                                .font(.system(size: 11, weight: .medium))
                                .opacity(0.7)
                                .lineLimit(1)
                                .truncationMode(.head)
                        }
                        Spacer(minLength: 12)
                        Text(candidate.bytes.formatted(.byteCount(style: .file)))
                            .font(.system(size: 13, weight: .medium))
                            .monospacedDigit()
                    }
                }
                row(index: choice.candidates.count, focused: focused == choice.candidates.count) {
                    Text("Cancelar")
                        .font(.system(size: 15, weight: .semibold))
                        .frame(maxWidth: .infinity)
                }
            }
            .padding(.top, 12)
        }
    }

    private func row(index: Int, focused: Bool, @ViewBuilder content: () -> some View) -> some View {
        Button {
            model.focusGameInstall(index)
            model.handleGameInstallScreen(.confirm)
        } label: {
            HStack(spacing: 0, content: content)
                .foregroundStyle(focused ? Color.consoleBackground : Color.consoleInk)
                .padding(.horizontal, 14)
                .frame(maxWidth: .infinity, minHeight: 50, alignment: .leading)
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

    // MARK: - Failed

    private func failed(name: String, reason: GameInstallError?) -> some View {
        VStack(spacing: 10) {
            Text("No se pudo instalar \(name)")
                .font(.system(size: 20, weight: .semibold))
                .foregroundStyle(Color.consoleInk)
                .multilineTextAlignment(.center)
            if let message = message(for: reason) {
                Text(message)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(Color.consoleSoft)
                    .multilineTextAlignment(.center)
            }
            Button { model.handleGameInstallScreen(.confirm) } label: {
                Text("Volver")
                    .font(.system(size: 15, weight: .bold))
                    .padding(.horizontal, 28)
                    .frame(minWidth: 140, minHeight: 46)
            }
            .buttonStyle(ConsoleButtonStyle(focused: true, shape: .capsule))
            .padding(.top, 12)
        }
    }

    private func message(for reason: GameInstallError?) -> String? {
        switch reason {
        case .notEnoughSpace(let needed):
            String(localized: "Hacen falta al menos \(needed.formatted(.byteCount(style: .file))) libres.")
        case .installerFailed:
            String(localized: "El instalador terminó con un error.")
        case .noGameFound:
            String(localized: "El instalador no dejó ningún juego.")
        case nil:
            nil
        }
    }
}
