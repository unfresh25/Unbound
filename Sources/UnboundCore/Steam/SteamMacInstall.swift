import Foundation

/// The native Mac Steam app and its folder, `~/Library/Application Support/Steam`.
/// Its games are read like Windows Steam's and opened through `steam://` links.
public struct SteamMacInstall: Sendable, Equatable {
    public static let bundleID = "com.valvesoftware.steam"

    public let root: URL

    public init(root: URL) {
        self.root = root
    }

    public static func defaultRoot(home: URL) -> URL {
        home.appending(path: "Library/Application Support/Steam", directoryHint: .isDirectory)
    }

    /// Mac Steam counts only when the app is there and it has a `steamapps` folder.
    public static func locate(root: URL, appInstalled: Bool) -> SteamMacInstall? {
        var isDir: ObjCBool = false
        guard appInstalled,
              FileManager.default.fileExists(atPath: root.appending(path: "steamapps").path, isDirectory: &isDir),
              isDir.boolValue else { return nil }
        return SteamMacInstall(root: root)
    }

    public static func runURL(appID: Int) -> URL {
        URL(string: "steam://rungameid/\(appID)")!
    }

    public static func uninstallURL(appID: Int) -> URL {
        URL(string: "steam://uninstall/\(appID)")!
    }
}
