import SwiftUI
import UnboundCore

/// Tabs between the LB and RB glyphs on the left, controller and clock on the right.
/// Leaves room on the left for the window buttons.
struct TopBar: View {
    @Environment(ConsoleModel.self) private var model

    var body: some View {
        HStack(spacing: 0) {
            HStack(spacing: 18) {
                ButtonGlyphView(glyph: model.input.glyph(for: .previousSection))
                    .foregroundStyle(.white.opacity(0.55))
                ForEach(ConsoleSection.allCases, id: \.self) { section in
                    tab(section)
                }
                ButtonGlyphView(glyph: model.input.glyph(for: .nextSection))
                    .foregroundStyle(.white.opacity(0.55))
            }
            Spacer(minLength: 24)
            HStack(spacing: 14) {
                if model.input.controllerConnected {
                    Image(.iconController)
                        .renderingMode(.template)
                        .resizable()
                        .frame(width: 20, height: 20)
                        .foregroundStyle(.white.opacity(0.7))
                        .accessibilityLabel("Mando conectado")
                }
                TimelineView(.everyMinute) { context in
                    Text(context.date, format: .dateTime.hour().minute())
                        .font(.system(size: 15, weight: .medium))
                        .monospacedDigit()
                        .foregroundStyle(.white.opacity(0.85))
                }
            }
        }
        .padding(.leading, 84)
        .padding(.trailing, 32)
        .frame(height: 52)
    }

    private func tab(_ section: ConsoleSection) -> some View {
        let selected = model.navigator.section == section
        return Button {
            model.select(section)
        } label: {
            Text(section.title)
                .font(.system(size: 15, weight: .medium))
                .foregroundStyle(.white.opacity(selected ? 1 : 0.55))
                .padding(.horizontal, 12)
                .frame(height: 30)
                .background {
                    if selected {
                        Capsule().fill(.white.opacity(0.14))
                            .overlay(Capsule().strokeBorder(.white.opacity(0.16), lineWidth: 0.5))
                    }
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
