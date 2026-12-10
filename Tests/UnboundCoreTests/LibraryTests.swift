import Foundation
import Testing
@testable import UnboundCore

@Suite struct LibraryTests {
    let t0 = Date(timeIntervalSince1970: 1_796_921_491)

    func app(_ id: Int, _ name: String, lastPlayed: Date? = nil) -> SteamApp {
        SteamApp(appID: id, name: name, installDirName: name, installDir: URL(filePath: "/s/\(name)"),
                 sizeOnDisk: 1, lastPlayed: lastPlayed, ownerSteamID64: 1, stateFlags: 4, hasAntiCheat: false)
    }

    func item(_ id: String, _ name: String, lastPlayed: Date?, favorite: Bool = false) -> LibraryItem {
        LibraryItem(id: id, appID: 0, name: name, installDir: URL(filePath: "/x"), sizeOnDisk: 0,
                    lastPlayed: lastPlayed, playtimeMinutes: nil, isFavorite: favorite, hasAntiCheat: false)
    }

    @Test func composesItemsFromSteam() {
        var state = LibraryState()
        state.toggleFavorite("steam-win:5037200")
        let items = Library.compose(apps: [app(5037200, "just volleyball", lastPlayed: t0)],
                                    playtime: { _ in 260 }, steamWroteAt: t0, state: state)
        #expect(items.count == 1)
        #expect(items[0].id == "steam-win:5037200")
        #expect(items[0].name == "just volleyball")
        #expect(items[0].isFavorite)
        #expect(items[0].lastPlayed == t0)
    }

    @Test func sessionNewerThanSteamWinsLastPlayed() {
        var state = LibraryState()
        state.record(PlaySession(itemID: "steam-win:1", start: t0 + 3600, end: t0 + 4000))
        let items = Library.compose(apps: [app(1, "a", lastPlayed: t0)], playtime: { _ in nil }, steamWroteAt: t0, state: state)
        #expect(items[0].lastPlayed == t0 + 3600)
    }

    @Test func sessionsAfterSteamWriteAddToPlaytime() {
        let t1 = t0 + 10_000
        var state = LibraryState()
        state.record(PlaySession(itemID: "steam-win:1", start: t1 - 600, end: t1 + 600))   // 20 min, ends after Steam wrote
        state.record(PlaySession(itemID: "steam-win:1", start: t0, end: t0 + 1200))        // ended before, already counted by Steam
        state.record(PlaySession(itemID: "steam-win:2", start: t1, end: t1 + 6000))        // another game
        let items = Library.compose(apps: [app(1, "a")], playtime: { _ in 260 }, steamWroteAt: t1, state: state)
        #expect(items[0].playtimeMinutes == 280)
    }

    @Test func neverShowsLessThanSteam() {
        let items = Library.compose(apps: [app(1, "a")], playtime: { _ in 260 }, steamWroteAt: t0, state: LibraryState())
        #expect(items[0].playtimeMinutes == 260)
    }

    @Test func noSteamPlaytimeButSessionsStillCount() {
        var state = LibraryState()
        state.record(PlaySession(itemID: "steam-win:1", start: t0, end: t0 + 900))
        let items = Library.compose(apps: [app(1, "a")], playtime: { _ in nil }, steamWroteAt: nil, state: state)
        #expect(items[0].playtimeMinutes == 15)
    }

    @Test func homeRailFavoritesFirstThenRecent() {
        let a = item("a", "A", lastPlayed: t0 + 300)
        let b = item("b", "B", lastPlayed: t0 + 100, favorite: true)
        let c = item("c", "C", lastPlayed: t0 + 200)
        let never = item("n", "N", lastPlayed: nil)
        #expect(Library.homeRail([never, c, a, b]).map(\.id) == ["b", "a", "c", "n"])
        let many = (0..<15).map { item("g\($0)", "G\($0)", lastPlayed: t0 + Double($0)) }
        #expect(Library.homeRail(many).count == 10)
        #expect(Library.homeRail(many).first?.id == "g14")
    }

    @Test func gridFavoritesFirstThenAlphabetical() {
        let items = [item("l", "Lost Ark", lastPlayed: nil), item("j", "just volleyball", lastPlayed: nil),
                     item("z", "Zeta", lastPlayed: nil, favorite: true), item("d", "Dota 2", lastPlayed: nil)]
        #expect(Library.grid(items).map(\.id) == ["z", "d", "j", "l"])
    }

    @Test func storeRoundTripsAndToleratesCorruptFile() throws {
        let paths = AppPaths.temp()
        let store = LibraryStateStore(paths: paths)
        #expect(store.load() == LibraryState())
        var state = LibraryState()
        state.toggleFavorite("steam-win:1")
        state.record(PlaySession(itemID: "steam-win:1", start: t0, end: t0 + 60))
        try store.save(state)
        #expect(store.load() == state)
        try Data("garbage".utf8).write(to: paths.libraryState)
        #expect(store.load() == LibraryState())
    }

    @Test func toggleFavoriteTwiceRemovesIt() {
        var state = LibraryState()
        state.toggleFavorite("x")
        state.toggleFavorite("x")
        #expect(state.favorites.isEmpty)
    }

    @Test func sessionsAreCapped() {
        var state = LibraryState()
        for n in 0..<205 {
            state.record(PlaySession(itemID: "i", start: t0 + Double(n), end: t0 + Double(n) + 1))
        }
        #expect(state.sessions.count == 200)
        #expect(state.sessions.map(\.start).min() == t0 + 5)
    }

    @Test func appPathsHasLibraryLocations() {
        let paths = AppPaths(root: URL(filePath: "/r"))
        #expect(paths.artwork.path == "/r/Artwork")
        #expect(paths.libraryState.path == "/r/library.json")
    }
}
