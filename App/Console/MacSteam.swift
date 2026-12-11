import AppKit
import UnboundCore

/// What Unbound asks of the native Mac Steam: open it, start or uninstall a game through its
/// `steam://` links, and ask it to quit, never forcing it.
enum MacSteam {
    /// Mac Steam, when its app and its folder are both there.
    static func locate() -> SteamMacInstall? {
        let installed = NSWorkspace.shared.urlForApplication(withBundleIdentifier: SteamMacInstall.bundleID) != nil
        let root = SteamMacInstall.defaultRoot(home: FileManager.default.homeDirectoryForCurrentUser)
        return SteamMacInstall.locate(root: root, appInstalled: installed)
    }

    static func open() {
        guard let app = NSWorkspace.shared.urlForApplication(withBundleIdentifier: SteamMacInstall.bundleID) else { return }
        NSWorkspace.shared.openApplication(at: app, configuration: NSWorkspace.OpenConfiguration())
    }

    static func play(appID: Int) {
        NSWorkspace.shared.open(SteamMacInstall.runURL(appID: appID))
    }

    static func uninstall(appID: Int) {
        NSWorkspace.shared.open(SteamMacInstall.uninstallURL(appID: appID))
    }

    /// A normal quit request, like ⌘Q: Steam may finish what it is doing first.
    static func quit() {
        for app in NSRunningApplication.runningApplications(withBundleIdentifier: SteamMacInstall.bundleID) {
            app.terminate()
        }
    }
}
