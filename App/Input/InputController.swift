import GameController
import SwiftUI
import UnboundCore

/// Turns the game controller and the keyboard into `ConsoleAction`s.
/// It never asks for background events: while a game is in front, Unbound hears nothing.
@Observable
final class InputController {
    var onAction: (ConsoleAction) -> Void = { _ in }
    private(set) var controllerConnected = false

    @ObservationIgnored private var controller: GCController?
    @ObservationIgnored private var stick = StickRepeater()
    @ObservationIgnored private var stickTask: Task<Void, Never>?
    @ObservationIgnored private var observers: [NSObjectProtocol] = []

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
    }

    // MARK: - Glyphs

    func glyph(for action: ConsoleAction) -> ButtonGlyph {
        if let controller, let symbol = symbol(for: action, on: controller) {
            return .symbol(symbol)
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
        case .previousSection: "lb.rectangle.roundedtop"
        case .nextSection: "rb.rectangle.roundedtop"
        case .menu: "line.3.horizontal.circle"
        default: nil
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
        controllerConnected = newController != nil
        stickTask?.cancel()
        stickTask = nil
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
                guard let self, let pad = self.controller?.extendedGamepad else { return }
                let x = pad.leftThumbstick.xAxis.value
                let y = pad.leftThumbstick.yAxis.value
                if let action = self.stick.update(x: x, y: y, at: ProcessInfo.processInfo.systemUptime) {
                    self.onAction(action)
                }
                if !self.stick.isActive { self.stickTask = nil; return }
            }
        }
    }
}
