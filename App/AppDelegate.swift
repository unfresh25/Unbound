import AppKit

/// Remembers whether the console window was full screen and restores it on the next launch.
final class AppDelegate: NSObject, NSApplicationDelegate {
    private static let fullScreenKey = "console.fullScreen"
    private var restored = false

    func applicationDidFinishLaunching(_ notification: Notification) {
        let center = NotificationCenter.default
        center.addObserver(self, selector: #selector(didEnterFullScreen), name: NSWindow.didEnterFullScreenNotification, object: nil)
        center.addObserver(self, selector: #selector(didExitFullScreen), name: NSWindow.didExitFullScreenNotification, object: nil)
        center.addObserver(self, selector: #selector(didBecomeKey), name: NSWindow.didBecomeKeyNotification, object: nil)
    }

    private static func console(_ note: Notification) -> NSWindow? {
        guard let window = note.object as? NSWindow, window.identifier?.rawValue.hasPrefix("console") == true else { return nil }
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
