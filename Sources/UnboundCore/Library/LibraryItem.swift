import Foundation

/// A game in Unbound's library, as the console shows it.
public struct LibraryItem: Sendable, Equatable, Identifiable {
    public var id: String
    public var appID: Int
    public var name: String
    public var installDir: URL
    public var sizeOnDisk: Int64
    public var lastPlayed: Date?
    public var playtimeMinutes: Int?
    public var isFavorite: Bool
    public var hasAntiCheat: Bool
    public var store: SteamStore

    public init(id: String, appID: Int, name: String, installDir: URL, sizeOnDisk: Int64, lastPlayed: Date?,
                playtimeMinutes: Int?, isFavorite: Bool, hasAntiCheat: Bool, store: SteamStore = .windows) {
        self.id = id
        self.appID = appID
        self.name = name
        self.installDir = installDir
        self.sizeOnDisk = sizeOnDisk
        self.lastPlayed = lastPlayed
        self.playtimeMinutes = playtimeMinutes
        self.isFavorite = isFavorite
        self.hasAntiCheat = hasAntiCheat
        self.store = store
    }

    public static func steamWindowsID(_ appID: Int) -> String { "steam-win:\(appID)" }
    public static func steamMacID(_ appID: Int) -> String { "steam-mac:\(appID)" }
    /// Both ids a game can have: favorites and sessions of either belong to it.
    public static func steamIDs(_ appID: Int) -> [String] { [steamWindowsID(appID), steamMacID(appID)] }

    public static func steamID(_ appID: Int, store: SteamStore) -> String {
        store == .mac ? steamMacID(appID) : steamWindowsID(appID)
    }
}

/// The Windows and Mac lists made into one: one entry per game, and which entries have a copy
/// in the other Steam too.
public struct MergedLibrary: Sendable, Equatable {
    public var items: [LibraryItem]
    public var withOtherCopy: Set<String>

    public init(items: [LibraryItem], withOtherCopy: Set<String>) {
        self.items = items
        self.withOtherCopy = withOtherCopy
    }
}

public enum Library {
    /// Steam is the source of truth. Unbound's own sessions only fill the gap until Steam writes its files,
    /// so the result is never less than what Steam says.
    /// A game installed in both Steams is one game: sessions and the favorite of either id count.
    public static func compose(apps: [SteamApp], playtime: (SteamApp) -> Int?, steamWroteAt: Date?,
                               state: LibraryState, store: SteamStore = .windows) -> [LibraryItem] {
        apps.map { app in
            let id = LibraryItem.steamID(app.appID, store: store)
            let ids = Set(LibraryItem.steamIDs(app.appID))
            let sessions = state.sessions.filter { ids.contains($0.itemID) }
            let lastSession = sessions.map(\.start).max()
            let lastPlayed = [app.lastPlayed, lastSession].compactMap { $0 }.max()
            let unseen = sessions.filter { s in steamWroteAt.map { s.end > $0 } ?? true }
            let extraMinutes = Int(unseen.reduce(0) { $0 + $1.end.timeIntervalSince($1.start) } / 60)
            let steamMinutes = playtime(app)
            let minutes: Int? = steamMinutes == nil && extraMinutes == 0 ? nil : (steamMinutes ?? 0) + extraMinutes
            return LibraryItem(id: id, appID: app.appID, name: app.name, installDir: app.installDir,
                               sizeOnDisk: app.sizeOnDisk, lastPlayed: lastPlayed, playtimeMinutes: minutes,
                               isFavorite: !state.favorites.isDisjoint(with: ids),
                               hasAntiCheat: store == .windows && app.hasAntiCheat, store: store)
        }
    }

    /// One entry per game: the Mac copy wins unless the owner chose to play the Windows one.
    public static func merge(windows: [LibraryItem], mac: [LibraryItem], preferWindows: Set<Int>) -> MergedLibrary {
        let macByApp = Dictionary(mac.map { ($0.appID, $0) }, uniquingKeysWith: { a, _ in a })
        let windowsApps = Set(windows.map(\.appID))
        var items: [LibraryItem] = []
        var withOtherCopy: Set<String> = []
        for item in windows {
            guard let macItem = macByApp[item.appID] else {
                items.append(item)
                continue
            }
            let chosen = preferWindows.contains(item.appID) ? item : macItem
            items.append(chosen)
            withOtherCopy.insert(chosen.id)
        }
        items += mac.filter { !windowsApps.contains($0.appID) }
        return MergedLibrary(items: items, withOtherCopy: withOtherCopy)
    }

    /// Favorites first, then most recently played; never-played games last.
    public static func homeRail(_ items: [LibraryItem], limit: Int = 10) -> [LibraryItem] {
        Array(items.sorted { a, b in
            if a.isFavorite != b.isFavorite { return a.isFavorite }
            switch (a.lastPlayed, b.lastPlayed) {
            case let (x?, y?) where x != y: return x > y
            case (_?, nil): return true
            case (nil, _?): return false
            default: return a.name.localizedStandardCompare(b.name) == .orderedAscending
            }
        }.prefix(limit))
    }

    /// Favorites first, then alphabetical.
    public static func grid(_ items: [LibraryItem]) -> [LibraryItem] {
        items.sorted { a, b in
            if a.isFavorite != b.isFavorite { return a.isFavorite }
            return a.name.localizedStandardCompare(b.name) == .orderedAscending
        }
    }
}

/// A tab on the home screen. `genre == nil` is "Todos".
public struct HomeTab: Sendable, Equatable {
    public var genre: Genre?
    public var games: [String]

    public init(genre: Genre?, games: [String]) {
        self.genre = genre
        self.games = games
    }
}

extension Library {
    /// "Todos" first, then one tab per genre of the installed games, most games first (ties by name).
    /// Each tab keeps `homeRail` order and is capped at `limit`. Genres are identified by id.
    public static func homeTabs(_ items: [LibraryItem], genres: [Int: [Genre]], limit: Int = 10) -> [HomeTab] {
        let ordered = homeRail(items, limit: items.count)
        var names: [String: Genre] = [:]
        var members: [String: [String]] = [:]
        for item in ordered {
            var seen = Set<String>()
            for genre in genres[item.appID] ?? [] where seen.insert(genre.id).inserted {
                if names[genre.id] == nil { names[genre.id] = genre }
                members[genre.id, default: []].append(item.id)
            }
        }
        let sorted = names.values.sorted { a, b in
            let (x, y) = (members[a.id]?.count ?? 0, members[b.id]?.count ?? 0)
            if x != y { return x > y }
            return a.name.localizedStandardCompare(b.name) == .orderedAscending
        }
        let all = HomeTab(genre: nil, games: ordered.prefix(limit).map(\.id))
        return [all] + sorted.map { HomeTab(genre: $0, games: Array((members[$0.id] ?? []).prefix(limit))) }
    }
}
