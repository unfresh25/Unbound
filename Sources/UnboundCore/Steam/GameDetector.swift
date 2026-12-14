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

    /// A Windows game Unbound installed: a process of its bottle started from the game's folder
    /// (`folder` is relative to `drive_c`). Wine shows the path as `C:\…`, `Z:\…` or the Mac path,
    /// so only the end of it is compared. Crash reporters don't count.
    public static func isRunning(gameFolder folder: String, prefix: URL, in processes: [ProcessSnapshot]) -> Bool {
        let parts = folder.lowercased().split(separator: "/").joined(separator: "\\")
        let needles = ["\\" + parts + "\\", "/" + parts.replacingOccurrences(of: "\\", with: "/") + "/"]
        return processes.contains { p in
            // The program can be the first argument or follow Wine's own loader.
            guard belongs(p, to: prefix),
                  let program = p.arguments.lazy.map({ $0.lowercased() }).first(where: { arg in needles.contains(where: arg.contains) })
            else { return false }
            let name = program.split(whereSeparator: { $0 == "\\" || $0 == "/" }).last.map(String.init) ?? program
            return !crashReporterParts.contains { name.contains($0) }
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
            return !crashReporterParts.contains { name.contains($0) }
        }
    }

    private static let crashReporterParts = ["crashhandler", "crashpad", "crashreport"]

    /// Lowercased executable paths under `folder`, outside Wine.
    private static func nativeExecutables(in folder: URL, _ processes: [ProcessSnapshot]) -> [String] {
        let folder = normalized(folder) + "/"
        return processes.compactMap { p in
            guard p.environment["WINEPREFIX"] == nil, let executable = p.arguments.first else { return nil }
            let path = normalized(URL(filePath: executable))
            return path.hasPrefix(folder) ? path : nil
        }
    }

    /// `d3dMetal`: whether Steam's games should run on D3DMetal now. They inherit Steam's environment,
    /// so a Steam opened with the other graphics counts as foreign until it restarts.
    public static func steamEnvironment(prefix: URL, d3dMetal: Bool = false, in processes: [ProcessSnapshot]) -> SteamEnvironmentStatus {
        guard let steam = processes.first(where: { belongs($0, to: prefix) && isSteamClient($0) }) else { return .notRunning }
        let hasD3DMetal = steam.environment["CX_ACTIVE_GRAPHICS_BACKEND"] == "d3dmetal"
        return steam.environment["WINEMSYNC"] == "1" && hasD3DMetal == d3dMetal ? .unbound : .foreign
    }

    /// Whether something still runs on the Wine in `folder` or on its D3DMetal copy.
    public static func isInUse(runtime folder: URL, in processes: [ProcessSnapshot]) -> Bool {
        let roots = [folder.path + "/", folder.path + D3DMetal.copySuffix + "/"]
        return processes.contains { process in
            guard let libraries = process.environment["DYLD_FALLBACK_LIBRARY_PATH"] else { return false }
            return roots.contains { libraries.contains($0) }
        }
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
