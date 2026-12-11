import SwiftUI
import UnboundCore

/// The "+" menu: a bar that rises from the bottom over the dimmed art, with Unbound on the left
/// and three large square buttons on the right: Inicio, Biblioteca, Salir de Unbound.
struct ControlCenterView: View {
    let dialog: Dialog

    @Environment(ConsoleModel.self) private var model

    static let button: CGFloat = 84

    var body: some View {
        HStack(alignment: .bottom, spacing: 24) {
            VStack(alignment: .leading, spacing: 4) {
                Text(verbatim: "Unbound")
                    .font(.system(size: 28, weight: .medium))
                    .tracking(-0.4)
                    .foregroundStyle(Color.consoleInk)
                Text(model.input.controllerConnected ? "Mando conectado" : "Teclado")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(Color.consoleMute)
            }
            .padding(.bottom, 26)

            Spacer(minLength: 0)

            HStack(alignment: .top, spacing: 20) {
                ForEach(Array(dialog.options.enumerated()), id: \.offset) { i, option in
                    tile(option, index: i)
                }
            }
        }
        .padding(.horizontal, 56)
        .padding(.top, 72)
        .padding(.bottom, 60)  // leaves room for the hints under the buttons
        .frame(maxWidth: .infinity)
        .background {
            LinearGradient(
                stops: [
                    .init(color: .consoleBackground.opacity(0), location: 0),
                    .init(color: .consoleBackground.opacity(0.92), location: 0.35),
                    .init(color: .consoleBackground, location: 1),
                ],
                startPoint: .top, endPoint: .bottom
            )
        }
        .environment(\.colorScheme, .dark)
    }

    private func tile(_ option: DialogOption, index: Int) -> some View {
        let focused = dialog.focused == index
        let shape = RoundedRectangle(cornerRadius: 18, style: .continuous)
        return Button {
            model.focusDialog(index)
            model.handle(.confirm)
        } label: {
            VStack(spacing: 10) {
                ZStack {
                    if focused {
                        shape.fill(Color.consoleInk)
                            .shadow(color: .black.opacity(0.5), radius: 4, y: 3)
                    } else {
                        shape.fill(.white.opacity(0.08))
                            .overlay(shape.strokeBorder(Color.consoleLine, lineWidth: 0.5))
                    }
                    if let icon = icon(for: option) {
                        Image(icon)
                            .resizable()
                            .frame(width: 30, height: 30)
                            .foregroundStyle(focused ? Color.consoleBackground : Color.consoleInk)
                    }
                }
                .frame(width: Self.button, height: Self.button)
                .scaleEffect(focused ? 1.06 : 1)

                label(for: option)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Color.consoleInk)
                    .opacity(focused ? 1 : 0)
                    .fixedSize()
            }
            .contentShape(Rectangle())
            .animation(.timingCurve(0.23, 1, 0.32, 1, duration: 0.18), value: focused)
        }
        .buttonStyle(PressStyle())
        .accessibilityLabel(label(for: option))
        .accessibilityAddTraits(focused ? .isSelected : [])
    }

    private func icon(for option: DialogOption) -> ImageResource? {
        switch option {
        case .home: .iconHome
        case .library: .iconLibrary
        case .quit: .iconQuit
        default: nil
        }
    }

    private func label(for option: DialogOption) -> Text {
        switch option {
        case .home: Text("Inicio")
        case .library: Text("Biblioteca")
        case .quit: Text("Salir de Unbound")
        default: Text(verbatim: "")
        }
    }
}
