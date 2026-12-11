import Foundation

/// A game from a Steam `appmanifest_<appid>.acf`, Windows or Mac.
public struct SteamApp: Sendable, Equatable {
    public var appID: Int
    public var name: String
    public var installDirName: String
    public var installDir: URL
    public var sizeOnDisk: Int64
    public var lastPlayed: Date?
    public var ownerSteamID64: UInt64?
    public var stateFlags: Int
    public var hasAntiCheat: Bool
}

/// Reads what a Steam has installed, Windows Steam in a bottle or Mac Steam: both keep the same
/// folders. Broken or half-written files are skipped, never fatal.
public struct SteamLibraryReader: Sendable {
    /// Steam's `EAppState` bits that mean files are being fetched or written right now.
    static let busyFlags = 256 | 1024 | 524_288 | 1_048_576 | 2_097_152 | 4_194_304
    static let fullyInstalled = 4
    /// Paused or queued: Steam keeps the busy bits and the `downloading` folder, but nothing moves.
    static let updatePaused = 512
    static let steamID64Base: UInt64 = 76_561_197_960_265_728

    static let toolAppIDs: Set<Int> = [228980, 1070560, 1391110, 1628350, 1493710, 1826330, 2180100, 250820]
    static let toolNameParts = ["proton", "steam linux runtime", "steamworks", "redistributable"]

    static let antiCheatFolders: Set<String> = ["easyanticheat", "easyanticheat_eos", "battleye"]
    static let antiCheatFiles: Set<String> = ["easyanticheat_setup.exe", "easyanticheat_eos_setup.exe"]

    /// The Steam folder: `steamapps`, `userdata` and `appcache` live here.
    public let root: URL
    /// Turns a `libraryfolders.vdf` path into a folder on this Mac, or nil to skip it.
    private let resolve: @Sendable (String) -> URL?
    /// The anti-cheat heuristic looks for Windows tools; it means nothing for Mac games.
    private let checksAntiCheat: Bool

    public init(install: SteamWindowsInstall) {
        root = install.root
        resolve = { install.hostURL(windowsPath: $0) }
        checksAntiCheat = true
    }

    /// Mac Steam writes absolute Mac paths; anything else isn't a folder it uses.
    public init(mac: SteamMacInstall) {
        root = mac.root
        resolve = { path in path.hasPrefix("/") ? URL(filePath: path, directoryHint: .isDirectory) : nil }
        checksAntiCheat = false
    }

    public func libraryFolders() -> [URL] {
        var folders = [root]
        let file = root.appending(path: "steamapps/libraryfolders.vdf")
        if let text = try? String(contentsOf: file, encoding: .utf8),
           let root = try? VDF.parse(text).object("libraryfolders") {
            for entry in root.entries {
                guard case .object(let folder) = entry.value,
                      let path = folder.string("path"),
                      let url = resolve(path) else { continue }
                if !folders.contains(where: { $0.standardizedFileURL.path == url.standardizedFileURL.path }) {
                    folders.append(url)
                }
            }
        }
        return folders
    }

    /// The owner's achievements for a game, from Steam's local stats cache; `nil` when unknown.
    public func achievements(appID: Int, owner: UInt64?, languages: [String]) -> [Achievement]? {
        guard let owner, owner >= Self.steamID64Base else { return nil }
        return AchievementReader.read(
            statsDir: root.appending(path: "appcache/stats"),
            appID: appID, accountID: owner - Self.steamID64Base, languages: languages)
    }

    public func steamappsFolders() -> [URL] {
        libraryFolders().map { $0.appending(path: "steamapps") }
    }

    public func installedGames() -> [SteamApp] {
        manifests().filter { app in
            app.stateFlags & Self.fullyInstalled != 0
                && app.stateFlags & Self.busyFlags == 0
                && !Self.isTool(app)
        }
    }

    /// Whether Steam is fetching or writing a game right now. A paused download doesn't count, nor does
    /// a leftover `downloading/<appid>` folder of a game whose manifest says it's settled.
    public func isDownloading() -> Bool {
        let manifests = manifests()
        if manifests.contains(where: Self.isActivelyUpdating) { return true }
        let settled = Set(manifests.filter { !Self.isActivelyUpdating($0) }.map { String($0.appID) })
        return steamappsFolders().contains { folder in
            let names = (try? FileManager.default.contentsOfDirectory(atPath: folder.appending(path: "downloading").path)) ?? []
            return names.contains { !$0.hasPrefix(".") && !settled.contains($0) }
        }
    }

    private static func isActivelyUpdating(_ app: SteamApp) -> Bool {
        app.stateFlags & busyFlags != 0 && app.stateFlags & updatePaused == 0
    }

    public func playtimeMinutes(appID: Int, owner: UInt64?) -> Int? {
        guard let file = localConfig(owner: owner),
              let text = try? String(contentsOf: file, encoding: .utf8),
              let root = try? VDF.parse(text),
              let app = root.object(at: ["UserLocalConfigStore", "Software", "Valve", "Steam", "apps", String(appID)]),
              let minutes = app.string("Playtime") else { return nil }
        return Int(minutes)
    }

    /// Every game's playtime in minutes, from one read of `localconfig.vdf`.
    public func playtimes(owner: UInt64?) -> [Int: Int] {
        guard let file = localConfig(owner: owner),
              let text = try? String(contentsOf: file, encoding: .utf8),
              let apps = (try? VDF.parse(text))?.object(at: ["UserLocalConfigStore", "Software", "Valve", "Steam", "apps"])
        else { return [:] }
        var result: [Int: Int] = [:]
        for entry in apps.entries {
            guard let appID = Int(entry.key), case .object(let app) = entry.value,
                  let minutes = app.string("Playtime").flatMap(Int.init) else { continue }
            result[appID] = minutes
        }
        return result
    }

    /// Whether a changed file can change the library: a manifest or the list of library folders, right in `steamapps`.
    public static func isLibraryFile(_ path: String) -> Bool {
        let url = URL(fileURLWithPath: path)
        guard url.deletingLastPathComponent().lastPathComponent == "steamapps" else { return false }
        let name = url.lastPathComponent
        return name == "libraryfolders.vdf" || (name.hasPrefix("appmanifest_") && name.hasSuffix(".acf"))
    }

    public func localConfigModified(owner: UInt64?) -> Date? {
        guard let file = localConfig(owner: owner) else { return nil }
        return (try? FileManager.default.attributesOfItem(atPath: file.path))?[.modificationDate] as? Date
    }

    // MARK: - Private

    private func localConfig(owner: UInt64?) -> URL? {
        guard let owner, owner > Self.steamID64Base else { return nil }
        let file = root.appending(path: "userdata/\(owner - Self.steamID64Base)/config/localconfig.vdf")
        return FileManager.default.fileExists(atPath: file.path) ? file : nil
    }

    private func manifests() -> [SteamApp] {
        let fm = FileManager.default
        return steamappsFolders().flatMap { folder -> [SteamApp] in
            let names = (try? fm.contentsOfDirectory(atPath: folder.path)) ?? []
            return names
                .filter { $0.hasPrefix("appmanifest_") && $0.hasSuffix(".acf") }
                .compactMap { app(from: folder.appending(path: $0), steamapps: folder) }
        }
    }

    private func app(from file: URL, steamapps: URL) -> SteamApp? {
        guard let text = try? String(contentsOf: file, encoding: .utf8),
              let state = (try? VDF.parse(text))?.object("AppState"),
              let appID = state.string("appid").flatMap(Int.init),
              let name = state.string("name"),
              let dirName = state.string("installdir"), !dirName.isEmpty else { return nil }
        let installDir = steamapps.appending(path: "common").appending(path: dirName)
        return SteamApp(
            appID: appID,
            name: name,
            installDirName: dirName,
            installDir: installDir,
            sizeOnDisk: state.string("SizeOnDisk").flatMap { Int64($0) } ?? 0,
            lastPlayed: state.string("LastPlayed").flatMap { TimeInterval($0) }.flatMap { $0 > 0 ? Date(timeIntervalSince1970: $0) : nil },
            ownerSteamID64: state.string("LastOwner").flatMap { UInt64($0) },
            stateFlags: state.string("StateFlags").flatMap { Int($0) } ?? 0,
            hasAntiCheat: checksAntiCheat && Self.hasAntiCheat(in: installDir)
        )
    }

    static func isTool(_ app: SteamApp) -> Bool {
        if toolAppIDs.contains(app.appID) { return true }
        let name = app.name.lowercased()
        return toolNameParts.contains { name.contains($0) }
    }

    static func hasAntiCheat(in dir: URL) -> Bool {
        let fm = FileManager.default
        func matches(_ name: String) -> Bool {
            let lower = name.lowercased()
            return antiCheatFolders.contains(lower) || antiCheatFiles.contains(lower)
                || (lower.hasPrefix("beservice") && lower.hasSuffix(".exe"))
        }
        let top = (try? fm.contentsOfDirectory(atPath: dir.path)) ?? []
        if top.contains(where: matches) { return true }
        for name in top where !name.hasPrefix(".") {
            var isDir: ObjCBool = false
            let sub = dir.appending(path: name)
            guard fm.fileExists(atPath: sub.path, isDirectory: &isDir), isDir.boolValue else { continue }
            if ((try? fm.contentsOfDirectory(atPath: sub.path)) ?? []).contains(where: matches) { return true }
        }
        return false
    }
}
