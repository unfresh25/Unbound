import Foundation

/// A Windows game Unbound installed into a bottle of its own. Kept in `Bottles/<id>/game.json`:
/// the bottle belongs to the game, and deleting it uninstalls the game.
public struct WindowsGame: Codable, Sendable, Equatable {
    public var name: String
    /// Relative to the bottle's `drive_c`, with `/` between folders.
    public var exe: String
    /// The game's folder, relative to `drive_c`: what Ver archivos opens and how its processes are told apart.
    public var folder: String
    public var arguments: [String]
    public var gogID: String?
    /// The same game in the Steam store, for its artwork, genres and trailer.
    public var steamAppID: Int?
    /// Whether the Steam store was asked for it (an offline attempt doesn't count).
    public var artSearched: Bool
    public var installedAt: Date

    public init(name: String, exe: String, folder: String, arguments: [String] = [], gogID: String? = nil,
                steamAppID: Int? = nil, artSearched: Bool = false, installedAt: Date) {
        self.name = name
        self.exe = exe
        self.folder = folder
        self.arguments = arguments
        self.gogID = gogID
        self.steamAppID = steamAppID
        self.artSearched = artSearched
        self.installedAt = installedAt
    }
}

public struct InstalledGame: Sendable, Equatable {
    public var bottleID: String
    public var game: WindowsGame

    public init(bottleID: String, game: WindowsGame) {
        self.bottleID = bottleID
        self.game = game
    }
}

/// Reads and writes the games kept in the bottles. A bottle with an `installing` file is one
/// whose install hasn't finished: it's no game yet, and is removed if Unbound finds it later.
public struct WindowsGameStore: Sendable {
    static let fileName = "game.json"
    static let installingName = "installing"

    private let paths: AppPaths

    public init(paths: AppPaths) {
        self.paths = paths
    }

    public func all() -> [InstalledGame] {
        bottleIDs().compactMap { id in
            guard !isInstalling(id),
                  let data = try? Data(contentsOf: paths.bottle(id).appending(path: Self.fileName)),
                  let game = try? Self.decoder.decode(WindowsGame.self, from: data) else { return nil }
            return InstalledGame(bottleID: id, game: game)
        }
        .sorted { $0.game.installedAt < $1.game.installedAt }
    }

    public func save(_ game: WindowsGame, bottleID: String) throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(game).write(to: paths.bottle(bottleID).appending(path: Self.fileName), options: .atomic)
    }

    public func markInstalling(_ bottleID: String) throws {
        try Data().write(to: paths.bottle(bottleID).appending(path: Self.installingName))
    }

    public func clearInstalling(_ bottleID: String) throws {
        try FileManager.default.removeItem(at: paths.bottle(bottleID).appending(path: Self.installingName))
    }

    /// Whether the bottle holds a game, installed or being installed.
    public func isGameBottle(_ bottleID: String) -> Bool {
        isInstalling(bottleID)
            || FileManager.default.fileExists(atPath: paths.bottle(bottleID).appending(path: Self.fileName).path)
    }

    /// Bottles whose install never finished.
    public func unfinished() -> [String] {
        bottleIDs().filter(isInstalling)
    }

    public func driveC(_ bottleID: String) -> URL {
        paths.bottle(bottleID).appending(path: "drive_c")
    }

    /// `Games/The Last Spell` → `C:\Games\The Last Spell`.
    public static func windowsPath(_ relative: String) -> String {
        #"C:\"# + relative.split(separator: "/").joined(separator: #"\"#)
    }

    private func isInstalling(_ id: String) -> Bool {
        FileManager.default.fileExists(atPath: paths.bottle(id).appending(path: Self.installingName).path)
    }

    private func bottleIDs() -> [String] {
        ((try? FileManager.default.contentsOfDirectory(atPath: paths.bottles.path)) ?? []).filter { !$0.hasPrefix(".") }
    }

    private static let decoder = JSONDecoder()
}
