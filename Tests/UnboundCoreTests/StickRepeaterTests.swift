import Testing
@testable import UnboundCore

@Suite struct StickRepeaterTests {
    @Test func deadzoneIgnoresSmallValues() {
        var stick = StickRepeater()
        #expect(stick.update(x: 0.3, y: 0, at: 0) == nil)
        #expect(stick.update(x: 0, y: -0.4, at: 0.1) == nil)
    }

    @Test func firesOnceThenRepeats() {
        var stick = StickRepeater()
        #expect(stick.update(x: 1, y: 0, at: 0) == .right)
        #expect(stick.update(x: 1, y: 0, at: 0.2) == nil)
        #expect(stick.update(x: 1, y: 0, at: 0.36) == .right)
        #expect(stick.update(x: 1, y: 0, at: 0.40) == nil)
        #expect(stick.update(x: 1, y: 0, at: 0.49) == .right)
    }

    @Test func dominantAxisWins() {
        var stick = StickRepeater()
        #expect(stick.update(x: 0.6, y: -0.9, at: 0) == .down)
        var up = StickRepeater()
        #expect(up.update(x: -0.2, y: 0.8, at: 0) == .up)
        var left = StickRepeater()
        #expect(left.update(x: -0.9, y: 0.6, at: 0) == .left)
    }

    @Test func releaseResets() {
        var stick = StickRepeater()
        #expect(stick.update(x: 1, y: 0, at: 0) == .right)
        #expect(stick.update(x: 0, y: 0, at: 0.05) == nil)
        #expect(stick.update(x: 1, y: 0, at: 0.1) == .right)
    }

    @Test func changingDirectionFiresImmediately() {
        var stick = StickRepeater()
        #expect(stick.update(x: 1, y: 0, at: 0) == .right)
        #expect(stick.update(x: 0, y: 1, at: 0.05) == .up)
    }

    @Test func isActiveOnlyOutsideDeadzone() {
        var stick = StickRepeater()
        _ = stick.update(x: 1, y: 0, at: 0)
        #expect(stick.isActive)
        _ = stick.update(x: 0.1, y: 0, at: 0.1)
        #expect(!stick.isActive)
    }
}
