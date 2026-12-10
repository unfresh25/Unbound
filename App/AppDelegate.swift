import AppKit
import UnboundCore

/// Owns the console model, remembers full screen, and runs the quit flow: Steam closes with
/// Unbound unless it's downloading, in which case Unbound steps out of the Dock, waits, then quits.
final class AppDelegate: NSObject, NSApplicationDelegate {
    let model = ConsoleModel()

    private static let fullScreenKey = "console.fullScreen"
    private var restored = false
    private var waitingForDownload: Task<Void, Never>?
    private var quitApproved = false

    func applicationDidFinishLaunching(_ notification: Notification) {
        let center = NotificationCenter.default
        center.addObserver(self, selector: #selector(didEnterFullScreen), name: NSWindow.didEnterFullScreenNotification, object: nil)
        center.addObserver(self, selector: #selector(didExitFullScreen), name: NSWindow.didExitFullScreenNotification, object: nil)
        center.addObserver(self, selector: #selector(didBecomeKey), name: NSWindow.didBecomeKeyNotification, object: nil)
    }

    // MARK: - Quitting

    /// Closing the console window is the same as quitting.
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        true
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        if quitApproved || !model.steamIsRunning { return .terminateNow }

        if !model.steamIsDownloading {
            Task {
                try? await model.closeSteam()
                NSApp.reply(toApplicationShouldTerminate: true)
            }
            return .terminateLater
        }

        guard waitingForDownload == nil else { return .terminateCancel }
        model.notice = String(localized: "Steam terminará de descargar y se cerrará solo.")
        waitingForDownload = Task {
            try? await Task.sleep(for: .seconds(2))
            guard !Task.isCancelled else { return }
            model.notice = nil
            Self.consoleWindow?.orderOut(nil)
            NSApp.setActivationPolicy(.accessory)
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(30))
                guard !Task.isCancelled else { return }
                if !model.steamIsDownloading {
                    try? await model.closeSteam()
                    quitApproved = true
                    NSApp.terminate(nil)
                    return
                }
            }
        }
        return .terminateCancel
    }

    /// Opening Unbound again while it waits for a download resumes the normal session.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        guard let waiting = waitingForDownload else { return true }
        waiting.cancel()
        waitingForDownload = nil
        model.notice = nil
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

    @objc private func didEnterFullScreen(_ note: Notification) {
        guard Self.console(note) != nil else { return }
        UserDefaults.standard.set(true, forKey: Self.fullScreenKey)
    }

    @objc private func didExitFullScreen(_ note: Notification) {
        guard Self.console(note) != nil else { return }
        UserDefaults.standard.set(false, forKey: Self.fullScreenKey)
    }

    @objc private func didBecomeKey(_ note: Notification) {
        guard !restored, let window = Self.console(note) else { return }
        restored = true
        if UserDefaults.standard.bool(forKey: Self.fullScreenKey), !window.styleMask.contains(.fullScreen) {
            window.toggleFullScreen(nil)
        }
    }
}
