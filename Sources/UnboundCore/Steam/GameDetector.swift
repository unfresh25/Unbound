import Foundation

public enum SteamEnvironmentStatus: Sendable, Equatable {
    case notRunning
    /// Started by Unbound: games will get msync and MoltenVK.
    case unbound
    /// Started some other way (for example by `wineboot` from Windows startup).
    case foreign
}

/// Reads the process list to tell whether a Steam game or Steam itself is running in one bottle.
/// Processes from other prefixes, such as CrossOver's, are never counted.
public enum GameDetector {
    public static func isRunning(installDirName: String, prefix: URL, in processes: [ProcessSnapshot]) -> Bool {
        let needle = #"\steamapps\common\"# + installDirName.lowercased() + #"\"#
        return processes.contains { p in
            belongs(p, to: prefix) && p.arguments.joined(separator: " ").lowercased().contains(needle)
        }
    }

    /// A native Mac game: a process outside Wine whose executable lives in the game's folder.
    /// Mac Steam itself lives elsewhere, so it never counts.
    public static func isRunningNatively(installDir: URL, in processes: [ProcessSnapshot]) -> Bool {
        !nativeExecutables(in: installDir, processes).isEmpty
    }

    /// A Mac app and whatever it starts from inside itself (a launcher, the match). Crash
    /// reporters don't count: some stay open long after the game is gone.
    public static func isAppRunning(_ app: URL, in processes: [ProcessSnapshot]) -> Bool {
        nativeExecutables(in: app, processes).contains { path in
            let name = (path as NSString).lastPathComponent
            return !["crashhandler", "crashpad", "crashreport"].contains { name.contains($0) }
        }
    }

    /// Lowercased executable paths under `folder`, outside Wine.
    private static func nativeExecutables(in folder: URL, _ processes: [ProcessSnapshot]) -> [String] {
        let folder = normalized(folder) + "/"
        return processes.compactMap { p in
            guard p.environment["WINEPREFIX"] == nil, let executable = p.arguments.first else { return nil }
            let path = normalized(URL(filePath: executable))
            return path.hasPrefix(folder) ? path : nil
        }
    }

    public static func steamEnvironment(prefix: URL, in processes: [ProcessSnapshot]) -> SteamEnvironmentStatus {
        guard let steam = processes.first(where: { belongs($0, to: prefix) && isSteamClient($0) }) else { return .notRunning }
        return steam.environment["WINEMSYNC"] == "1" ? .unbound : .foreign
    }

    private static func isSteamClient(_ p: ProcessSnapshot) -> Bool {
        guard let first = p.arguments.first?.lowercased().replacingOccurrences(of: "\\", with: "/") else { return false }
        return first.hasSuffix("steam/steam.exe") || first.contains("steam/steam.exe ")
    }

    private static func belongs(_ p: ProcessSnapshot, to prefix: URL) -> Bool {
        guard let value = p.environment["WINEPREFIX"] else { return false }
        return normalized(URL(filePath: value)) == normalized(prefix)
    }

    private static func normalized(_ url: URL) -> String {
        var path = url.standardizedFileURL.path.lowercased()
        while path.count > 1, path.hasSuffix("/") { path.removeLast() }
        return path
    }
}
