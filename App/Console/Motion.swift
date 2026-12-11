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

extension EnvironmentValues {
    /// The console window's height, for moving things off its nearest edge.
    @Entry var consoleHeight: CGFloat = 800
}

/// While a game opens, a block of the interface leaves by the edge nearest to it: one whose
/// centre is in the top half rises off the top, one in the bottom half sinks off the bottom.
/// The backdrop stays. If the opening is cancelled or fails, it comes back the same way.
/// With Reduce Motion it only fades.
private struct LeavesForLaunch: ViewModifier {
    @Environment(ConsoleModel.self) private var model
    @Environment(\.consoleHeight) private var height
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        let launching = if case .opening = model.navigator.dialog?.kind { true } else { false }
        let slide = launching && !reduceMotion
        content
            .visualEffect { [slide, height] effect, proxy in
                let frame = proxy.frame(in: .global)
                let dy: CGFloat = slide ? (frame.midY < height / 2 ? -frame.maxY : height - frame.minY) : 0
                return effect.offset(y: dy)
            }
            .opacity(launching ? 0 : 1)
            .animation(reduceMotion ? .easeOut(duration: 0.18) : .console(launching ? 0.36 : 0.42), value: launching)
    }
}

extension View {
    func leavesForLaunch() -> some View {
        modifier(LeavesForLaunch())
    }
}
