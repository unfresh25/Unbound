import Foundation

/// Where Unbound keeps runtimes, bottles, logs and downloads.
public struct AppPaths: Sendable, Equatable {
    public let root: URL

    public init(root: URL) {
        self.root = root
    }

    public static var standard: AppPaths {
        from(environment: ProcessInfo.processInfo.environment)
    }

    /// `UNBOUND_ROOT` moves everything elsewhere, for trying a clean install without touching
    /// the real one; otherwise `~/Library/Application Support/Unbound`.
    public static func from(environment: [String: String]) -> AppPaths {
        if let root = environment["UNBOUND_ROOT"], !root.isEmpty {
            return AppPaths(root: URL(filePath: root, directoryHint: .isDirectory))
        }
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return AppPaths(root: support.appending(path: "Unbound"))
    }

    public var runtimes: URL { root.appending(path: "Runtimes") }
    public var bottles: URL { root.appending(path: "Bottles") }
    public var logs: URL { root.appending(path: "Logs") }
    public var downloads: URL { root.appending(path: "Downloads") }
    public var artwork: URL { root.appending(path: "Artwork") }
    public var achievementIcons: URL { root.appending(path: "AchievementIcons") }
    public var storeInfo: URL { root.appending(path: "StoreInfo") }
    public var libraryState: URL { root.appending(path: "library.json") }
    /// Exists once the first-launch setup was finished or skipped.
    public var setupDone: URL { root.appending(path: ".setup-done") }

    public func runtime(_ id: String) -> URL { runtimes.appending(path: id) }
    public func bottle(_ id: String) -> URL { bottles.appending(path: id) }

    public func createDirectories() throws {
        for dir in [runtimes, bottles, logs, downloads] {
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        }
    }
}
