/// What the controller or keyboard asked for, independent of the device.
public enum ConsoleAction: Sendable, Equatable {
    case up, down, left, right
    case confirm, back, options
    case previousSection, nextSection
    case menu
}

public enum ConsoleSection: Int, CaseIterable, Sendable {
    case home, games, add
}

/// A card in Home's top row: a game, or the Steam card ("Open Steam" / "Install Steam").
public enum RailEntry: Sendable, Equatable {
    case game(String)
    case steam
}

public enum HomeFocus: Sendable, Equatable {
    case rail(Int)
    case play
    case more
}

public enum PageOption: Int, CaseIterable, Sendable {
    case favorite, files, uninstall
}

public enum PageFocus: Sendable, Equatable {
    case play
    case option(Int)
}

public struct OpenPage: Sendable, Equatable {
    public var itemID: String
    public var focus: PageFocus

    public init(itemID: String, focus: PageFocus) {
        self.itemID = itemID
        self.focus = focus
    }
}

public enum DialogKind: Sendable, Equatable {
    case menu
    case antiCheat(itemID: String)
    case opening(itemID: String)
    case openFailed(itemID: String)
    case foreignSteam(itemID: String)
    case closeSteamWhileDownloading
}

public enum DialogOption: Sendable, Equatable {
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
