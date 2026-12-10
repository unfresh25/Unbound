import Testing
@testable import UnboundCore

@Suite struct HIDGamepadTests {
    @Test func buttonsGoByPosition() {
        // Generic HID pads (DirectInput layout, PDP/HORI Switch pads): 1 left, 2 bottom, 3 right, 4 top.
        #expect(HIDGamepad.action(forButton: 2) == .confirm)
        #expect(HIDGamepad.action(forButton: 3) == .back)
        #expect(HIDGamepad.action(forButton: 4) == .options)
        #expect(HIDGamepad.action(forButton: 5) == .previousSection)
        #expect(HIDGamepad.action(forButton: 6) == .nextSection)
        #expect(HIDGamepad.action(forButton: 10) == .menu)
        #expect(HIDGamepad.action(forButton: 1) == nil)
        #expect(HIDGamepad.action(forButton: 13) == nil)
    }

    @Test func hatGivesFourDirectionsAndIgnoresTheRest() {
        #expect(HIDGamepad.action(forHat: 0, min: 0, max: 7) == .up)
        #expect(HIDGamepad.action(forHat: 2, min: 0, max: 7) == .right)
        #expect(HIDGamepad.action(forHat: 4, min: 0, max: 7) == .down)
        #expect(HIDGamepad.action(forHat: 6, min: 0, max: 7) == .left)
        #expect(HIDGamepad.action(forHat: 1, min: 0, max: 7) == nil)  // diagonal
        #expect(HIDGamepad.action(forHat: 8, min: 0, max: 7) == nil)  // centred (null state)
        #expect(HIDGamepad.action(forHat: 3, min: 1, max: 8) == .right)  // 1-based hats
    }

    @Test func axisNormalisesToMinusOneOne() {
        #expect(HIDGamepad.axis(0, min: 0, max: 255) == -1)
        #expect(HIDGamepad.axis(255, min: 0, max: 255) == 1)
        #expect(abs(HIDGamepad.axis(128, min: 0, max: 255)) < 0.01)
        #expect(HIDGamepad.axis(5, min: 5, max: 5) == 0)
    }
}
