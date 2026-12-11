import AppKit
import UnboundCore

/// What Unbound asks of the native Mac Steam: open it, start or uninstall a game through its
/// `steam://` links, and ask it to quit, never forcing it.
enum MacSteam {
    /// The Mac Steam app. Not one on a mounted disk image (its installer has the same id).
    static var appURL: URL? {
        NSWorkspace.shared.urlsForApplications(withBundleIdentifier: SteamMacInstall.bundleID)
            .first { !$0.path.hasPrefix("/Volumes/") }
    }

    /// Mac Steam, when its app and its folder are both there.
    static func locate() -> SteamMacInstall? {
        let installed = appURL != nil
        let root = SteamMacInstall.defaultRoot(home: FileManager.default.homeDirectoryForCurrentUser)
        return SteamMacInstall.locate(root: root, appInstalled: installed)
    }

    static func open() {
        guard let app = appURL else { return }
        NSWorkspace.shared.openApplication(at: app, configuration: NSWorkspace.OpenConfiguration())
    }

    static func play(appID: Int) {
        send(SteamMacInstall.runURL(appID: appID))
    }

    static func uninstall(appID: Int) {
        send(SteamMacInstall.uninstallURL(appID: appID))
    }

    /// Straight to Mac Steam: other apps (CrossOver's Steam, for one) also claim `steam://`,
    /// and the system's default could be any of them.
    private static func send(_ url: URL) {
        guard let app = appURL else { return }
        NSWorkspace.shared.open([url], withApplicationAt: app, configuration: NSWorkspace.OpenConfiguration())
    }

    /// A normal quit request, like ⌘Q: Steam may finish what it is doing first.
    static func quit() {
        for app in NSRunningApplication.runningApplications(withBundleIdentifier: SteamMacInstall.bundleID) {
            app.terminate()
        }
    }
}
