import AppKit
import GameController
import SwiftUI
import UnboundCore

/// Turns the game controller and the keyboard into `ConsoleAction`s.
/// Controllers GameController knows come through it; other gamepads (PDP, HORI…) are read from HID,
/// but only when GameController has none, so no pad is heard twice.
/// It never listens in the background: while a game is in front, Unbound hears nothing.
@Observable
final class InputController {
    var onAction: (ConsoleAction) -> Void = { _ in }
    /// Any button, trigger or stick on the pad, mapped to an action or not (stick drift excluded).
    var onAnyInput: () -> Void = {}
    private(set) var controllerConnected = false

    @ObservationIgnored private var controller: GCController?
    @ObservationIgnored private var stick = StickRepeater()
    @ObservationIgnored private var stickTask: Task<Void, Never>?
    @ObservationIgnored private var observers: [NSObjectProtocol] = []
    @ObservationIgnored private let hid = HIDGamepadReader()
    @ObservationIgnored private var hidPadName: String?
    @ObservationIgnored private var hidStick: (x: Float, y: Float) = (0, 0)
    @ObservationIgnored private var hidHatAction: ConsoleAction?
    /// Each extra HID axis's value when it last counted as input; a move away from it counts again.
    @ObservationIgnored private var hidAxisAnchors: [Int: Double] = [:]

    /// How far an analog element must move (0…1) to count as input, so drift doesn't.
    private static let activityDeadzone: Float = 0.3

    init() {
        GCController.shouldMonitorBackgroundEvents = false
        let center = NotificationCenter.default
        observers.append(center.addObserver(forName: .GCControllerDidBecomeCurrent, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.attach(GCController.current) }
        })
        observers.append(center.addObserver(forName: .GCControllerDidDisconnect, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.attach(GCController.current) }
        })
        attach(GCController.current ?? GCController.controllers().first)
        hid.onDevicesChanged = { [weak self] names in self?.hidPadsChanged(names) }
        hid.onEvent = { [weak self] event in self?.hidEvent(event) }
        observers.append(center.addObserver(forName: NSApplication.didResignActiveNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.setActive(false) }
        })
        observers.append(center.addObserver(forName: NSApplication.didBecomeActiveNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.setActive(true) }
        })
    }

    /// While another app is in front, the HID pad isn't read at all and any held stick is let go,
    /// so nothing stale fires when Unbound comes back.
    private func setActive(_ active: Bool) {
        hid.setListening(active)
        stickTask?.cancel()
        stickTask = nil
        stick = StickRepeater()
        hidStick = (0, 0)
        hidHatAction = nil
        hidAxisAnchors = [:]
    }

    // MARK: - Glyphs

    func glyph(for action: ConsoleAction) -> ButtonGlyph {
        if let controller, let symbol = symbol(for: action, on: controller) {
            return .symbol(filledSymbol(symbol))
        }
        if usingHID, let symbol = hidSymbol(for: action) {
            return .symbol(filledSymbol(symbol))
        }
        return .key(keyLabel(for: action))
    }

    private func symbol(for action: ConsoleAction, on controller: GCController) -> String? {
        let name: String
        switch action {
        case .confirm: name = GCInputButtonA
        case .back: name = GCInputButtonB
        case .options: name = GCInputButtonY
        case .previousSection: name = GCInputLeftShoulder
        case .nextSection: name = GCInputRightShoulder
        case .menu: name = GCInputButtonMenu
        case .up, .down, .left, .right: return "dpad"
        }
        return controller.physicalInputProfile.buttons[name]?.sfSymbolsName ?? fallbackSymbol(for: action)
    }

    private func fallbackSymbol(for action: ConsoleAction) -> String? {
        switch action {
        case .confirm: "a.circle"
        case .back: "b.circle"
        case .options: "y.circle"
        case .previousSection: "lb.rectangle.roundedbottom"
        case .nextSection: "rb.rectangle.roundedbottom"
        case .menu: "line.3.horizontal.circle"
        default: nil
        }
    }

    /// HID pads go by position, so the glyph names the button at that position.
    /// Switch pads print Nintendo's letters (bottom B, right A, top X); others get the Xbox ones.
    private func hidSymbol(for action: ConsoleAction) -> String? {
        guard hidPadName?.localizedCaseInsensitiveContains("switch") == true else {
            switch action {
            case .up, .down, .left, .right: return "dpad"
            default: return fallbackSymbol(for: action)
            }
        }
        switch action {
        case .confirm: return "b.circle"
        case .back: return "a.circle"
        case .options: return "x.circle"
        case .previousSection: return "l.rectangle.roundedbottom"
        case .nextSection: return "r.rectangle.roundedbottom"
        case .menu: return "plus.circle"
        case .up, .down, .left, .right: return "dpad"
        }
    }

    private func keyLabel(for action: ConsoleAction) -> String {
        switch action {
        case .confirm: "Enter"
        case .back: "Esc"
        case .options: "O"
        case .previousSection: "Q"
        case .nextSection: "E"
        case .menu: "M"
        case .up, .down, .left, .right: "←↑↓→"
        }
    }

    // MARK: - Keyboard

    func keyboardAction(for press: KeyPress) -> ConsoleAction? {
        switch press.key {
        case .upArrow: return .up
        case .downArrow: return .down
        case .leftArrow: return .left
        case .rightArrow: return .right
        case .return, .space: return .confirm
        case .escape: return .back
        default: break
        }
        switch press.characters.lowercased() {
        case "o": return .options
        case "q": return .previousSection
        case "e": return .nextSection
        case "m": return .menu
        default: return nil
        }
    }

    // MARK: - Controller

    private func attach(_ newController: GCController?) {
        guard newController !== controller else { return }
        controller = newController
        controllerConnected = newController != nil || hidPadName != nil
        stickTask?.cancel()
        stickTask = nil
        stick = StickRepeater()
        guard let gamepad = newController?.extendedGamepad else { return }

        bind(gamepad.buttonA, .confirm)
        bind(gamepad.buttonB, .back)
        bind(gamepad.buttonY, .options)
        bind(gamepad.leftShoulder, .previousSection)
        bind(gamepad.rightShoulder, .nextSection)
        bind(gamepad.buttonMenu, .menu)
        bind(gamepad.dpad.up, .up)
        bind(gamepad.dpad.down, .down)
        bind(gamepad.dpad.left, .left)
        bind(gamepad.dpad.right, .right)
        gamepad.leftThumbstick.valueChangedHandler = { [weak self] _, x, y in
            MainActor.assumeIsolated { self?.stickMoved(x: x, y: y) }
        }
        // Every element, including the ones with no action (X, triggers, right stick).
        gamepad.valueChangedHandler = { [weak self] _, element in
            MainActor.assumeIsolated {
                if Self.isActive(element) { self?.onAnyInput() }
            }
        }
    }

    /// A press, or an analog element pushed past the deadzone.
    private static func isActive(_ element: GCControllerElement) -> Bool {
        switch element {
        case let button as GCControllerButtonInput: button.value > activityDeadzone
        case let pad as GCControllerDirectionPad: max(abs(pad.xAxis.value), abs(pad.yAxis.value)) > activityDeadzone
        case let axis as GCControllerAxisInput: abs(axis.value) > activityDeadzone
        default: false
        }
    }

    private func bind(_ button: GCControllerButtonInput, _ action: ConsoleAction) {
        button.pressedChangedHandler = { [weak self] _, _, pressed in
            guard pressed else { return }
            MainActor.assumeIsolated { self?.onAction(action) }
        }
    }

    /// The first move fires at once; holding the stick repeats via a short poll that stops when it's released.
    private func stickMoved(x: Float, y: Float) {
        if let action = stick.update(x: x, y: y, at: ProcessInfo.processInfo.systemUptime) {
            onAction(action)
        }
        guard stick.isActive, stickTask == nil else { return }
        stickTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(16))
                guard let self, let (x, y) = self.currentStick() else { return }
                if let action = self.stick.update(x: x, y: y, at: ProcessInfo.processInfo.systemUptime) {
                    self.onAction(action)
                }
                if !self.stick.isActive { self.stickTask = nil; return }
            }
        }
    }

    /// Where the left stick is now (y positive up), from whichever source is driving.
    private func currentStick() -> (Float, Float)? {
        if let pad = controller?.extendedGamepad {
            return (pad.leftThumbstick.xAxis.value, pad.leftThumbstick.yAxis.value)
        }
        guard usingHID, NSApp.isActive else { return nil }
        return hidStick
    }

    // MARK: - Generic HID pads

    private var usingHID: Bool { controller == nil && hidPadName != nil }

    private func hidPadsChanged(_ names: [String]) {
        hidPadName = names.first
        hidStick = (0, 0)
        hidHatAction = nil
        hidAxisAnchors = [:]
        controllerConnected = controller != nil || hidPadName != nil
    }

    private func hidEvent(_ event: HIDGamepadReader.Event) {
        // A game in front owns the pad; Unbound only listens while it's the active app.
        guard usingHID, NSApp.isActive else { return }
        switch event {
        case let .button(usage, pressed):
            guard pressed else { return }
            onAnyInput()
            if let action = HIDGamepad.action(forButton: usage) { onAction(action) }
        case let .hat(value, min, max):
            // Fire once per new direction; passing through a diagonal or centre re-arms it.
            let inRange = value >= min && value <= max
            if inRange { onAnyInput() }
            let action = HIDGamepad.action(forHat: value, min: min, max: max)
            if let action, action != hidHatAction { onAction(action) }
            hidHatAction = action
        case let .axis(usage, value, min, max):
            let position = Float(HIDGamepad.axis(value, min: min, max: max))
            if abs(position) > Self.activityDeadzone { onAnyInput() }
            if usage == kHIDUsage_GD_X { hidStick.x = position } else { hidStick.y = -position }
            stickMoved(x: hidStick.x, y: hidStick.y)
        case let .otherAxis(usage, value, min, max):
            // Triggers rest at one end and sticks in the middle, so this counts movement, not position.
            let position = HIDGamepad.axis(value, min: min, max: max)
            guard let anchor = hidAxisAnchors[usage] else {
                hidAxisAnchors[usage] = position
                return
            }
            guard abs(position - anchor) > Double(Self.activityDeadzone) else { return }
            hidAxisAnchors[usage] = position
            onAnyInput()
        }
    }
}
