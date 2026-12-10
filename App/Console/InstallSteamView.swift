import SwiftUI
import UnboundCore

/// Covers the window while Steam installs: one bar for the whole job and a plain line per step.
/// On failure, one sentence and two choices.
struct InstallSteamView: View {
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
                if model.installFailed {
                    failed
                } else {
                    progress
                }
            }
            .frame(width: 380)
        }
        .ignoresSafeArea()
    }

    private var progress: some View {
        let step = model.installStep ?? .preparing(0)
        return VStack(spacing: 14) {
            Text(title(for: step))
                .font(.system(size: 20, weight: .semibold))
                .foregroundStyle(Color.consoleInk)
                .contentTransition(.opacity)
                .animation(.easeOut(duration: 0.2), value: title(for: step))
            ProgressView(value: fraction(for: step))
                .progressViewStyle(.linear)
                .tint(Color.consoleInk)
                .animation(.easeOut(duration: 0.3), value: fraction(for: step))
            Text("Puede tardar unos minutos.")
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(Color.consoleMute)
        }
    }

    private var failed: some View {
        VStack(spacing: 20) {
            Text("No se pudo instalar Steam.")
                .font(.system(size: 20, weight: .semibold))
                .foregroundStyle(Color.consoleInk)
            HStack(spacing: 12) {
                choice("Reintentar", focused: model.installRetryFocused) { model.chooseInstallOption(retry: true) }
                choice("Volver", focused: !model.installRetryFocused) { model.chooseInstallOption(retry: false) }
            }
        }
    }

    private func choice(_ title: LocalizedStringKey, focused: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 15, weight: .bold))
                .padding(.horizontal, 28)
                .frame(minWidth: 140, minHeight: 46)
        }
        .buttonStyle(ConsoleButtonStyle(focused: focused, shape: .capsule))
    }

    private func title(for step: SteamInstallStep) -> LocalizedStringKey {
        switch step {
        case .preparing: "Preparando…"
        case .creatingBottle: "Preparando Steam…"
        case .downloadingSteam: "Descargando Steam…"
        case .installingSteam: "Instalando Steam…"
        }
    }

    /// One bar for the whole install, so it never runs backwards between steps.
    private func fraction(for step: SteamInstallStep) -> Double {
        switch step {
        case .preparing(let p): 0.5 * p
        case .creatingBottle: 0.55
        case .downloadingSteam(let p): 0.6 + 0.3 * p
        case .installingSteam: 0.95
        }
    }
}
