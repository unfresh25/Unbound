import SwiftUI
import UnboundCore

/// Tabs between the LB and RB glyphs on the left, controller and clock on the right.
/// Leaves room on the left for the window buttons.
struct TopBar: View {
    @Environment(ConsoleModel.self) private var model

    var body: some View {
        HStack(spacing: 0) {
            HStack(spacing: 4) {
                ButtonGlyphView(glyph: model.input.glyph(for: .previousSection))
                    .foregroundStyle(Color.consoleMute)
                    .padding(.horizontal, 6)
                ForEach(ConsoleSection.allCases, id: \.self) { section in
                    tab(section)
                }
                ButtonGlyphView(glyph: model.input.glyph(for: .nextSection))
                    .foregroundStyle(Color.consoleMute)
                    .padding(.horizontal, 6)
            }
            Spacer(minLength: 24)
            HStack(spacing: 14) {
                if model.input.controllerConnected {
                    Image(.iconController)
                        .renderingMode(.template)
                        .resizable()
                        .frame(width: 20, height: 20)
                        .foregroundStyle(Color.consoleSoft)
                        .accessibilityLabel("Mando conectado")
                }
                TimelineView(.everyMinute) { context in
                    Text(context.date, format: .dateTime.hour().minute())
                        .font(.system(size: 13, weight: .medium))
                        .monospacedDigit()
                        .foregroundStyle(Color.consoleSoft)
                }
            }
        }
        .padding(.leading, 84)
        .padding(.trailing, 26)
        .frame(height: 56)
    }

    private func tab(_ section: ConsoleSection) -> some View {
        let selected = model.navigator.section == section
        return Button {
            model.select(section)
        } label: {
            Text(section.title)
                .font(.system(size: 13, weight: .semibold))
                .tracking(0.13)
                .foregroundStyle(selected ? Color.consoleInk : Color.consoleMute)
                .padding(.horizontal, 14)
                .frame(height: 28)
                .overlay {
                    if selected { Capsule().strokeBorder(Color.consoleInk, lineWidth: 1.5) }
                }
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

extension ConsoleSection {
    var title: LocalizedStringKey {
        switch self {
        case .home: "Inicio"
        case .games: "Juegos"
        case .add: "Añadir"
        }
    }
}
