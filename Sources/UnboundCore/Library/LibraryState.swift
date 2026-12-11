import Foundation

/// One run of a game that Unbound launched and watched until it closed.
public struct PlaySession: Codable, Sendable, Equatable {
    public var itemID: String
    public var start: Date
    public var end: Date

    public init(itemID: String, start: Date, end: Date) {
        self.itemID = itemID
        self.start = start
        self.end = end
    }
}

/// Play that is no longer in the list of sessions.
public struct PastPlay: Codable, Sendable, Equatable {
    public var seconds: TimeInterval
    public var lastStart: Date
}

/// What Unbound keeps on its own: favorites, hidden games, recent sessions, and which games
/// installed in both Steams should play their Windows copy. Everything else comes from Steam.
public struct LibraryState: Codable, Sendable, Equatable {
    public static let maxSessions = 200

    public var favorites: Set<String> = []
    public var sessions: [PlaySession] = []
    /// App ids whose Windows copy is shown instead of the Mac one.
    public var preferWindows: Set<Int> = []
    /// Games the owner took out of Home.
    public var hidden: Set<String> = []
    /// What Mac apps and Windows games from outside Steam were played in sessions already dropped
    /// from `sessions`: nobody else keeps it.
    public private(set) var pastPlay: [String: PastPlay] = [:]

    public init() {}

    /// Files written by older versions lack newer keys; missing ones keep their defaults.
    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        favorites = try c.decodeIfPresent(Set<String>.self, forKey: .favorites) ?? []
        sessions = try c.decodeIfPresent([PlaySession].self, forKey: .sessions) ?? []
        preferWindows = try c.decodeIfPresent(Set<Int>.self, forKey: .preferWindows) ?? []
        hidden = try c.decodeIfPresent(Set<String>.self, forKey: .hidden) ?? []
        pastPlay = try c.decodeIfPresent([String: PastPlay].self, forKey: .pastPlay) ?? [:]
    }

    public mutating func toggleFavorite(_ id: String) {
        if favorites.remove(id) == nil { favorites.insert(id) }
    }

    /// For a game with more than one id: a favorite under any of them is unmarked under all;
    /// otherwise `id` becomes the favorite.
    public mutating func toggleFavorite(_ id: String, aliases: [String]) {
        let all = Set(aliases + [id])
        if favorites.isDisjoint(with: all) {
            favorites.insert(id)
        } else {
            favorites.subtract(all)
        }
    }

    public mutating func togglePreferWindows(_ appID: Int) {
        if preferWindows.remove(appID) == nil { preferWindows.insert(appID) }
    }

    public mutating func toggleHidden(_ id: String) {
        if hidden.remove(id) == nil { hidden.insert(id) }
    }

    public mutating func record(_ s: PlaySession) {
        sessions.append(s)
        if sessions.count > Self.maxSessions {
            sessions.sort { $0.start < $1.start }
            let dropped = sessions.prefix(sessions.count - Self.maxSessions)
            for old in dropped where LibraryItem.isTrackedByUnbound(old.itemID) {
                var past = pastPlay[old.itemID] ?? PastPlay(seconds: 0, lastStart: old.start)
                past.seconds += old.end.timeIntervalSince(old.start)
                past.lastStart = max(past.lastStart, old.start)
                pastPlay[old.itemID] = past
            }
            sessions.removeFirst(dropped.count)
        }
    }
}

public struct LibraryStateStore: Sendable {
    private let file: URL

    public init(paths: AppPaths) {
        file = paths.libraryState
    }

    /// A missing or unreadable file gives an empty state instead of an error.
    public func load() -> LibraryState {
        guard let data = try? Data(contentsOf: file),
              let state = try? JSONDecoder().decode(LibraryState.self, from: data) else { return LibraryState() }
        return state
    }

    public func save(_ s: LibraryState) throws {
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(s).write(to: file, options: .atomic)
    }
}
