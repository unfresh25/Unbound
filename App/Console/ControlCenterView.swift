import SwiftUI
import UnboundCore

/// The "+" menu: a bar that rises from the bottom over the dimmed art, with Unbound on the left
/// and large square buttons on the right: Inicio, Biblioteca, DirectX 12 (until D3DMetal is there),
/// Actualizar (when there's a newer Unbound), Salir de Unbound.
struct ControlCenterView: View {
    let dialog: Dialog

    @Environment(ConsoleModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var highlightSpace
    @State private var shown = false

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

            Spacer(minLength: 0)

            HStack(alignment: .top, spacing: 20) {
                ForEach(Array(dialog.options.enumerated()), id: \.offset) { i, option in
                    tile(option, index: i)
                        .entrance(shown, order: i + 1, rise: 14, gap: 0.04)
                }
            }
            // One white square, sliding from button to button (jumping, with Reduce Motion).
            .animation(reduceMotion ? nil : .console(0.28), value: dialog.focused)
        }
        .padding(.horizontal, 56)
        .padding(.top, 72)
        .padding(.bottom, 88)  // room for the focused name and the hints under the buttons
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
        .onAppear { shown = true }
    }

    private func tile(_ option: DialogOption, index: Int) -> some View {
        let focused = dialog.focused == index
        let shape = RoundedRectangle(cornerRadius: 18, style: .continuous)
        return Button {
            model.focusDialog(index)
            model.handle(.confirm)
        } label: {
            ZStack {
                    shape.fill(.white.opacity(0.08))
                        .overlay(shape.strokeBorder(Color.consoleLine, lineWidth: 0.5))
                    if focused {
                        shape.fill(Color.consoleInk)
                            .shadow(color: .black.opacity(0.5), radius: 4, y: 3)
                            .matchedGeometryEffect(id: "highlight", in: highlightSpace)
                    }
                    if let icon = icon(for: option) {
                        Image(icon)
                            .resizable()
                            .frame(width: 30, height: 30)
                            .foregroundStyle(focused ? Color.consoleBackground : Color.consoleInk)
                    }
                }
            .frame(width: Self.button, height: Self.button)
            .scaleEffect(focused && !reduceMotion ? 1.06 : 1)
            // The name hangs under the button without taking layout space, so the gaps stay even.
            .overlay(alignment: .bottom) {
                label(for: option)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Color.consoleInk)
                    .fixedSize()
                    .offset(y: 28)
                    .opacity(focused ? 1 : 0)
            }
            .contentShape(Rectangle())
            .animation(.timingCurve(0.23, 1, 0.32, 1, duration: reduceMotion ? 0.12 : 0.18), value: focused)
        }
        .buttonStyle(PressStyle())
        .accessibilityLabel(label(for: option))
        .accessibilityAddTraits(focused ? .isSelected : [])
    }

    private func icon(for option: DialogOption) -> ImageResource? {
        switch option {
        case .home: .iconHome
        case .library: .iconLibrary
        case .directX12: .iconCube
        case .update: .iconDownload
        case .quit: .iconQuit
        default: nil
        }
    }

    private func label(for option: DialogOption) -> Text {
        switch option {
        case .home: Text("Inicio")
        case .library: Text("Biblioteca")
        case .directX12: Text("DirectX 12")
        case .update: Text("Actualizar")
        case .quit: Text("Salir de Unbound")
        default: Text(verbatim: "")
        }
    }
}
