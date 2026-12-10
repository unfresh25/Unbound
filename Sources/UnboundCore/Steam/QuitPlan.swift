/// What quitting Unbound does with Steam in its bottle.
/// Closing Steam closes everything in the bottle, so a running game or download is waited for,
/// except when the Mac itself is shutting down, restarting or logging out.
public enum QuitPlan: Sendable, Equatable {
    case quitNow
    case closeSteamThenQuit
    case waitForGame
    case waitForDownload

    public init(steamRunning: Bool, downloading: Bool, gameRunning: Bool, systemShuttingDown: Bool) {
        if !steamRunning {
            self = .quitNow
        } else if systemShuttingDown {
            self = .closeSteamThenQuit
        } else if gameRunning {
            self = .waitForGame
        } else if downloading {
            self = .waitForDownload
        } else {
            self = .closeSteamThenQuit
        }
    }
}
