import Foundation

/// A game GOG's installer described in its `goggame-<id>.info`.
public struct GOGGame: Sendable, Equatable {
    public var name: String
    /// Relative to `drive_c`, with `/`.
    public var exe: String
    public var folder: String
    public var arguments: [String]
    public var gogID: String

    public init(name: String, exe: String, folder: String, arguments: [String], gogID: String) {
        self.name = name
        self.exe = exe
        self.folder = folder
        self.arguments = arguments
        self.gogID = gogID
    }
}

/// An executable an installer left that could be the game.
public struct GameCandidate: Sendable, Equatable {
    /// Relative to `drive_c`, with `/`.
    public var exe: String
    public var bytes: Int64

    public init(exe: String, bytes: Int64) {
        self.exe = exe
        self.bytes = bytes
    }

    public var folder: String { (exe as NSString).deletingLastPathComponent }
}

public enum GameSearch: Sendable, Equatable {
    case gog(GOGGame)
    /// Biggest first. Empty when the installer left nothing that looks like a game.
    case candidates([GameCandidate])
}

/// Works out which program an installer installed. Never follows links out of the bottle
/// (Wine links the Mac's Documents, Downloads and Desktop into it).
public enum GameFinder {
    /// Every `.exe` under `drive_c` outside `windows`, relative to it.
    public static func executables(in driveC: URL) -> Set<String> {
        Set(files(in: driveC).filter { $0.lowercased().hasSuffix(".exe") })
    }

    public static func find(in driveC: URL, before: Set<String>) -> GameSearch {
        let files = files(in: driveC)
        if let game = files.lazy.filter(isGOGInfo).compactMap({ gogGame(at: $0, in: driveC) }).first {
            return .gog(game)
        }
        let programs = files
            .filter { $0.lowercased().hasSuffix(".exe") && !before.contains($0) && !isHelper($0) }
            .map { GameCandidate(exe: $0, bytes: size(of: driveC.appending(path: $0))) }
        let candidates = programs.filter { $0.bytes > 0 }
            .sorted { $0.bytes != $1.bytes ? $0.bytes > $1.bytes : $0.exe < $1.exe }
        return .candidates(candidates)
    }

    // MARK: - Private

    private static func files(in driveC: URL) -> [String] {
        guard let walker = FileManager.default.enumerator(atPath: driveC.path) else { return [] }
        var found: [String] = []
        while let path = walker.nextObject() as? String {
            if walker.level == 1, path.lowercased() == "windows" {
                walker.skipDescendants()
                continue
            }
            if walker.fileAttributes?[.type] as? FileAttributeType == .typeRegular { found.append(path) }
        }
        return found
    }

    private static func isGOGInfo(_ path: String) -> Bool {
        let name = (path as NSString).lastPathComponent.lowercased()
        return name.hasPrefix("goggame-") && name.hasSuffix(".info")
    }

    private struct Info: Decodable {
        struct Task: Decodable {
            var isPrimary: Bool?
            var type: String?
            var path: String?
            var arguments: String?
        }

        var gameId: String
        var rootGameId: String?
        var name: String
        var playTasks: [Task]?
    }

    /// The base game's info (a DLC's names another game as its root) and its primary task, when
    /// that program is there.
    private static func gogGame(at path: String, in driveC: URL) -> GOGGame? {
        guard let data = try? Data(contentsOf: driveC.appending(path: path)),
              let info = try? JSONDecoder().decode(Info.self, from: data),
              info.rootGameId == nil || info.rootGameId == info.gameId,
              let task = info.playTasks?.first(where: { $0.isPrimary == true && $0.type == "FileTask" }),
              let taskPath = task.path, !taskPath.isEmpty else { return nil }
        let folder = (path as NSString).deletingLastPathComponent
        let exe = ([folder] + taskPath.split(whereSeparator: { $0 == "\\" || $0 == "/" }).map(String.init))
            .filter { !$0.isEmpty }.joined(separator: "/")
        // GOG also leaves a lone copy of the info in its support folder: only the one beside the game counts.
        guard !isHelper(exe), size(of: driveC.appending(path: exe)) > 0 else { return nil }
        let arguments = task.arguments.map { $0.split(separator: " ").map(String.init) } ?? []
        return GOGGame(name: info.name, exe: exe, folder: folder, arguments: arguments, gogID: info.gameId)
    }

    private static let helperFolders: Set<String> = [
        "redist", "_redist", "__redist", "_commonredist", "directx", "__installer", "__support",
        "installshield installation information", "package cache", "temp",
    ]
    private static let helperPrefixes = [
        "unins", "uninstall", "vcredist", "vc_redist", "dxsetup", "dotnet", "ndp", "setup", "install",
        "oalinst", "physx", "ue4prereqsetup", "ue5prereqsetup", "dxwebsetup", "xnafx",
    ]
    private static let helperParts = ["crashhandler", "crashpad", "crashreport"]

    /// Uninstallers, crash reporters and the runtimes games bring along.
    private static func isHelper(_ path: String) -> Bool {
        let parts = path.lowercased().split(separator: "/").map(String.init)
        guard let name = parts.last, name != "quicksfv.exe", name != "createdump.exe" else { return true }
        if parts.first == "programdata" || parts.dropLast().contains(where: helperFolders.contains) { return true }
        return helperPrefixes.contains { name.hasPrefix($0) } || helperParts.contains { name.contains($0) }
    }

    private static func size(of url: URL) -> Int64 {
        Int64((try? url.resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0)
    }
}
