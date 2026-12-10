import Foundation

/// Turns an analog stick into discrete moves: one right away, then repeats after a delay while held.
public struct StickRepeater: Sendable {
    private let deadzone: Float
    private let initialDelay: TimeInterval
    private let interval: TimeInterval

    private var direction: ConsoleAction?
    private var nextFire: TimeInterval = 0

    public init(deadzone: Float = 0.5, initialDelay: TimeInterval = 0.35, interval: TimeInterval = 0.12) {
        self.deadzone = deadzone
        self.initialDelay = initialDelay
        self.interval = interval
    }

    /// Whether the stick is held outside the deadzone (the caller keeps polling only then).
    public var isActive: Bool { direction != nil }

    /// `y` is positive up, as GameController reports it.
    public mutating func update(x: Float, y: Float, at time: TimeInterval) -> ConsoleAction? {
        let current: ConsoleAction?
        if max(abs(x), abs(y)) < deadzone {
            current = nil
        } else if abs(x) >= abs(y) {
            current = x > 0 ? .right : .left
        } else {
            current = y > 0 ? .up : .down
        }
        guard let current else {
            direction = nil
            return nil
        }
        if current != direction {
            direction = current
            nextFire = time + initialDelay
            return current
        }
        guard time >= nextFire else { return nil }
        nextFire = time + interval
        return current
    }
}
