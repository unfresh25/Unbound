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

/// What Unbound keeps on its own: favorites and recent sessions. Everything else comes from Steam.
public struct LibraryState: Codable, Sendable, Equatable {
    public static let maxSessions = 200

    public var favorites: Set<String> = []
    public var sessions: [PlaySession] = []

    public init() {}

    public mutating func toggleFavorite(_ id: String) {
        if favorites.remove(id) == nil { favorites.insert(id) }
    }

    public mutating func record(_ s: PlaySession) {
        sessions.append(s)
        if sessions.count > Self.maxSessions {
            sessions.sort { $0.start < $1.start }
            sessions.removeFirst(sessions.count - Self.maxSessions)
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
