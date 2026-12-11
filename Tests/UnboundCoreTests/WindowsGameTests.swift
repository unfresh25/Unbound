import Foundation
import Testing
@testable import UnboundCore

@Suite struct WindowsGameTests {
    let paths = AppPaths.temp()

    func game(_ name: String = "The Last Spell", steamAppID: Int? = nil, gogID: String? = "2081410845") -> WindowsGame {
        WindowsGame(name: name, exe: "Games/\(name)/\(name).exe", folder: "Games/\(name)", arguments: ["-x"],
                    gogID: gogID, steamAppID: steamAppID, artSearched: false,
                    installedAt: Date(timeIntervalSince1970: 1_000))
    }

    func bottleDir(_ id: String) throws {
        try FileManager.default.createDirectory(at: paths.bottle(id), withIntermediateDirectories: true)
    }

    @Test func savedGamesAreListedWithTheirBottle() throws {
        let store = WindowsGameStore(paths: paths)
        try bottleDir("b1")
        try bottleDir("b2")
        try store.save(game(), bottleID: "b1")
        let all = store.all()
        #expect(all == [InstalledGame(bottleID: "b1", game: game())])
    }

    @Test func aBottleStillInstallingIsNotAGame() throws {
        let store = WindowsGameStore(paths: paths)
        try bottleDir("b1")
        try store.markInstalling("b1")
        try store.save(game(), bottleID: "b1")
        #expect(store.all().isEmpty)
        #expect(store.unfinished() == ["b1"])
        try store.clearInstalling("b1")
        #expect(store.all().count == 1)
        #expect(store.unfinished().isEmpty)
    }

    @Test func noBottlesNoGames() {
        #expect(WindowsGameStore(paths: paths).all().isEmpty)
    }

    @Test func windowsPaths() {
        #expect(WindowsGameStore.windowsPath("Games/The Last Spell") == #"C:\Games\The Last Spell"#)
        #expect(WindowsGameStore.windowsPath("") == #"C:\"#)
    }

    @Test func composedAsALibraryItem() throws {
        var state = LibraryState()
        let id = LibraryItem.windowsGameID("b1")
        state.toggleFavorite(id)
        state.record(PlaySession(itemID: id, start: Date(timeIntervalSince1970: 100), end: Date(timeIntervalSince1970: 700)))
        let installed = InstalledGame(bottleID: "b1", game: game(steamAppID: 1105670))
        let items = Library.compose(windowsGames: [installed], paths: paths, sizes: [id: 42], state: state)
        let item = try #require(items.first)
        #expect(item.id == "windows-game:b1")
        #expect(item.name == "The Last Spell")
        #expect(item.origin == .windows(bottleID: "b1", isGOG: true, artAppID: 1105670))
        #expect(item.installDir == paths.bottle("b1").appending(path: "drive_c/Games/The Last Spell"))
        #expect(item.playtimeMinutes == 10)
        #expect(item.lastPlayed == Date(timeIntervalSince1970: 100))
        #expect(item.sizeOnDisk == 42)
        #expect(item.isFavorite)
        #expect(!item.isMac)
        #expect(!item.isMacApp)
        #expect(item.isWindowsGame)
        #expect(item.appID == nil)
        #expect(item.store == nil)
        #expect(item.storeAppID == 1105670)
        #expect(item.artKey == "1105670")
    }

    @Test func withoutSteamArtTheKeyIsTheBottle() {
        let installed = InstalledGame(bottleID: "b1", game: game(gogID: nil))
        let item = Library.compose(windowsGames: [installed], paths: paths, sizes: [:], state: LibraryState())[0]
        #expect(item.artKey == "b1")
        #expect(item.storeAppID == nil)
        #expect(item.playtimeMinutes == nil)
        #expect(item.origin == .windows(bottleID: "b1", isGOG: false, artAppID: nil))
    }

    @Test func droppedSessionsOfAWindowsGameKeepCounting() {
        var state = LibraryState()
        let id = LibraryItem.windowsGameID("b1")
        state.record(PlaySession(itemID: id, start: Date(timeIntervalSince1970: 0), end: Date(timeIntervalSince1970: 600)))
        for i in 0..<LibraryState.maxSessions {
            let start = Date(timeIntervalSince1970: Double(1_000 + i * 10))
            state.record(PlaySession(itemID: "steam-win:1", start: start, end: start.addingTimeInterval(5)))
        }
        #expect(state.pastPlay[id]?.seconds == 600)
    }
}
