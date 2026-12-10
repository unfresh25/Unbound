import Foundation
import Testing
@testable import UnboundCore

@Suite struct IdleTimerTests {
    let t0 = Date(timeIntervalSince1970: 1_000)

    @Test func startsAfterExactly30s() {
        var timer = IdleTimer(now: t0)
        #expect(timer.tick(at: t0.addingTimeInterval(29.9), eligible: true) == false)
        #expect(!timer.isPlaying)
        #expect(timer.tick(at: t0.addingTimeInterval(30), eligible: true) == true)
        #expect(timer.isPlaying)
    }

    @Test func keepsPlayingWithoutRetriggering() {
        var timer = IdleTimer(now: t0)
        _ = timer.tick(at: t0.addingTimeInterval(30), eligible: true)
        #expect(timer.tick(at: t0.addingTimeInterval(31), eligible: true) == false)
        #expect(timer.isPlaying)
    }

    @Test func inputStopsTrailerAndRestartsCount() {
        var timer = IdleTimer(now: t0)
        _ = timer.tick(at: t0.addingTimeInterval(30), eligible: true)
        let input = t0.addingTimeInterval(35)
        timer.noteInput(at: input)
        #expect(!timer.isPlaying)
        #expect(timer.tick(at: input.addingTimeInterval(29.9), eligible: true) == false)
        #expect(timer.tick(at: input.addingTimeInterval(30), eligible: true) == true)
    }

    @Test func notEligibleNeverStartsAndResets() {
        var timer = IdleTimer(now: t0)
        #expect(timer.tick(at: t0.addingTimeInterval(40), eligible: false) == false)
        #expect(!timer.isPlaying)
        // The last ineligible tick (t0+40) is where the count restarts.
        let last = t0.addingTimeInterval(40)
        #expect(timer.tick(at: last.addingTimeInterval(1), eligible: true) == false)
        #expect(timer.tick(at: last.addingTimeInterval(29.9), eligible: true) == false)
        #expect(timer.tick(at: last.addingTimeInterval(30), eligible: true) == true)
    }

    @Test func becomingIneligibleStopsPlayback() {
        var timer = IdleTimer(now: t0)
        _ = timer.tick(at: t0.addingTimeInterval(30), eligible: true)
        #expect(timer.tick(at: t0.addingTimeInterval(31), eligible: false) == false)
        #expect(!timer.isPlaying)
    }

    @Test func trailerEndedRestartsCount() {
        var timer = IdleTimer(now: t0)
        _ = timer.tick(at: t0.addingTimeInterval(30), eligible: true)
        let end = t0.addingTimeInterval(60)
        timer.trailerEnded(at: end)
        #expect(!timer.isPlaying)
        #expect(timer.tick(at: end.addingTimeInterval(29.9), eligible: true) == false)
        #expect(timer.tick(at: end.addingTimeInterval(30), eligible: true) == true)
    }
}
