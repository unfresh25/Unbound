import AppKit
import UnboundCore

/// Owns the console model, opens the console in full screen, and runs the quit flow: Steam closes with
/// Unbound unless a game is running or Steam is downloading. Then Unbound steps out of the Dock,
/// waits, and quits. A shutdown, restart or logout never waits.
final class AppDelegate: NSObject, NSApplicationDelegate {
    let model = ConsoleModel()

    private var enteredFullScreen = false
    private var waitingToQuit: Task<Void, Never>?
    private var quitApproved = false
    private var systemShuttingDown = false

    func applicationDidFinishLaunching(_ notification: Notification) {
        // The old "remember full screen" preference is gone: the console always opens full screen.
        UserDefaults.standard.removeObject(forKey: "console.fullScreen")
        NotificationCenter.default.addObserver(
            self, selector: #selector(didBecomeKey), name: NSWindow.didBecomeKeyNotification, object: nil)
        // SwiftUI may have made the window key before the app finished launching.
        if let window = Self.consoleWindow, window.isKeyWindow { enterFullScreen(window) }
        NSWorkspace.shared.notificationCenter.addObserver(
            self, selector: #selector(willPowerOff), name: NSWorkspace.willPowerOffNotification, object: nil)
    }

    // MARK: - Quitting

    /// Closing the console window is the same as quitting.
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        true
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        if quitApproved { return .terminateNow }

        // Quitting mid-install: stop the installer and remove its half-made bottle.
        if model.gameInstall != nil {
            Task {
                await model.cancelGameInstall()
                NSApp.reply(toApplicationShouldTerminate: true)
            }
            return .terminateLater
        }

        if model.installStep != nil {
            Task {
                await model.abandonSteamInstall()
                NSApp.reply(toApplicationShouldTerminate: true)
            }
            return .terminateLater
        }

        guard waitingToQuit == nil else { return .terminateCancel }
        let shuttingDown = systemShuttingDown
        Task {
            switch await model.quitPlan(systemShuttingDown: shuttingDown) {
            case .quitNow:
                NSApp.reply(toApplicationShouldTerminate: true)
            case .closeSteamThenQuit:
                try? await model.closeSteam()
                NSApp.reply(toApplicationShouldTerminate: true)
            case .waitForGame:
                NSApp.reply(toApplicationShouldTerminate: false)
                stepAside(notice: String(localized: "Unbound se cerrará cuando termines de jugar."))
            case .waitForDownload:
                NSApp.reply(toApplicationShouldTerminate: false)
                stepAside(notice: String(localized: "Steam terminará de descargar y se cerrará solo."))
            }
        }
        return .terminateLater
    }

    /// Leaves the Dock and checks every 15 s; quits once nothing needs Steam's bottle,
    /// or right away if Steam is gone (the player quit it, or it crashed).
    private func stepAside(notice: String) {
        model.notice = notice
        model.isQuitting = true
        waitingToQuit = Task {
            do { try await Task.sleep(for: .seconds(2)) } catch { return }
            model.notice = nil
            Self.consoleWindow?.orderOut(nil)
            NSApp.setActivationPolicy(.accessory)
            while true {
                do { try await Task.sleep(for: .seconds(15)) } catch { return }
                switch await model.quitPlan(systemShuttingDown: false) {
                case .waitForGame, .waitForDownload:
                    continue
                case .closeSteamThenQuit:
                    try? await model.closeSteam()
                case .quitNow:
                    break
                }
                guard !Task.isCancelled else { return }
                quitApproved = true
                NSApp.terminate(nil)
                return
            }
        }
    }

    /// A shutdown, restart or logout doesn't wait for anything: the next quit closes Steam and goes.
    @objc private func willPowerOff(_ note: Notification) {
        systemShuttingDown = true
        waitingToQuit?.cancel()
        waitingToQuit = nil
    }

    /// Opening Unbound again while it waits to quit resumes the normal session.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        guard let waiting = waitingToQuit else { return true }
        waiting.cancel()
        waitingToQuit = nil
        model.notice = nil
        model.isQuitting = false
        NSApp.setActivationPolicy(.regular)
        Self.consoleWindow?.makeKeyAndOrderFront(nil)
        NSApp.activate()
        return false
    }

    // MARK: - Full screen

    private static var consoleWindow: NSWindow? {
        NSApp.windows.first(where: isConsole)
    }

    private static func isConsole(_ window: NSWindow) -> Bool {
        window.identifier?.rawValue.hasPrefix("console") == true
    }

    private static func console(_ note: Notification) -> NSWindow? {
        guard let window = note.object as? NSWindow, isConsole(window) else { return nil }
        return window
    }

    @objc private func didBecomeKey(_ note: Notification) {
        guard let window = Self.console(note) else { return }
        enterFullScreen(window)
    }

    /// Only the first time: leaving full screen with the system shortcut stays windowed this session.
    private func enterFullScreen(_ window: NSWindow) {
        guard !enteredFullScreen else { return }
        enteredFullScreen = true
        if !window.styleMask.contains(.fullScreen) {
            window.toggleFullScreen(nil)
        }
    }
}
