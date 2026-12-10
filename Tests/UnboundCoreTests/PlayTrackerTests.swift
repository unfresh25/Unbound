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
}
