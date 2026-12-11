import Foundation
@testable import UnboundCore

/// A Mac Steam folder on disk (`~/Library/Application Support/Steam`), with just enough for the reader.
struct FakeMacSteam {
    let root: URL
    var steamapps: URL { root.appending(path: "steamapps") }
    var install: SteamMacInstall { SteamMacInstall(root: root) }

    init() throws {
        root = try Fixtures.tempDir().appending(path: "Application Support/Steam")
        try FileManager.default.createDirectory(at: root.appending(path: "steamapps"), withIntermediateDirectories: true)
    }

    func writeLibraryFolders(_ paths: [String]) throws {
        try SteamFiles.writeLibraryFolders(paths, in: steamapps)
    }

    @discardableResult
    func addGame(_ appID: Int, name: String, installdir: String? = nil, flags: Int = 4, steamapps folder: URL? = nil) throws -> URL {
        try SteamFiles.addGame(appID, name: name, installdir: installdir, flags: flags, lastPlayed: 1_796_921_491,
                               size: 1_000, steamapps: folder ?? steamapps)
    }

    func writeLocalConfig(playtimes: [Int: Int]) throws {
        try SteamFiles.writeLocalConfig(playtimes: playtimes, root: root)
    }
}
