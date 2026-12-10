import Foundation
import UnboundCore

/// Process checks for the play flow. Listing processes reads every process's arguments and
/// environment, so the periodic check runs off the main thread.
nonisolated enum PlayWatch {
    @concurrent
    static func isRunning(installDirName: String, prefix: URL) async -> Bool {
        GameDetector.isRunning(installDirName: installDirName, prefix: prefix, in: SystemProcessLister().snapshot())
    }

    /// Synchronous on purpose: it runs once, right when the player presses Play, and has to
    /// finish before the "Opening…" panel appears.
    static func steamEnvironment(prefix: URL) -> SteamEnvironmentStatus {
        GameDetector.steamEnvironment(prefix: prefix, in: SystemProcessLister().snapshot())
    }
}
