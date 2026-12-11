import Foundation

/// An app in the Applications folders that macOS marks as a game.
public struct MacApp: Sendable, Equatable {
    public var bundleID: String
    public var name: String
    public var url: URL

    public init(bundleID: String, name: String, url: URL) {
        self.bundleID = bundleID
        self.name = name
        self.url = url
    }
}

/// Finds the games among the Mac's apps: those whose `Info.plist` says their category is games,
/// in the given folders and one level of subfolders.
public struct MacAppScanner: Sendable {
    /// Stores, launchers and Unbound itself: marked as games, but nothing to play.
    private static let excludedPrefixes = ["io.github.unbound", "com.valvesoftware.", "com.codeweavers.", "com.epicgames."]
    private static let excludedIDs: Set<String> = [
        "com.riotgames.riotgames.riotclient", "com.gog.galaxy", "net.battle.app",
        "com.ea.mac.eaapp", "com.heroicgameslauncher.hgl",
    ]

    public let folders: [URL]

    public init(folders: [URL]) {
        self.folders = folders
    }

    public static func standardFolders(home: URL) -> [URL] {
        [URL(filePath: "/Applications"), home.appending(path: "Applications")]
    }

    /// The games found, in folder order; an app that is there twice counts once, the first.
    public func games() -> [MacApp] {
        var seen = Set<String>()
        return folders.flatMap(apps(in:)).compactMap(game(at:)).filter { seen.insert($0.bundleID).inserted }
    }

    /// Whether a changed path can mean an app came, went or was replaced. What apps write inside
    /// themselves (logs, downloads) doesn't count.
    public func isAppChange(_ path: String) -> Bool {
        for folder in folders {
            let base = folder.path.hasSuffix("/") ? folder.path : folder.path + "/"
            guard path.hasPrefix(base) else { continue }
            let parts = path.dropFirst(base.count).split(separator: "/")
            guard let app = parts.firstIndex(where: { $0.hasSuffix(".app") }) else { return parts.count == 1 }
            let inside = parts[(app + 1)...]
            return app <= 1 && (inside.isEmpty || inside == ["Contents", "Info.plist"])
        }
        return false
    }

    private func apps(in folder: URL) -> [URL] {
        contents(of: folder).flatMap { url in
            url.pathExtension == "app" ? [url] : contents(of: url).filter { $0.pathExtension == "app" }
        }
    }

    /// Built from names so the URLs keep the folder's own form, sorted so the result is stable.
    private func contents(of folder: URL) -> [URL] {
        ((try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []).sorted().map { folder.appending(path: $0) }
    }

    /// Reads the file itself: `Bundle` remembers what it read and would miss an update.
    private func game(at app: URL) -> MacApp? {
        guard let data = try? Data(contentsOf: app.appending(path: "Contents/Info.plist")),
              let info = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any],
              let id = info["CFBundleIdentifier"] as? String, !id.isEmpty, !Self.isExcluded(id),
              let category = info["LSApplicationCategoryType"] as? String, Self.isGame(category) else { return nil }
        var name = FileManager.default.displayName(atPath: app.path)
        if name.hasSuffix(".app") { name.removeLast(4) }
        return MacApp(bundleID: id, name: name, url: app)
    }

    private static func isGame(_ category: String) -> Bool {
        category == "public.app-category.games"
            || (category.hasPrefix("public.app-category.") && category.hasSuffix("-games"))
    }

    private static func isExcluded(_ id: String) -> Bool {
        let id = id.lowercased()
        return excludedIDs.contains(id) || excludedPrefixes.contains { id.hasPrefix($0) }
    }
}
