import Foundation
@testable import UnboundCore

/// A Wine prefix on disk with just enough of Windows Steam for the library reader.
struct FakeSteamBottle {
    static let owner: UInt64 = 76_561_198_185_567_994
    static let accountID = 225_302_266

    let paths: AppPaths
    let bottle: Bottle

    var prefix: URL { paths.bottle(bottle.id) }
    var steamRoot: URL { prefix.appending(path: "drive_c/Program Files (x86)/Steam") }
    var steamapps: URL { steamRoot.appending(path: "steamapps") }

    init(paths: AppPaths = .temp(), id: String = "b1", createdAt: Date = Date(timeIntervalSince1970: 1_000), withSteam: Bool = true) throws {
        self.paths = paths
        self.bottle = Bottle(id: id, name: "Steam", createdAt: createdAt)
        let fm = FileManager.default
        try fm.createDirectory(at: prefix.appending(path: "dosdevices"), withIntermediateDirectories: true)
        try fm.createDirectory(at: prefix.appending(path: "drive_c"), withIntermediateDirectories: true)
        try fm.createSymbolicLink(atPath: prefix.appending(path: "dosdevices/c:").path, withDestinationPath: "../drive_c")
        if withSteam {
            try fm.createDirectory(at: steamapps, withIntermediateDirectories: true)
            try Data("MZ".utf8).write(to: steamRoot.appending(path: "steam.exe"))
            try writeLibraryFolders([#"C:\Program Files (x86)\Steam"#])
        }
    }

    func linkDrive(_ letter: String, to target: URL) throws {
        try FileManager.default.createSymbolicLink(atPath: prefix.appending(path: "dosdevices/\(letter):").path,
                                                   withDestinationPath: target.path)
    }

    func writeLibraryFolders(_ windowsPaths: [String]) throws {
        try SteamFiles.writeLibraryFolders(windowsPaths, in: steamapps)
    }

    @discardableResult
    func addGame(_ appID: Int, name: String, installdir: String? = nil, flags: Int = 4, lastPlayed: Int = 1_796_921_491,
                 size: Int64 = 292_643_668, steamapps folder: URL? = nil) throws -> URL {
        try SteamFiles.addGame(appID, name: name, installdir: installdir, flags: flags, lastPlayed: lastPlayed,
                               size: size, steamapps: folder ?? steamapps)
    }

    func writeLocalConfig(playtimes: [Int: Int]) throws {
        try SteamFiles.writeLocalConfig(playtimes: playtimes, root: steamRoot)
    }
}

/// The Steam files both fakes write: library list, manifests and the owner's local config.
enum SteamFiles {
    static func writeLibraryFolders(_ paths: [String], in steamapps: URL) throws {
        var text = "\"libraryfolders\"\n{\n"
        for (n, p) in paths.enumerated() {
            let escaped = p.replacingOccurrences(of: "\\", with: "\\\\")
            text += "\t\"\(n)\"\n\t{\n\t\t\"path\"\t\t\"\(escaped)\"\n\t}\n"
        }
        text += "}\n"
        try Data(text.utf8).write(to: steamapps.appending(path: "libraryfolders.vdf"))
    }

    @discardableResult
    static func addGame(_ appID: Int, name: String, installdir: String?, flags: Int, lastPlayed: Int,
                        size: Int64, steamapps apps: URL) throws -> URL {
        let dir = installdir ?? name
        let installDir = apps.appending(path: "common").appending(path: dir)
        try FileManager.default.createDirectory(at: installDir, withIntermediateDirectories: true)
        let text = """
        "AppState"
        {
        \t"appid"\t\t"\(appID)"
        \t"name"\t\t"\(name)"
        \t"StateFlags"\t\t"\(flags)"
        \t"installdir"\t\t"\(dir)"
        \t"LastPlayed"\t\t"\(lastPlayed)"
        \t"SizeOnDisk"\t\t"\(size)"
        \t"LastOwner"\t\t"\(FakeSteamBottle.owner)"
        }
        """
        try Data(text.utf8).write(to: apps.appending(path: "appmanifest_\(appID).acf"))
        return installDir
    }

    static func writeLocalConfig(playtimes: [Int: Int], root: URL) throws {
        let dir = root.appending(path: "userdata/\(FakeSteamBottle.accountID)/config")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let apps = playtimes.map { "\"\($0.key)\" { \"Playtime\" \"\($0.value)\" }" }.joined(separator: "\n")
        let text = """
        "UserLocalConfigStore" { "Software" { "Valve" { "Steam" { "apps" { \(apps) } } } } }
        """
        try Data(text.utf8).write(to: dir.appending(path: "localconfig.vdf"))
    }
}
