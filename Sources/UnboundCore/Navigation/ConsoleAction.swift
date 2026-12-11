/// What the controller or keyboard asked for, independent of the device.
public enum ConsoleAction: Sendable, Equatable {
    case up, down, left, right
    case confirm, back, options
    case previousSection, nextSection
    case menu
}

/// The full-screen view under any page or dialog: Home's genre tabs, or the Library grid.
public enum ConsoleScreen: Sendable, Equatable {
    case home, library
}

public enum PageOption: Int, CaseIterable, Sendable {
    case favorite, files, uninstall
}

public enum PageTab: Int, CaseIterable, Sendable {
    case play, achievements, manage
}

/// The focused control on the game page: "Jugar" on the right, or something in the left column.
public enum PageFocus: Sendable, Equatable {
    case playButton
    case filter(AchievementFilter)
    /// An index in the list as filtered by `OpenPage.filter`.
    case achievement(Int)
    case option(PageOption)
}

public struct OpenPage: Sendable, Equatable {
    public var itemID: String
    public var tab: PageTab
    public var focus: PageFocus
    /// The achievement filter applied; it stays while the page is open.
    public var filter: AchievementFilter
    /// Where ← from "Jugar" goes back to.
    public internal(set) var lastLeft: PageFocus?
    /// Which achievements are unlocked, in display order; nil when the game shows none.
    public internal(set) var unlocked: [Bool]?

    public init(itemID: String, tab: PageTab = .play, focus: PageFocus = .playButton, filter: AchievementFilter = .all) {
        self.itemID = itemID
        self.tab = tab
        self.focus = focus
        self.filter = filter
    }
}

public enum DialogKind: Sendable, Equatable {
    case menu
    case antiCheat(itemID: String)
    case opening(itemID: String)
    case openFailed(itemID: String)
    case foreignSteam(itemID: String)
    case closeSteamWhileDownloading
    /// Steam's small menu, from the Steam cover in the Library.
    case storeOptions
}

public enum DialogOption: Sendable, Equatable {
    case home, library
    case openSteam, closeSteam, quit
    case playAnyway, cancel, back
    case restartSteam, closeAnyway
}

public struct Dialog: Sendable, Equatable {
    public var kind: DialogKind
    public var options: [DialogOption]
    public var focused: Int

    public init(kind: DialogKind, options: [DialogOption], focused: Int = 0) {
        self.kind = kind
        self.options = options
        self.focused = focused
    }
}

/// Something the app has to do in response to an action.
public enum ConsoleCommand: Sendable, Equatable {
    case play(String)
    /// Play without asking about anti-cheat or how Steam was started.
    case forcePlay(String)
    case restartSteamAndPlay(String)
    case toggleFavorite(String)
    case revealFiles(String)
    case uninstall(String)
    case openSteam
    case installSteam
    case closeSteam
    case quit
    case dismissOpening
}
