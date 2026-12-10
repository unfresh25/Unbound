import Foundation

public enum PlayPhase: Sendable, Equatable {
    case idle
    case opening(itemID: String, since: Date)
    case playing(itemID: String, since: Date)
    case failed(itemID: String)
}

public enum PlayEvent: Sendable, Equatable {
    case started(itemID: String)
    case ended(PlaySession)
    case timedOut(itemID: String)
}

/// Follows one launch: waiting for the game to show up, playing, and back.
/// The caller feeds it observations ("is the game running right now?") and reacts to the events.
public struct PlayTracker: Sendable, Equatable {
    public static let openTimeout: TimeInterval = 60

    public private(set) var phase: PlayPhase = .idle
    /// Whether the "Opening…" panel should show. Hiding it doesn't stop the watch: Steam can't cancel a launch.
    public private(set) var panelVisible = false

    public init() {}

    /// Whether a launch is being watched: opening, or the game is running.
    public var isWatching: Bool {
        switch phase {
        case .opening, .playing: true
        case .idle, .failed: false
        }
    }

    /// Starts watching a launch. Ignored (returns false) while another is still watched:
    /// Steam runs one game at a time, and a second watch would race the first.
    @discardableResult
    public mutating func start(itemID: String, at time: Date) -> Bool {
        guard !isWatching else { return false }
        phase = .opening(itemID: itemID, since: time)
        panelVisible = true
        return true
    }

    public mutating func dismissPanel() {
        panelVisible = false
    }

    public mutating func observe(gameRunning: Bool, at time: Date) -> PlayEvent? {
        switch phase {
        case .idle, .failed:
            return nil
        case .opening(let id, let since):
            if gameRunning {
                phase = .playing(itemID: id, since: time)
                panelVisible = false
                return .started(itemID: id)
            }
            guard time.timeIntervalSince(since) > Self.openTimeout else { return nil }
            if panelVisible {
                phase = .failed(itemID: id)
                return .timedOut(itemID: id)
            }
            phase = .idle  // the player already dismissed the panel; don't bring back an error they closed
            return nil
        case .playing(let id, let since):
            guard !gameRunning else { return nil }
            phase = .idle
            return .ended(PlaySession(itemID: id, start: since, end: time))
        }
    }
}
