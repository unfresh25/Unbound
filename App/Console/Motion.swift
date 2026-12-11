import SwiftUI

/// The console's one curve for anything the player caused: fast out, gentle settle.
extension Animation {
    static func console(_ duration: Double) -> Animation {
        .timingCurve(0.23, 1, 0.32, 1, duration: duration)
    }
}

/// A part of a screen that comes in on its own when the screen appears: it rises `rise` points
/// and fades in, `order` steps (of `gap` seconds) after the first part. With Reduce Motion it
/// only fades.
private struct Entrance: ViewModifier {
    let shown: Bool
    let order: Int
    let rise: CGFloat
    let gap: Double

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .offset(y: shown || reduceMotion ? 0 : rise)
            .opacity(shown ? 1 : 0)
            .animation(reduceMotion ? .easeOut(duration: 0.18) : .console(0.42).delay(Double(order) * gap), value: shown)
    }
}

extension View {
    func entrance(_ shown: Bool, order: Int, rise: CGFloat = 40, gap: Double = 0.05) -> some View {
        modifier(Entrance(shown: shown, order: order, rise: rise, gap: gap))
    }
}

/// Home's or the Library's interface while a game page is open over it: it sinks 36 points and
/// fades, and comes back the same way when the page closes. With Reduce Motion it only fades.
private struct BehindPage: ViewModifier {
    @Environment(ConsoleModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        let covered = model.navigator.page != nil
        content
            .offset(y: covered && !reduceMotion ? 36 : 0)
            .opacity(covered ? 0 : 1)
            .allowsHitTesting(!covered)
            .animation(reduceMotion ? .easeOut(duration: 0.18) : .console(covered ? 0.24 : 0.38), value: covered)
    }
}

extension View {
    func stepsAsideForPage() -> some View {
        modifier(BehindPage())
    }
}
