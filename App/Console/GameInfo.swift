import SwiftUI
import UnboundCore

/// The anti-cheat line, shown on the game page.
struct AntiCheatWarning: View {
    var body: some View {
        Label {
            Text("Parece usar antitrampas: probablemente no funcione en Mac.")
        } icon: {
            Image(.iconAlert).resizable().frame(width: 16, height: 16)
        }
        .font(.system(size: 13, weight: .medium))
        .foregroundStyle(Color.consoleWarning)
    }
}

// MARK: - Figures

/// Playtime, size on disk and last played, as in the game page mockup: big number, small unit.
struct GameStats: View {
    let item: LibraryItem

    var body: some View {
        HStack(alignment: .top, spacing: 46) {
            stat("Jugado", StatFormat.playtime(item.playtimeMinutes))
            stat("En disco", StatFormat.size(item.sizeOnDisk))
            stat("Última vez", StatFormat.lastPlayed(item.lastPlayed))
        }
    }

    private func stat(_ title: LocalizedStringKey, _ parts: [StatFormat.Part]) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .textCase(.uppercase)
                .font(.system(size: 10.5, weight: .bold))
                .tracking(0.74)
                .foregroundStyle(Color.consoleMute)
            parts.reduce(Text(verbatim: "")) { text, part in
                text
                    + Text(verbatim: part.value).font(.system(size: 30, weight: .heavy)).foregroundColor(.consoleInk)
                    + Text(verbatim: part.unit.map { "\u{2009}\($0)\u{2009}" } ?? "").font(.system(size: 13, weight: .heavy)).foregroundColor(.consoleInk)
            }
            .tracking(-0.3)
            .monospacedDigit()
            .lineLimit(1)
        }
        .accessibilityElement(children: .combine)
    }
}

enum StatFormat {
    struct Part {
        var value: String
        var unit: String?
    }

    static let dash = [Part(value: "–")]

    static func playtime(_ minutes: Int?) -> [Part] {
        guard let minutes, minutes > 0 else { return dash }
        let hours = minutes / 60, rest = minutes % 60
        var parts: [Part] = []
        if hours > 0 { parts.append(Part(value: hours.formatted(), unit: "h")) }
        if rest > 0 || hours == 0 { parts.append(Part(value: "\(rest)", unit: "min")) }
        return parts
    }

    /// How long ago, as a number and its unit ("3" "días"); the label above already says "Última vez".
    static func lastPlayed(_ date: Date?, now: Date = .now) -> [Part] {
        guard let date else { return dash }
        let formatter = DateComponentsFormatter()
        formatter.unitsStyle = .full
        formatter.maximumUnitCount = 1
        formatter.allowedUnits = [.year, .month, .weekOfMonth, .day, .hour, .minute]
        guard let text = formatter.string(from: max(now.timeIntervalSince(date), 60)) else { return dash }
        guard let space = text.firstIndex(where: \.isWhitespace), text[..<space].allSatisfy(\.isNumber) else {
            return [Part(value: text)]
        }
        return [Part(value: String(text[..<space]), unit: String(text[text.index(after: space)...]))]
    }

    /// Binary units, like Steam, so both apps show the same figure.
    static func size(_ bytes: Int64) -> [Part] {
        guard bytes > 0 else { return dash }
        let text = ByteCountFormatter.string(fromByteCount: bytes, countStyle: .memory)
        guard let space = text.lastIndex(where: \.isWhitespace) else { return [Part(value: text)] }
        return [Part(value: String(text[..<space]), unit: String(text[text.index(after: space)...]))]
    }
}

// MARK: - Buttons

/// Translucent until focused; focused turns white with dark text. Squeezes on press.
struct ConsoleButtonStyle: ButtonStyle {
    enum Shape { case capsule, circle }

    let focused: Bool
    let shape: Shape

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(focused ? Color.consoleBackground : Color.consoleInk)
            .background { background }
            .contentShape(shapeView)
            .scaleEffect(reduceMotion ? 1 : (configuration.isPressed ? 0.97 : (focused ? 1.04 : 1)))
            .shadow(color: .black.opacity(focused ? 0.4 : 0), radius: 12, y: 8)
            .animation(.easeOut(duration: 0.12), value: focused)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }

    private var shapeView: AnyShape {
        shape == .capsule ? AnyShape(Capsule()) : AnyShape(Circle())
    }

    @ViewBuilder
    private var background: some View {
        if focused {
            shapeView.fill(Color.consoleInk)
        } else {
            shapeView.fill(.ultraThinMaterial)
                .overlay(shapeView.fill(.white.opacity(shape == .capsule ? 0.18 : 0.14)))
                .overlay(shapeView.stroke(Color.consoleLine, lineWidth: 0.5))
        }
    }
}
