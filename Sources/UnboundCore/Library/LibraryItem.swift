import Foundation

/// Where a game comes from.
public enum GameOrigin: Sendable, Equatable {
    case steam(appID: Int, store: SteamStore)
    /// An app in the Mac's Applications folders.
    case macApp(bundleID: String)
    /// A Windows game Unbound installed into a bottle of its own. `artAppID` is the same game
    /// in the Steam store, for its artwork, genres and trailer.
    case windows(bottleID: String, isGOG: Bool, artAppID: Int?)
}

/// A game in Unbound's library, as the console shows it.
public struct LibraryItem: Sendable, Equatable, Identifiable {
    public var id: String
    public var origin: GameOrigin
    public var name: String
    public var installDir: URL
    public var sizeOnDisk: Int64
    public var lastPlayed: Date?
    public var playtimeMinutes: Int?
    public var isFavorite: Bool
    public var hasAntiCheat: Bool
    public var isHidden: Bool

    public init(id: String, origin: GameOrigin, name: String, installDir: URL, sizeOnDisk: Int64, lastPlayed: Date?,
                playtimeMinutes: Int?, isFavorite: Bool, hasAntiCheat: Bool = false, isHidden: Bool = false) {
        self.id = id
        self.origin = origin
        self.name = name
        self.installDir = installDir
        self.sizeOnDisk = sizeOnDisk
        self.lastPlayed = lastPlayed
        self.playtimeMinutes = playtimeMinutes
        self.isFavorite = isFavorite
        self.hasAntiCheat = hasAntiCheat
        self.isHidden = isHidden
    }

    /// A game from one of the Steams.
    public init(id: String, appID: Int, name: String, installDir: URL, sizeOnDisk: Int64, lastPlayed: Date?,
                playtimeMinutes: Int?, isFavorite: Bool, hasAntiCheat: Bool, store: SteamStore = .windows) {
        self.init(id: id, origin: .steam(appID: appID, store: store), name: name, installDir: installDir,
                  sizeOnDisk: sizeOnDisk, lastPlayed: lastPlayed, playtimeMinutes: playtimeMinutes,
                  isFavorite: isFavorite, hasAntiCheat: hasAntiCheat)
    }

    /// The game's number in Steam; nil for a game from outside Steam.
    public var appID: Int? {
        if case .steam(let appID, _) = origin { appID } else { nil }
    }

    /// The Steam it comes from; nil for a game from outside Steam.
    public var store: SteamStore? {
        if case .steam(_, let store) = origin { store } else { nil }
    }

    /// Runs natively, outside Wine.
    public var isMac: Bool {
        switch origin {
        case .steam(_, let store): store == .mac
        case .macApp: true
        case .windows: false
        }
    }

    /// An app from the Mac's Applications folders.
    public var isMacApp: Bool {
        if case .macApp = origin { true } else { false }
    }

    /// A Windows game Unbound installed.
    public var isWindowsGame: Bool {
        if case .windows = origin { true } else { false }
    }

    /// Its number in the Steam store, for artwork, genres and trailer: its own, or the one found
    /// for a Windows game from elsewhere.
    public var storeAppID: Int? {
        switch origin {
        case .steam(let appID, _): appID
        case .macApp: nil
        case .windows(_, _, let artAppID): artAppID
        }
    }

    /// What its artwork is filed under. The two copies of a Steam game share it.
    public var artKey: String {
        switch origin {
        case .steam(let appID, _): "\(appID)"
        case .macApp(let bundleID): bundleID
        case .windows(let bottleID, _, let artAppID): artAppID.map { "\($0)" } ?? bottleID
        }
    }

    private static let macAppPrefix = "mac-app:"
    public static func macAppID(_ bundleID: String) -> String { macAppPrefix + bundleID }

    private static let windowsGamePrefix = "windows-game:"
    public static func windowsGameID(_ bottleID: String) -> String { windowsGamePrefix + bottleID }

    /// Games only Unbound keeps the playtime of: nobody else remembers their old sessions.
    static func isTrackedByUnbound(_ id: String) -> Bool {
        id.hasPrefix(macAppPrefix) || id.hasPrefix(windowsGamePrefix)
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

    /// The Mac apps as games. Only Unbound knows how long they were played. `sizes` is by item id;
    /// one not measured yet counts as 0.
    public static func compose(macApps: [MacApp], sizes: [String: Int64], state: LibraryState) -> [LibraryItem] {
        macApps.map { app in
            let id = LibraryItem.macAppID(app.bundleID)
            let (minutes, lastPlayed) = unboundPlay(id, state: state)
            return LibraryItem(id: id, origin: .macApp(bundleID: app.bundleID), name: app.name, installDir: app.url,
                               sizeOnDisk: sizes[id] ?? 0, lastPlayed: lastPlayed, playtimeMinutes: minutes,
                               isFavorite: state.favorites.contains(id), isHidden: state.hidden.contains(id))
        }
    }

    /// The Windows games Unbound installed. Like Mac apps, only Unbound knows how long they were played.
    public static func compose(windowsGames: [InstalledGame], paths: AppPaths, sizes: [String: Int64],
                               state: LibraryState) -> [LibraryItem] {
        let store = WindowsGameStore(paths: paths)
        return windowsGames.map { installed in
            let id = LibraryItem.windowsGameID(installed.bottleID)
            let game = installed.game
            let (minutes, lastPlayed) = unboundPlay(id, state: state)
            return LibraryItem(id: id, origin: .windows(bottleID: installed.bottleID, isGOG: game.gogID != nil,
                                                         artAppID: game.steamAppID),
                               name: game.name, installDir: store.driveC(installed.bottleID).appending(path: game.folder),
                               sizeOnDisk: sizes[id] ?? 0, lastPlayed: lastPlayed, playtimeMinutes: minutes,
                               isFavorite: state.favorites.contains(id))
        }
    }

    /// Playtime and last play of a game only Unbound watches: its sessions plus what was dropped from them.
    private static func unboundPlay(_ id: String, state: LibraryState) -> (minutes: Int?, lastPlayed: Date?) {
        let sessions = state.sessions.filter { $0.itemID == id }
        let past = state.pastPlay[id]
        let seconds = sessions.reduce(past?.seconds ?? 0) { $0 + $1.end.timeIntervalSince($1.start) }
        return (sessions.isEmpty && past == nil ? nil : Int(seconds / 60),
                (sessions.map(\.start) + [past?.lastStart].compactMap { $0 }).max())
    }

    /// One entry per game: the Mac copy wins unless the owner chose to play the Windows one.
    public static func merge(windows: [LibraryItem], mac: [LibraryItem], preferWindows: Set<Int>) -> MergedLibrary {
        let macByApp = Dictionary(mac.compactMap { item in item.appID.map { ($0, item) } }, uniquingKeysWith: { a, _ in a })
        let windowsApps = Set(windows.compactMap(\.appID))
        var items: [LibraryItem] = []
        var withOtherCopy: Set<String> = []
        for item in windows {
            guard let appID = item.appID, let macItem = macByApp[appID] else {
                items.append(item)
                continue
            }
            let chosen = preferWindows.contains(appID) ? item : macItem
            items.append(chosen)
            withOtherCopy.insert(chosen.id)
        }
        items += mac.filter { item in !(item.appID.map(windowsApps.contains) ?? false) }
        return MergedLibrary(items: items, withOtherCopy: withOtherCopy)
    }

    /// Favorites first, then most recently played; never-played games last. Hidden games stay out.
    public static func homeRail(_ items: [LibraryItem], limit: Int = 10) -> [LibraryItem] {
        Array(items.filter { !$0.isHidden }.sorted { a, b in
            if a.isFavorite != b.isFavorite { return a.isFavorite }
            switch (a.lastPlayed, b.lastPlayed) {
            case let (x?, y?) where x != y: return x > y
            case (_?, nil): return true
            case (nil, _?): return false
            default: return a.name.localizedStandardCompare(b.name) == .orderedAscending
            }
        }.prefix(limit))
    }

    /// Favorites first, then alphabetical; hidden games after all the others.
    public static func grid(_ items: [LibraryItem]) -> [LibraryItem] {
        items.sorted { a, b in
            if a.isHidden != b.isHidden { return b.isHidden }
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
            for genre in item.storeAppID.flatMap({ genres[$0] }) ?? [] where seen.insert(genre.id).inserted {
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
