import Foundation
import Testing
@testable import UnboundCore

@Suite struct PlayTrackerTests {
    let t = Date(timeIntervalSince1970: 1_796_928_000)

    @Test func opensThenPlaysThenEnds() {
        var tracker = PlayTracker()
        tracker.start(itemID: "a", at: t)
        #expect(tracker.phase == .opening(itemID: "a", since: t))
        #expect(tracker.panelVisible)
        #expect(tracker.observe(gameRunning: false, at: t + 5) == nil)
        #expect(tracker.observe(gameRunning: true, at: t + 10) == .started(itemID: "a"))
        #expect(tracker.phase == .playing(itemID: "a", since: t + 10))
        #expect(tracker.observe(gameRunning: true, at: t + 300) == nil)
        #expect(tracker.observe(gameRunning: false, at: t + 600) == .ended(PlaySession(itemID: "a", start: t + 10, end: t + 600)))
        #expect(tracker.phase == .idle)
    }

    @Test func timesOutAfter60Seconds() {
        var tracker = PlayTracker()
        tracker.start(itemID: "a", at: t)
        #expect(tracker.observe(gameRunning: false, at: t + 59) == nil)
        #expect(tracker.observe(gameRunning: false, at: t + 61) == .timedOut(itemID: "a"))
        #expect(tracker.phase == .failed(itemID: "a"))
    }

    @Test func dismissKeepsWatching() {
        var tracker = PlayTracker()
        tracker.start(itemID: "a", at: t)
        tracker.dismissPanel()
        #expect(!tracker.panelVisible)
        #expect(tracker.observe(gameRunning: true, at: t + 20) == .started(itemID: "a"))
    }

    @Test func dismissedAndTimedOutGoesIdleSilently() {
        var tracker = PlayTracker()
        tracker.start(itemID: "a", at: t)
        tracker.dismissPanel()
        #expect(tracker.observe(gameRunning: false, at: t + 61) == nil)
        #expect(tracker.phase == .idle)
    }

    @Test func idleIgnoresObservations() {
        var tracker = PlayTracker()
        #expect(tracker.observe(gameRunning: true, at: t) == nil)
        #expect(tracker.phase == .idle)
    }

    @Test func startingAgainAfterFailureOpensAgain() {
        var tracker = PlayTracker()
        tracker.start(itemID: "a", at: t)
        _ = tracker.observe(gameRunning: false, at: t + 61)
        tracker.start(itemID: "a", at: t + 100)
        #expect(tracker.phase == .opening(itemID: "a", since: t + 100))
        #expect(tracker.panelVisible)
    }
}

extension PlayTrackerTests {
    /// A second Play while a launch is still watched must not start another (review #1).
    @Test func startIsIgnoredWhileALaunchIsWatched() {
        var t = PlayTracker()
        let t0 = Date(timeIntervalSince1970: 0)
        let first = t.start(itemID: "a", at: t0)
        #expect(first)
        #expect(t.isWatching)
        let second = t.start(itemID: "b", at: t0.addingTimeInterval(1))
        #expect(!second)
        #expect(t.phase == .opening(itemID: "a", since: t0))
        _ = t.observe(gameRunning: true, at: t0.addingTimeInterval(2))
        let whilePlaying = t.start(itemID: "a", at: t0.addingTimeInterval(3))
        #expect(!whilePlaying)
        _ = t.observe(gameRunning: false, at: t0.addingTimeInterval(4))
        #expect(!t.isWatching)
        let afterwards = t.start(itemID: "b", at: t0.addingTimeInterval(5))
        #expect(afterwards)
    }

    // MARK: - Games whose launcher restarts itself

    private func opened(mayRestart: Bool) -> PlayTracker {
        var tracker = PlayTracker()
        tracker.start(itemID: "mac-app:lol", at: t, mayRestart: mayRestart)
        _ = tracker.observe(gameRunning: true, at: t)
        return tracker
    }

    /// LoL's client closed and came back 30 s later while it opened.
    @Test func aRestartWhileOpeningIsNotTheEnd() {
        var tracker = opened(mayRestart: true)
        for s in stride(from: 5.0, through: 30, by: 5) {
            #expect(tracker.observe(gameRunning: false, at: t + s) == nil)
        }
        #expect(tracker.observe(gameRunning: true, at: t + 35) == nil)
        #expect(tracker.phase == .playing(itemID: "mac-app:lol", since: t))
    }

    @Test func closingSoonAfterOpeningEndsAfterTheGap() {
        var tracker = opened(mayRestart: true)
        _ = tracker.observe(gameRunning: true, at: t + 20)
        #expect(tracker.observe(gameRunning: false, at: t + 25) == nil)
        #expect(tracker.observe(gameRunning: false, at: t + 79) == nil)
        #expect(tracker.observe(gameRunning: false, at: t + 80)
            == .ended(PlaySession(itemID: "mac-app:lol", start: t, end: t + 20)))
        #expect(tracker.phase == .idle)
    }

    @Test func laterOnTheFirstMissEnds() {
        var tracker = opened(mayRestart: true)
        _ = tracker.observe(gameRunning: true, at: t + 120)
        #expect(tracker.observe(gameRunning: false, at: t + 125)
            == .ended(PlaySession(itemID: "mac-app:lol", start: t, end: t + 120)))
    }

    @Test func steamGamesStillEndAtOnce() {
        var tracker = opened(mayRestart: false)
        #expect(tracker.observe(gameRunning: false, at: t + 5)
            == .ended(PlaySession(itemID: "mac-app:lol", start: t, end: t + 5)))
    }

    /// Closed soon after opening: Play again, on it or another game, must not wait out the gap.
    @Test func aGapCanBeCutShort() {
        var tracker = opened(mayRestart: true)
        _ = tracker.observe(gameRunning: true, at: t + 20)
        let whileOpen = tracker.endIfUnseen()
        #expect(whileOpen == nil)
        #expect(tracker.isWatching)
        _ = tracker.observe(gameRunning: false, at: t + 25)
        let ended = tracker.endIfUnseen()
        #expect(ended == PlaySession(itemID: "mac-app:lol", start: t, end: t + 20))
        #expect(tracker.phase == .idle)
        let started = tracker.start(itemID: "other", at: t + 26)
        #expect(started)
        let whileOpening = tracker.endIfUnseen()
        #expect(whileOpening == nil)
    }

    @Test func comingBackEndsTheGap() {
        var tracker = opened(mayRestart: true)
        _ = tracker.observe(gameRunning: false, at: t + 5)
        _ = tracker.observe(gameRunning: true, at: t + 35)
        let ended = tracker.endIfUnseen()
        #expect(ended == nil)
        #expect(tracker.isWatching)
    }
}
