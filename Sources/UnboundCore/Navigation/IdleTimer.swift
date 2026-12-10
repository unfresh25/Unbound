import Foundation

/// Decides when the home trailer starts after the user has been idle.
/// The app calls `tick` once per second, `noteInput` on any input and
/// `trailerEnded` when the video finishes.
public struct IdleTimer: Sendable, Equatable {
    public static let delay: TimeInterval = 30

    public private(set) var isPlaying = false
    private var idleSince: Date

    public init(now: Date) {
        idleSince = now
    }

    public mutating func noteInput(at date: Date) {
        restart(at: date)
    }

    public mutating func trailerEnded(at date: Date) {
        restart(at: date)
    }

    /// Returns `true` exactly when the trailer starts playing.
    public mutating func tick(at date: Date, eligible: Bool) -> Bool {
        guard eligible else {
            restart(at: date)
            return false
        }
        guard !isPlaying, date.timeIntervalSince(idleSince) >= Self.delay else { return false }
        isPlaying = true
        return true
    }

    private mutating func restart(at date: Date) {
        isPlaying = false
        idleSince = date
    }
}
