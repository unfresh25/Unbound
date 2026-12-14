import Foundation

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
    /// `switchCopy` only shows for a game installed in both Steams; Desinstalar stays last.
    /// A Mac app has `hide` instead: Unbound doesn't delete apps.
    case favorite, files, switchCopy, uninstall, hide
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
    /// The game is installed in both Steams, so Gestionar offers to play the other copy.
    public internal(set) var hasOtherCopy = false

    /// The game is a Mac app from outside Steam.
    public internal(set) var isMacApp = false

    /// Gestionar's options, top to bottom.
    public var options: [PageOption] {
        if isMacApp { return [.favorite, .files, .hide] }
        return hasOtherCopy ? [.favorite, .files, .switchCopy, .uninstall] : [.favorite, .files, .uninstall]
    }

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
    /// A Steam's small menu, from its cover in the Library.
    case storeOptions(SteamStore)
    /// The installers found in Downloads, to pick one to install.
    case addGame([InstallerFile])
    /// Uninstalling a Windows game deletes it with its saved games: asked first.
    case confirmUninstall(itemID: String)
    /// Updating Unbound closes it and opens it again: asked first.
    case confirmUpdate(version: String)
}

public enum DialogOption: Sendable, Equatable {
    case home, library
    case openSteam, closeSteam, quit
    /// Adding Apple's D3DMetal, for DirectX 12 games.
    case directX12
    /// Updating Unbound itself.
    case update
    case playAnyway, cancel, back
    case restartSteam, closeAnyway
    /// An installer of the `addGame` panel, by its place in the list.
    case installer(Int)
    case chooseFile
    case uninstall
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
    /// Take a Mac app out of Home, or bring it back.
    case toggleHidden(String)
    case openSteam
    case installSteam
    case closeSteam
    case openMacSteam
    case closeMacSteam
    /// Play the game's other copy (Windows instead of Mac, or back).
    case switchCopy(String)
    /// Show how to add D3DMetal.
    case setUpD3DMetal
    /// Download the newer Unbound and reopen with it.
    case installUpdate
    case quit
    case dismissOpening
    /// Look for installers to offer.
    case addGame
    case install(URL)
    /// Pick an installer with macOS's file panel.
    case chooseInstallerFile
}
