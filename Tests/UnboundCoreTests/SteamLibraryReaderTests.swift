import Foundation
import Testing
@testable import UnboundCore

@Suite struct SteamLibraryReaderTests {
    func reader(_ fake: FakeSteamBottle) throws -> SteamLibraryReader {
        let install = try #require(SteamWindowsInstall.locate(in: [fake.bottle], paths: fake.paths))
        return SteamLibraryReader(install: install)
    }

    @Test func locatesBottleThatHasSteam() throws {
        let paths = AppPaths.temp()
        let plain = try FakeSteamBottle(paths: paths, id: "plain", withSteam: false)
        let old = try FakeSteamBottle(paths: paths, id: "old", createdAt: Date(timeIntervalSince1970: 100))
        let new = try FakeSteamBottle(paths: paths, id: "new", createdAt: Date(timeIntervalSince1970: 200))
        let found = SteamWindowsInstall.locate(in: [old.bottle, plain.bottle, new.bottle], paths: paths)
        #expect(found?.bottle.id == "new")
        #expect(found?.steamExe == new.steamRoot.appending(path: "steam.exe"))
        #expect(SteamWindowsInstall.locate(in: [plain.bottle], paths: paths) == nil)
    }

    @Test func aGameBottleIsNotSteamsEvenWithSteamInside() throws {
        let paths = AppPaths.temp()
        let steam = try FakeSteamBottle(paths: paths, id: "steam", createdAt: Date(timeIntervalSince1970: 100))
        let game = try FakeSteamBottle(paths: paths, id: "game", createdAt: Date(timeIntervalSince1970: 200))
        let store = WindowsGameStore(paths: paths)
        try store.save(WindowsGame(name: "Game", exe: "Games/Game/Game.exe", folder: "Games/Game", arguments: [],
                                   gogID: nil, steamAppID: nil, artSearched: false, installedAt: .distantPast),
                       bottleID: game.bottle.id)
        let installing = try FakeSteamBottle(paths: paths, id: "installing", createdAt: Date(timeIntervalSince1970: 300))
        try store.markInstalling(installing.bottle.id)
        let found = SteamWindowsInstall.locate(in: [steam.bottle, game.bottle, installing.bottle], paths: paths)
        #expect(found?.bottle.id == "steam")
    }

    @Test func translatesOtherDriveLetters() throws {
        let fake = try FakeSteamBottle()
        let target = try Fixtures.tempDir().appending(path: "Juegos Ñ")
        try FileManager.default.createDirectory(at: target, withIntermediateDirectories: true)
        try fake.linkDrive("d", to: target)
        let install = try #require(SteamWindowsInstall.locate(in: [fake.bottle], paths: fake.paths))
        let url = install.hostURL(windowsPath: #"D:\Juegos Ñ\SteamLibrary"#)
        #expect(url?.path == target.appending(path: "Juegos Ñ/SteamLibrary").path)
        #expect(install.hostURL(windowsPath: #"Q:\nothing"#) == nil)
    }

    @Test func readsGamesFromAllLibraryFolders() throws {
        let fake = try FakeSteamBottle()
        let other = try Fixtures.tempDir()
        try fake.linkDrive("d", to: other)
        try fake.writeLibraryFolders([#"C:\Program Files (x86)\Steam"#, #"D:\SteamLibrary"#])
        let otherApps = other.appending(path: "SteamLibrary/steamapps")
        try FileManager.default.createDirectory(at: otherApps, withIntermediateDirectories: true)
        try fake.addGame(5037200, name: "just volleyball")
        try fake.addGame(570, name: "Dota 2", installdir: "dota 2 beta", steamapps: otherApps)
        let games = try reader(fake).installedGames()
        #expect(Set(games.map(\.appID)) == [5037200, 570])
        let dota = try #require(games.first { $0.appID == 570 })
        #expect(dota.installDirName == "dota 2 beta")
        #expect(dota.installDir.resolvingSymlinksInPath().path == otherApps.appending(path: "common/dota 2 beta").resolvingSymlinksInPath().path)
        #expect(try reader(fake).libraryFolders().count == 2)
    }

    @Test func readsManifestFields() throws {
        let fake = try FakeSteamBottle()
        try fake.addGame(5037200, name: "just volleyball")
        let game = try #require(try reader(fake).installedGames().first)
        #expect(game.name == "just volleyball")
        #expect(game.installDirName == "just volleyball")
        #expect(game.sizeOnDisk == 292_643_668)
        #expect(game.lastPlayed == Date(timeIntervalSince1970: 1_796_921_491))
        #expect(game.ownerSteamID64 == FakeSteamBottle.owner)
        #expect(game.stateFlags == 4)
        #expect(!game.hasAntiCheat)
    }

    @Test func onlyFullyInstalledGamesAppear() throws {
        let fake = try FakeSteamBottle()
        try fake.addGame(1, name: "Installed", flags: 4)
        try fake.addGame(2, name: "Needs update", flags: 6)
        try fake.addGame(3, name: "Downloading", flags: 1026)
        try fake.addGame(4, name: "Update required only", flags: 2)
        #expect(Set(try reader(fake).installedGames().map(\.appID)) == [1, 2])
    }

    @Test func hidesSteamTools() throws {
        let fake = try FakeSteamBottle()
        try fake.addGame(228980, name: "Steamworks Common Redistributables")
        try fake.addGame(9999, name: "Proton 9.0")
        try fake.addGame(5037200, name: "just volleyball")
        #expect(try reader(fake).installedGames().map(\.appID) == [5037200])
    }

    @Test func brokenManifestIsSkipped() throws {
        let fake = try FakeSteamBottle()
        try fake.addGame(5037200, name: "just volleyball")
        try Data(#""AppState" { "appid" "7""#.utf8).write(to: fake.steamapps.appending(path: "appmanifest_7.acf"))
        #expect(try reader(fake).installedGames().map(\.appID) == [5037200])
    }

    @Test func detectsAntiCheat() throws {
        let fake = try FakeSteamBottle()
        let eac = try fake.addGame(1, name: "EAC game")
        try FileManager.default.createDirectory(at: eac.appending(path: "EasyAntiCheat"), withIntermediateDirectories: true)
        let be = try fake.addGame(2, name: "BE game")
        try FileManager.default.createDirectory(at: be.appending(path: "Bin"), withIntermediateDirectories: true)
        try Data("MZ".utf8).write(to: be.appending(path: "Bin/BEService_x64.exe"))
        try fake.addGame(3, name: "Clean game")
        let flags = Dictionary(uniqueKeysWithValues: try reader(fake).installedGames().map { ($0.appID, $0.hasAntiCheat) })
        #expect(flags == [1: true, 2: true, 3: false])
    }

    @Test func readsPlaytimeForOwner() throws {
        let fake = try FakeSteamBottle()
        let r = try reader(fake)
        #expect(r.playtimeMinutes(appID: 5037200, owner: FakeSteamBottle.owner) == nil)
        #expect(r.localConfigModified(owner: FakeSteamBottle.owner) == nil)
        try fake.writeLocalConfig(playtimes: [5037200: 260])
        #expect(r.playtimeMinutes(appID: 5037200, owner: FakeSteamBottle.owner) == 260)
        #expect(r.playtimeMinutes(appID: 570, owner: FakeSteamBottle.owner) == nil)
        #expect(r.playtimeMinutes(appID: 5037200, owner: nil) == nil)
        #expect(r.localConfigModified(owner: FakeSteamBottle.owner) != nil)
    }

    @Test func downloadingDetected() throws {
        let fake = try FakeSteamBottle()
        try fake.addGame(1, name: "Installed", flags: 4)
        let r = try reader(fake)
        #expect(!r.isDownloading())
        try fake.addGame(2, name: "Downloading", flags: 1_048_580)
        #expect(r.isDownloading())
        try FileManager.default.removeItem(at: fake.steamapps.appending(path: "appmanifest_2.acf"))
        #expect(!r.isDownloading())
        let downloading = fake.steamapps.appending(path: "downloading")
        try FileManager.default.createDirectory(at: downloading, withIntermediateDirectories: true)
        try Data().write(to: downloading.appending(path: ".DS_Store"))
        #expect(!r.isDownloading())
        try FileManager.default.createDirectory(at: downloading.appending(path: "570"), withIntermediateDirectories: true)
        #expect(r.isDownloading())
    }
}

/// Reads the developer's real Steam bottle. Run with `UNBOUND_INTEGRATION=1 swift test --filter RealSteamLibraryTests`.
@Suite(.enabled(if: ProcessInfo.processInfo.environment["UNBOUND_INTEGRATION"] == "1"))
struct RealSteamLibraryTests {
    @Test func readsJustVolleyball() throws {
        let paths = AppPaths.standard
        let ids = try FileManager.default.contentsOfDirectory(atPath: paths.bottles.path)
        let bottles = ids.map { Bottle(id: $0, name: $0, createdAt: .distantPast) }
        let install = try #require(SteamWindowsInstall.locate(in: bottles, paths: paths))
        let reader = SteamLibraryReader(install: install)
        let jv = try #require(reader.installedGames().first { $0.appID == 5037200 })
        #expect(jv.installDirName == "just volleyball")
        #expect(FileManager.default.fileExists(atPath: jv.installDir.path))
        #expect((reader.playtimeMinutes(appID: 5037200, owner: jv.ownerSteamID64) ?? 0) >= 260)
    }
}

extension SteamLibraryReaderTests {
    /// A paused or queued download keeps its manifest bits and folder; it's not downloading (review #2).
    @Test func pausedDownloadIsNotDownloading() throws {
        let fake = try FakeSteamBottle()
        try fake.addGame(2, name: "Paused", flags: 1542)
        let downloading = fake.steamapps.appending(path: "downloading/2")
        try FileManager.default.createDirectory(at: downloading, withIntermediateDirectories: true)
        #expect(!(try reader(fake)).isDownloading())
    }

    @Test func leftoverDownloadFolderOfInstalledGameIsIgnored() throws {
        let fake = try FakeSteamBottle()
        try fake.addGame(1, name: "Installed", flags: 4)
        let downloading = fake.steamapps.appending(path: "downloading")
        try FileManager.default.createDirectory(at: downloading.appending(path: "1"), withIntermediateDirectories: true)
        let r = try reader(fake)
        #expect(!r.isDownloading())
        try FileManager.default.createDirectory(at: downloading.appending(path: "99"), withIntermediateDirectories: true)
        #expect(r.isDownloading())
    }

    /// One parse of localconfig.vdf per reload, not one per game (review #3).
    @Test func readsAllPlaytimesAtOnce() throws {
        let fake = try FakeSteamBottle()
        let r = try reader(fake)
        #expect(r.playtimes(owner: FakeSteamBottle.owner) == [:])
        try fake.writeLocalConfig(playtimes: [5037200: 260, 570: 12])
        #expect(r.playtimes(owner: FakeSteamBottle.owner) == [5037200: 260, 570: 12])
        #expect(r.playtimes(owner: nil) == [:])
    }

    /// Only these files change the library; game logs and download chunks don't (review #3).
    @Test func onlyManifestsAndLibraryFoldersCount() {
        #expect(SteamLibraryReader.isLibraryFile("/p/steamapps/appmanifest_570.acf"))
        #expect(SteamLibraryReader.isLibraryFile("/p/steamapps/libraryfolders.vdf"))
        #expect(!SteamLibraryReader.isLibraryFile("/p/steamapps/common/Game/log.txt"))
        #expect(!SteamLibraryReader.isLibraryFile("/p/steamapps/downloading/570/data.pak"))
        #expect(!SteamLibraryReader.isLibraryFile("/p/steamapps/common/Game/appmanifest_1.acf"))
    }

    /// Half-made Steam bottles (quit during install) are found for cleanup; finished or other bottles aren't (review #7).
    @Test func findsHalfMadeSteamBottles() throws {
        let paths = AppPaths.temp()
        let done = try FakeSteamBottle(paths: paths, id: "done")
        let half = try FakeSteamBottle(paths: paths, id: "half", withSteam: false)
        let other = Bottle(id: "other", name: "Juegos", createdAt: .now)
        #expect(SteamWindowsInstall.unfinished(in: [done.bottle, half.bottle, other], paths: paths).map(\.id) == ["half"])
    }

    // MARK: - Mac Steam

    @Test func readsMacLibraryWithAbsolutePaths() throws {
        let mac = try FakeMacSteam()
        let other = try Fixtures.tempDir().appending(path: "Juegos Ñ/SteamLibrary/steamapps")
        try FileManager.default.createDirectory(at: other, withIntermediateDirectories: true)
        try mac.writeLibraryFolders([mac.root.path, other.deletingLastPathComponent().path])
        try mac.addGame(367520, name: "Hollow Knight")
        try mac.addGame(1030300, name: "Hollow Knight Silksong", steamapps: other)
        let reader = SteamLibraryReader(mac: mac.install)
        let games = reader.installedGames()
        #expect(Set(games.map(\.appID)) == [367520, 1030300])
        #expect(reader.libraryFolders().count == 2)
        #expect(games.allSatisfy { !$0.hasAntiCheat })
    }

    @Test func macRootWithoutLibraryFoldersStillReadsItself() throws {
        let mac = try FakeMacSteam()   // no libraryfolders.vdf written
        try mac.addGame(367520, name: "Hollow Knight")
        let reader = SteamLibraryReader(mac: mac.install)
        #expect(reader.libraryFolders() == [mac.root])
        #expect(reader.installedGames().map(\.appID) == [367520])
    }

    @Test func macIgnoresRelativeAndWindowsPaths() throws {
        let mac = try FakeMacSteam()
        try mac.writeLibraryFolders([mac.root.path, #"D:\SteamLibrary"#, "relative/lib"])
        #expect(SteamLibraryReader(mac: mac.install).libraryFolders() == [mac.root])
    }

    @Test func macPlaytimeComesFromItsRoot() throws {
        let mac = try FakeMacSteam()
        try mac.addGame(367520, name: "Hollow Knight")
        try mac.writeLocalConfig(playtimes: [367520: 1234])
        let reader = SteamLibraryReader(mac: mac.install)
        #expect(reader.playtimes(owner: FakeSteamBottle.owner) == [367520: 1234])
        #expect(reader.steamappsFolders() == [mac.root.appending(path: "steamapps")])
    }

    @Test func macAntiCheatFoldersAreIgnored() throws {
        let mac = try FakeMacSteam()
        let dir = try mac.addGame(367520, name: "Hollow Knight")
        try FileManager.default.createDirectory(at: dir.appending(path: "EasyAntiCheat"), withIntermediateDirectories: true)
        #expect(SteamLibraryReader(mac: mac.install).installedGames().first?.hasAntiCheat == false)
    }

    @Test func locatesMacSteamOnlyWithAppAndSteamapps() throws {
        let mac = try FakeMacSteam()
        #expect(SteamMacInstall.locate(root: mac.root, appInstalled: true) == mac.install)
        #expect(SteamMacInstall.locate(root: mac.root, appInstalled: false) == nil)
        #expect(SteamMacInstall.locate(root: try Fixtures.tempDir(), appInstalled: true) == nil)
        #expect(SteamMacInstall.defaultRoot(home: URL(filePath: "/Users/x")).path == "/Users/x/Library/Application Support/Steam")
        #expect(SteamMacInstall.runURL(appID: 367520).absoluteString == "steam://rungameid/367520")
        #expect(SteamMacInstall.uninstallURL(appID: 367520).absoluteString == "steam://uninstall/367520")
    }
}
