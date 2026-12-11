import Testing
@testable import UnboundCore

/// What quitting Unbound does with Steam (review #2, #6).
@Suite struct QuitPlanTests {
    func plan(steam: Bool = true, downloading: Bool = false, game: Bool = false, watched: Bool = false,
              shutdown: Bool = false) -> QuitPlan {
        QuitPlan(steamRunning: steam, downloading: downloading, gameRunning: game,
                 watchedGameRunning: watched, systemShuttingDown: shutdown)
    }

    @Test func quitsAtOnceWhenSteamIsNotRunning() {
        #expect(plan(steam: false, downloading: true, game: true) == .quitNow)
    }

    @Test func closesSteamWhenNothingIsGoingOn() {
        #expect(plan() == .closeSteamThenQuit)
    }

    @Test func waitsForADownload() {
        #expect(plan(downloading: true) == .waitForDownload)
    }

    @Test func neverKillsARunningGame() {
        #expect(plan(game: true) == .waitForGame)
        #expect(plan(downloading: true, game: true) == .waitForGame)
    }

    @Test func shutdownNeverWaits() {
        #expect(plan(downloading: true, game: true, shutdown: true) == .closeSteamThenQuit)
    }

    @Test func waitsForAWatchedWindowsGameEvenWithoutSteam() {
        #expect(plan(steam: false, watched: true) == .waitForGame)
        #expect(plan(steam: false, watched: true, shutdown: true) == .quitNow)
        #expect(plan(watched: true, shutdown: true) == .closeSteamThenQuit)
    }
}
