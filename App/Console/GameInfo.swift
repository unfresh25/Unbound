import SwiftUI
import UnboundCore

/// Bottom left of Home: the logo, Play and •••, the three figures and the anti-cheat warning.
struct GameInfo: View {
    let item: LibraryItem
    let focus: HomeFocus

    @Environment(ConsoleModel.self) private var model

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ArtworkImage(kind: .logo, item: item, contentMode: .fit) {
                Text(item.name)
                    .font(.system(size: 46, weight: .heavy))
                    .tracking(-0.92)
                    .foregroundStyle(Color.consoleInk)
                    .lineLimit(2)
                    .shadow(color: .black.opacity(0.6), radius: 12, y: 4)
                    .frame(width: 560, alignment: .bottomLeading)
            }
            .frame(maxWidth: 330, maxHeight: 150, alignment: .bottomLeading)
            .shadow(color: .black.opacity(0.65), radius: 11, y: 6)
            .padding(.bottom, 18)

            HStack(spacing: 12) {
                Button {
                    model.focusHome(.play)
                    model.handle(.confirm)
                } label: {
                    Label { Text("Jugar") } icon: { Image(.iconPlay).resizable().frame(width: 16, height: 16) }
                        .labelStyle(.titleAndIcon)
                        .font(.system(size: 15, weight: .bold))
                        .padding(.horizontal, 34)
                        .frame(minWidth: 170, minHeight: 46)
                }
                .buttonStyle(ConsoleButtonStyle(focused: focus == .play, shape: .capsule))

                Button {
                    model.handle(.options)
                } label: {
                    Image(.iconMore).resizable().frame(width: 20, height: 20)
                        .frame(width: 46, height: 46)
                }
                .buttonStyle(ConsoleButtonStyle(focused: focus == .more, shape: .circle))
                .accessibilityLabel("Página del juego")
            }
            .padding(.bottom, 22)

            GameStats(item: item)

            if item.hasAntiCheat {
                AntiCheatWarning()
                    .padding(.top, 14)
            }
        }
        .frame(width: 560, alignment: .leading)
    }
}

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

/// Playtime, last played and size on disk, as in the mockup: big number, small unit.
struct GameStats: View {
    let item: LibraryItem

    var body: some View {
        HStack(alignment: .top, spacing: 34) {
            stat("Tiempo jugado", StatFormat.playtime(item.playtimeMinutes))
            stat("Última vez", StatFormat.lastPlayed(item.lastPlayed))
            stat("En disco", StatFormat.size(item.sizeOnDisk))
        }
    }

    private func stat(_ title: LocalizedStringKey, _ parts: [StatFormat.Part]) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title)
                .textCase(.uppercase)
                .font(.system(size: 11, weight: .bold))
                .tracking(0.66)
                .foregroundStyle(Color.consoleMute)
            parts.reduce(Text(verbatim: "")) { text, part in
                text
                    + Text(verbatim: part.value).font(.system(size: 20, weight: .bold)).foregroundColor(.consoleInk)
                    + Text(verbatim: part.unit.map { "\u{2009}\($0) " } ?? "").font(.system(size: 12, weight: .bold)).foregroundColor(.consoleSoft)
            }
            .monospacedDigit()
        }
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

    static func lastPlayed(_ date: Date?, now: Date = .now) -> [Part] {
        guard let date else { return dash }
        let formatter = RelativeDateTimeFormatter()
        formatter.dateTimeStyle = .named
        formatter.unitsStyle = .short
        return [Part(value: formatter.localizedString(for: date, relativeTo: now))]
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
