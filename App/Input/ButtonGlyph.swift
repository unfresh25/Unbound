import SwiftUI

/// How a button is drawn in the hint bar: the connected controller's SF Symbol, or a keyboard key.
enum ButtonGlyph: Equatable {
    case symbol(String)
    case key(String)
}

struct ButtonGlyphView: View {
    let glyph: ButtonGlyph

    var body: some View {
        switch glyph {
        case .symbol(let name):
            Image(systemName: name)
                .font(.system(size: 17, weight: .medium))
                .symbolRenderingMode(.hierarchical)
        case .key(let label):
            Text(label)
                .font(.system(size: 11, weight: .semibold, design: .rounded))
                .padding(.horizontal, 6)
                .frame(minWidth: 22, minHeight: 20)
                .background(.white.opacity(0.12), in: RoundedRectangle(cornerRadius: 5, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 5, style: .continuous).strokeBorder(.white.opacity(0.18), lineWidth: 0.5))
        }
    }
}
