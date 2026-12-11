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

    // MARK: Genre tabs

    func game(_ appID: Int, _ name: String, lastPlayed: Date? = nil) -> LibraryItem {
        LibraryItem(id: "steam-win:\(appID)", appID: appID, name: name, installDir: URL(filePath: "/x"),
                    sizeOnDisk: 0, lastPlayed: lastPlayed, playtimeMinutes: nil, isFavorite: false, hasAntiCheat: false)
    }

    let action = Genre(id: "1", name: "Acción")
    let indie = Genre(id: "23", name: "Indie")
    let sports = Genre(id: "18", name: "Deportes")

    @Test func allTabComesFirstWithHomeRailOrder() {
        let items = (1...12).map { game($0, "g\($0)", lastPlayed: t0 + Double($0)) }
        let tabs = Library.homeTabs(items, genres: [1: [action]])
        #expect(tabs[0].genre == nil)
        #expect(tabs[0].games == Library.homeRail(items, limit: 10).map(\.id))
    }

    @Test func genresOnlyFromInstalledGamesSortedByCount() {
        let items = [game(1, "a"), game(2, "b"), game(3, "c"), game(4, "d"), game(5, "e")]
        let genres: [Int: [Genre]] = [1: [action], 2: [action], 3: [action, indie], 4: [sports], 99: [Genre(id: "9", name: "Ghost")]]
        let tabs = Library.homeTabs(items, genres: genres)
        #expect(tabs.compactMap(\.genre) == [action, sports, indie])
    }

    @Test func eachTabFiltersAndKeepsOrderAndLimit() {
        let items = (1...12).map { game($0, "g\($0)", lastPlayed: t0 + Double($0)) } + [game(100, "other", lastPlayed: t0 + 500)]
        var genres: [Int: [Genre]] = Dictionary(uniqueKeysWithValues: (1...12).map { ($0, [action]) })
        genres[100] = [indie]
        let tabs = Library.homeTabs(items, genres: genres)
        let actionTab = tabs.first { $0.genre == action }
        #expect(actionTab?.games.count == 10)
        #expect(actionTab?.games == Library.homeRail(items.filter { $0.appID != 100 }, limit: 10).map(\.id))
        #expect(tabs.first { $0.genre == indie }?.games == ["steam-win:100"])
    }

    @Test func noGenresGivesOnlyAll() {
        let tabs = Library.homeTabs([game(1, "a")], genres: [:])
        #expect(tabs.count == 1)
        #expect(tabs[0].genre == nil)
    }

    @Test func genreIdentityIsByID() {
        let items = [game(1, "a", lastPlayed: t0 + 1), game(2, "b")]
        let tabs = Library.homeTabs(items, genres: [1: [Genre(id: "1", name: "Action")], 2: [Genre(id: "1", name: "Acción")]])
        #expect(tabs.count == 2)
        #expect(tabs[1].genre?.name == "Action")
        #expect(tabs[1].games.count == 2)
    }

    // MARK: - Mac Steam

    @Test func macItemsHaveMacIDsAndNoAntiCheat() {
        var a = app(367520, "Hollow Knight"); a.hasAntiCheat = true
        let items = Library.compose(apps: [a], playtime: { _ in nil }, steamWroteAt: nil, state: LibraryState(), store: .mac)
        #expect(items[0].id == "steam-mac:367520")
        #expect(items[0].store == .mac)
        #expect(!items[0].hasAntiCheat)
    }

    @Test func favoriteAndSessionsCountAcrossBothIDs() {
        var state = LibraryState()
        state.toggleFavorite("steam-win:367520")
        state.record(PlaySession(itemID: "steam-win:367520", start: t0, end: t0.addingTimeInterval(600)))
        let items = Library.compose(apps: [app(367520, "Hollow Knight")], playtime: { _ in nil },
                                    steamWroteAt: nil, state: state, store: .mac)
        #expect(items[0].isFavorite)
        #expect(items[0].playtimeMinutes == 10)
        #expect(items[0].lastPlayed == t0)
    }

    @Test func macWinsUnlessWindowsIsPreferred() {
        let win = Library.compose(apps: [app(367520, "Hollow Knight"), app(570, "Dota 2")], playtime: { _ in nil },
                                  steamWroteAt: nil, state: LibraryState())
        let mac = Library.compose(apps: [app(367520, "Hollow Knight")], playtime: { _ in nil },
                                  steamWroteAt: nil, state: LibraryState(), store: .mac)
        let merged = Library.merge(windows: win, mac: mac, preferWindows: [])
        #expect(Set(merged.items.map(\.id)) == ["steam-mac:367520", "steam-win:570"])
        #expect(merged.withOtherCopy == ["steam-mac:367520"])
        let preferred = Library.merge(windows: win, mac: mac, preferWindows: [367520])
        #expect(Set(preferred.items.map(\.id)) == ["steam-win:367520", "steam-win:570"])
        #expect(preferred.withOtherCopy == ["steam-win:367520"])
    }

    @Test func mergeWithOnlyWindowsCopyHasNoOtherCopy() {
        let win = Library.compose(apps: [app(367520, "Hollow Knight")], playtime: { _ in nil },
                                  steamWroteAt: nil, state: LibraryState())
        let merged = Library.merge(windows: win, mac: [], preferWindows: [])
        #expect(merged.items.map(\.id) == ["steam-win:367520"])
        #expect(merged.withOtherCopy.isEmpty)
    }

    @Test func favoriteToggleCoversBothIDs() {
        var state = LibraryState()
        state.toggleFavorite("steam-win:367520")
        state.toggleFavorite("steam-mac:367520", aliases: LibraryItem.steamIDs(367520))
        #expect(state.favorites.isEmpty)
        state.toggleFavorite("steam-mac:367520", aliases: LibraryItem.steamIDs(367520))
        #expect(state.favorites == ["steam-mac:367520"])
    }

    @Test func decodesStateWrittenBeforePreferWindows() throws {
        let json = #"{"favorites":["steam-win:570"],"sessions":[]}"#
        let state = try JSONDecoder().decode(LibraryState.self, from: Data(json.utf8))
        #expect(state.favorites == ["steam-win:570"])
        #expect(state.preferWindows.isEmpty)
    }

    @Test func preferWindowsTogglesAndRoundTrips() throws {
        var state = LibraryState()
        state.togglePreferWindows(367520)
        #expect(state.preferWindows == [367520])
        let back = try JSONDecoder().decode(LibraryState.self, from: JSONEncoder().encode(state))
        #expect(back.preferWindows == [367520])
        state.togglePreferWindows(367520)
        #expect(state.preferWindows.isEmpty)
    }

    // MARK: - Mac apps and hidden games

    static let league = MacApp(bundleID: "com.riotgames.leagueoflegends", name: "League of Legends",
                               url: URL(filePath: "/Applications/League of Legends.app"))
    static let leagueID = "mac-app:com.riotgames.leagueoflegends"

    @Test func macAppsNeedNoSteam() throws {
        let item = try #require(Library.compose(macApps: [Self.league], sizes: [Self.leagueID: 41], state: LibraryState()).first)
        #expect(item.id == Self.leagueID)
        #expect(item.origin == .macApp(bundleID: "com.riotgames.leagueoflegends"))
        #expect(item.appID == nil)
        #expect(item.store == nil)
        #expect(item.isMac)
        #expect(item.artKey == "com.riotgames.leagueoflegends")
        #expect(item.installDir.path == "/Applications/League of Legends.app")
        #expect(item.sizeOnDisk == 41)
        #expect(item.playtimeMinutes == nil)
        #expect(item.lastPlayed == nil)
        #expect(!item.hasAntiCheat)
        #expect(Library.compose(macApps: [Self.league], sizes: [:], state: LibraryState()).first?.sizeOnDisk == 0)
    }

    @Test func steamGamesKeepTheirNumber() {
        let mac = LibraryItem(id: "steam-mac:7", appID: 7, name: "G", installDir: URL(filePath: "/x"), sizeOnDisk: 0,
                              lastPlayed: nil, playtimeMinutes: nil, isFavorite: false, hasAntiCheat: false, store: .mac)
        #expect(mac.appID == 7)
        #expect(mac.store == .mac)
        #expect(mac.isMac)
        #expect(mac.artKey == "7")
        #expect(!item("w", "W", lastPlayed: nil).isMac)
    }

    @Test func macAppSessionsCount() {
        var state = LibraryState()
        state.toggleFavorite(Self.leagueID)
        state.record(PlaySession(itemID: Self.leagueID, start: t0, end: t0 + 1800))
        state.record(PlaySession(itemID: Self.leagueID, start: t0 + 5000, end: t0 + 5600))
        state.record(PlaySession(itemID: "steam-win:1", start: t0 + 9000, end: t0 + 9600))
        let item = Library.compose(macApps: [Self.league], sizes: [:], state: state)[0]
        #expect(item.playtimeMinutes == 40)
        #expect(item.lastPlayed == t0 + 5000)
        #expect(item.isFavorite)
    }

    /// Steam keeps the total of its games; for these Unbound is the only one that does.
    @Test func macAppPlaytimeOutlivesTheSessionCap() throws {
        var state = LibraryState()
        state.record(PlaySession(itemID: Self.leagueID, start: t0, end: t0 + 3600))
        for n in 1...205 {
            state.record(PlaySession(itemID: "steam-win:1", start: t0 + Double(n) * 5000, end: t0 + Double(n) * 5000 + 60))
        }
        #expect(!state.sessions.contains { $0.itemID == Self.leagueID })
        state = try JSONDecoder().decode(LibraryState.self, from: JSONEncoder().encode(state))
        let item = Library.compose(macApps: [Self.league], sizes: [:], state: state)[0]
        #expect(item.playtimeMinutes == 60)
        #expect(item.lastPlayed == t0)
        #expect(state.pastPlay.count == 1)
    }

    @Test func hiddenGamesLeaveHome() {
        var state = LibraryState()
        state.toggleHidden(Self.leagueID)
        var hidden = Library.compose(macApps: [Self.league], sizes: [:], state: state)[0]
        #expect(hidden.isHidden)
        hidden.lastPlayed = t0
        let shown = item("a", "A", lastPlayed: nil)
        #expect(Library.homeRail([hidden, shown]).map(\.id) == ["a"])
        #expect(Library.homeTabs([hidden, shown], genres: [:]).map(\.games) == [["a"]])
    }

    @Test func hiddenGamesGoLastInTheGrid() {
        var hidden = item("h", "Aaa", lastPlayed: nil, favorite: true)
        hidden.isHidden = true
        let items = [hidden, item("z", "Zeta", lastPlayed: nil), item("b", "Beta", lastPlayed: nil)]
        #expect(Library.grid(items).map(\.id) == ["b", "z", "h"])
    }

    @Test func toggleHiddenTwiceShowsIt() {
        var state = LibraryState()
        state.toggleHidden("x")
        #expect(state.hidden == ["x"])
        state.toggleHidden("x")
        #expect(state.hidden.isEmpty)
    }

    @Test func readsStateWithoutHidden() throws {
        let paths = AppPaths.temp()
        try FileManager.default.createDirectory(at: paths.libraryState.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(#"{"favorites":["steam-win:1"],"preferWindows":[7],"sessions":[]}"#.utf8).write(to: paths.libraryState)
        let state = LibraryStateStore(paths: paths).load()
        #expect(state.favorites == ["steam-win:1"])
        #expect(state.preferWindows == [7])
        #expect(state.hidden.isEmpty)
    }
}
