import SwiftUI
import UnboundCore

/// The console window: the current section full-bleed, the tab bar on top and the
/// button hints at the bottom right. Keyboard input goes through the same actions as the controller.
struct ConsoleRootView: View {
    @Environment(ConsoleModel.self) private var model
    @FocusState private var focused: Bool

    var body: some View {
        ZStack {
            Color.consoleBackground
            section
        }
        .overlay(alignment: .top) { TopBar() }
        .overlay(alignment: .bottomTrailing) {
            HintBar()
                .padding(.trailing, 32)
                .padding(.bottom, 20)
        }
        .ignoresSafeArea()
        .preferredColorScheme(.dark)
        .focusable()
        .focusEffectDisabled()
        .focused($focused)
        .onKeyPress { press in
            guard let action = model.input.keyboardAction(for: press) else { return .ignored }
            model.handle(action)
            return .handled
        }
        .onAppear { focused = true }
        .task { await model.start() }
    }

    @ViewBuilder
    private var section: some View {
        // Home, Games and Add replace this as they're built.
        Text(model.navigator.section.title)
            .font(.system(size: 20, weight: .medium))
            .foregroundStyle(.white.opacity(0.35))
    }
}

extension Color {
    /// #0A0B0E, the console's ground.
    static let consoleBackground = Color(red: 10 / 255, green: 11 / 255, blue: 14 / 255)
}
