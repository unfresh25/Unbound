/// What quitting Unbound does with Steam in its bottle.
/// Closing Steam closes everything in the bottle, so a running game or download is waited for,
/// except when the Mac itself is shutting down, restarting or logging out.
public enum QuitPlan: Sendable, Equatable {
    case quitNow
    case closeSteamThenQuit
    case waitForGame
    case waitForDownload

    /// `watchedGameRunning`: a Windows game Unbound started in its own bottle, which Steam's state says nothing about.
    public init(steamRunning: Bool, downloading: Bool, gameRunning: Bool, watchedGameRunning: Bool,
                systemShuttingDown: Bool) {
        if systemShuttingDown {
            self = steamRunning ? .closeSteamThenQuit : .quitNow
        } else if watchedGameRunning {
            self = .waitForGame
        } else if !steamRunning {
            self = .quitNow
        } else if gameRunning {
            self = .waitForGame
        } else if downloading {
            self = .waitForDownload
        } else {
            self = .closeSteamThenQuit
        }
    }
}
