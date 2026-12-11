import SwiftUI
import UnboundCore

/// While a game opens: the interface has left by its nearest edges (`leavesForLaunch()`) and the
/// backdrop stays as it was. Only a small spinner shows, bottom right. A click anywhere cancels,
/// like B (the navigator's `.opening` dialog handles both).
struct LaunchView: View {
    let item: LibraryItem?

    @Environment(ConsoleModel.self) private var model
    @State private var spinning = false

    var body: some View {
        ZStack(alignment: .bottomTrailing) {
            Color.clear
            ProgressView()
                .controlSize(.small)
                .tint(.white)
                .frame(width: 22, height: 22)
                .padding(.trailing, 30)
                .padding(.bottom, 30)
                .opacity(spinning ? 1 : 0)
                .animation(.easeOut(duration: 0.2).delay(0.15), value: spinning)
        }
        .ignoresSafeArea()
        // A click cancels, like B: the game keeps opening in Steam, but Unbound comes back.
        .contentShape(Rectangle())
        .onTapGesture { model.handle(.back) }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("Abriendo \(item?.name ?? String(localized: "el juego"))…"))
        .onAppear { spinning = true }
    }
}
