import Foundation
import UnboundCore

/// Process checks for the play flow. Listing processes reads every process's arguments and
/// environment, so the periodic check runs off the main thread.
nonisolated enum PlayWatch {
    @concurrent
    static func isRunning(installDirName: String, prefix: URL) async -> Bool {
        GameDetector.isRunning(installDirName: installDirName, prefix: prefix, in: SystemProcessLister().snapshot())
    }

    /// A Windows game Unbound installed, in its own bottle.
    @concurrent
    static func isRunning(gameFolder: String, prefix: URL) async -> Bool {
        GameDetector.isRunning(gameFolder: gameFolder, prefix: prefix, in: SystemProcessLister().snapshot())
    }

    /// A native Mac game: a process outside Wine running from the game's folder.
    @concurrent
    static func isRunningNatively(installDir: URL) async -> Bool {
        GameDetector.isRunningNatively(installDir: installDir, in: SystemProcessLister().snapshot())
    }

    /// A Mac app, with whatever it starts from inside itself.
    @concurrent
    static func isAppRunning(_ app: URL) async -> Bool {
        GameDetector.isAppRunning(app, in: SystemProcessLister().snapshot())
    }

    /// One process listing for the whole library, for the quit check.
    @concurrent
    static func anyRunning(installDirNames: [String], prefix: URL) async -> Bool {
        let processes = SystemProcessLister().snapshot()
        return installDirNames.contains { GameDetector.isRunning(installDirName: $0, prefix: prefix, in: processes) }
    }

    /// Synchronous on purpose: it runs once, right when the player presses Play, and has to
    /// finish before the "Opening…" panel appears.
    static func steamEnvironment(prefix: URL, d3dMetal: Bool = false) -> SteamEnvironmentStatus {
        GameDetector.steamEnvironment(prefix: prefix, d3dMetal: d3dMetal, in: SystemProcessLister().snapshot())
    }
}
