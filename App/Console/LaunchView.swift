import SwiftUI
import UnboundCore

/// While a game opens: only its art, full screen, breathing very slowly, and a small spinner.
/// No bar, tabs, row or hints. B still cancels (handled by the navigator's `.opening` dialog).
struct LaunchView: View {
    let item: LibraryItem?

    @Environment(ConsoleModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var breathing = false

    var body: some View {
        ZStack(alignment: .bottomTrailing) {
            Color.consoleBackground
            Color.clear
                .overlay {
                    if let item {
                        ArtworkImage(kind: .hero, item: item) {
                            PaletteGradient(item: item, source: .capsule) { color in
                                RadialGradient(
                                    stops: [
                                        .init(color: color, location: 0),
                                        .init(color: color.darkened(0.55), location: 0.62),
                                        .init(color: .consoleBackground, location: 1),
                                    ],
                                    center: UnitPoint(x: 0.5, y: 0.45), startRadius: 0, endRadius: 1100
                                )
                            }
                        }
                    } else {
                        Color.neutralArtGradient
                    }
                }
                .scaleEffect(breathing ? 1.04 : 1)
                .clipped()

            // A soft vignette so the spinner reads over any art.
            RadialGradient(
                stops: [
                    .init(color: .clear, location: 0.55),
                    .init(color: .black.opacity(0.45), location: 1),
                ],
                center: .center, startRadius: 0, endRadius: 1200
            )

            ProgressView()
                .controlSize(.small)
                .tint(.white)
                .frame(width: 22, height: 22)
                .padding(.trailing, 30)
                .padding(.bottom, 30)
        }
        .ignoresSafeArea()
        // A click cancels, like B: the game keeps opening in Steam, but Unbound comes back.
        .contentShape(Rectangle())
        .onTapGesture { model.handle(.back) }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(item.map { String(localized: "Abriendo \($0.name)…") } ?? "")
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.easeInOut(duration: 6).repeatForever(autoreverses: true)) { breathing = true }
        }
    }
}
