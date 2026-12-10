import AppKit
import SwiftUI

/// How a button is drawn in the hint bar: the connected controller's SF Symbol, or a keyboard key.
enum ButtonGlyph: Equatable {
    case symbol(String)
    case key(String)
}

/// The filled variant of an SF Symbol, or the name as given when the filled one doesn't exist.
func filledSymbol(_ name: String) -> String {
    guard !name.hasSuffix(".fill") else { return name }
    let filled = name + ".fill"
    return NSImage(systemSymbolName: filled, accessibilityDescription: nil) != nil ? filled : name
}

/// White, filled shapes like a pad's own buttons; keys are white keycaps with dark text.
struct ButtonGlyphView: View {
    let glyph: ButtonGlyph

    var body: some View {
        switch glyph {
        case .symbol(let name):
            Image(systemName: name)
                .font(.system(size: 18, weight: .regular))
                .foregroundStyle(.white)
        case .key(let label):
            Text(label)
                .font(.system(size: 10.5, weight: .bold))
                .foregroundStyle(Color(red: 10 / 255, green: 11 / 255, blue: 14 / 255))
                .padding(.horizontal, 6)
                .frame(minWidth: 20, minHeight: 20)
                .background {
                    let key = RoundedRectangle(cornerRadius: 5, style: .continuous)
                    key.fill(.white)
                        .overlay(alignment: .bottom) {
                            // Inner bottom shadow: a darker lip along the base of the key.
                            Rectangle().fill(.black.opacity(0.25)).frame(height: 2)
                        }
                        .clipShape(key)
                }
        }
    }
}
