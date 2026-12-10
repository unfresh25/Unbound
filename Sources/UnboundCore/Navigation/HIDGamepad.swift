/// Maps a generic HID gamepad (one GameController ignores, such as PDP or HORI Switch pads)
/// to console actions. Buttons go by position, using the common DirectInput layout:
/// 1 left, 2 bottom, 3 right, 4 top, 5/6 shoulders, 9 minus, 10 plus.
public enum HIDGamepad {
    /// `usage` is the HID button usage (1-based).
    public static func action(forButton usage: Int) -> ConsoleAction? {
        switch usage {
        case 2: .confirm
        case 3: .back
        case 4: .options
        case 5: .previousSection
        case 6: .nextSection
        case 10: .menu
        default: nil
        }
    }

    /// A hat switch reports eight directions clockwise from up; values outside its range mean centred.
    /// Diagonals give nothing, so a sloppy press never moves focus two ways.
    public static func action(forHat value: Int, min: Int, max: Int) -> ConsoleAction? {
        guard value >= min, value <= max else { return nil }
        switch value - min {
        case 0: return .up
        case 2: return .right
        case 4: return .down
        case 6: return .left
        default: return nil
        }
    }

    /// Normalises a raw axis value to -1…1 (left/up is -1 in HID).
    public static func axis(_ value: Int, min: Int, max: Int) -> Double {
        guard max > min else { return 0 }
        let unit = Double(value - min) / Double(max - min)
        return Swift.min(1, Swift.max(-1, unit * 2 - 1))
    }
}
