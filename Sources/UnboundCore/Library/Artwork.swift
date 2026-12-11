import Foundation

public enum ArtworkKind: String, CaseIterable, Sendable {
    case capsule, hero, logo, header

    /// Names Steam uses in its local library cache, best first.
    var steamCacheNames: [String] {
        switch self {
        case .capsule: ["library_600x900_2x.jpg", "library_600x900.jpg", "library_capsule.jpg"]
        case .hero: ["library_hero.jpg"]
        case .logo: ["logo.png"]
        case .header: ["library_header.jpg", "header.jpg"]
        }
    }

    var cdnName: String {
        switch self {
        case .capsule: "library_600x900_2x.jpg"
        case .hero: "library_hero.jpg"
        case .logo: "logo.png"
        case .header: "header.jpg"
        }
    }

    var cacheFileName: String { "\(rawValue).\((cdnName as NSString).pathExtension)" }
}

public protocol ArtworkFetcher: Sendable {
    /// The file's bytes, or `nil` when the server says it doesn't exist (404).
    func fetch(_ url: URL) async throws -> Data?
}

public struct URLSessionArtworkFetcher: ArtworkFetcher {
    public init() {}

    public func fetch(_ url: URL) async throws -> Data? {
        let (data, response) = try await URLSession.shared.data(from: url)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        if status == 404 || status == 403 { return nil }
        guard (200..<300).contains(status) else { throw URLError(.badServerResponse) }
        return data
    }
}

/// Public artwork for Mac apps, by bundle id. An app that isn't here gets a cover made from its icon.
enum MacAppArtwork {
    static func url(_ kind: ArtworkKind, bundleID: String) -> URL? {
        switch (bundleID, kind) {
        case ("com.riotgames.leagueoflegends", .capsule): riot("loading/Yasuo_0.jpg")
        case ("com.riotgames.leagueoflegends", .hero): riot("splash/Yasuo_0.jpg")
        default: nil
        }
    }

    /// Riot's Data Dragon, its public art for fan projects.
    private static func riot(_ path: String) -> URL {
        URL(string: "https://ddragon.leagueoflegends.com/cdn/img/champion")!.appending(path: path)
    }
}

/// Finds a game's artwork: the owner's own image first (`custom/<app id or bundle id>/capsule.png`
/// or `hero.png`, also `.jpg`, in the artwork folder), then Steam's own cache, then Unbound's cache, then Steam's CDN
/// (or, for a Mac app, its maker's public art).
public struct ArtworkResolver: Sendable {
    static let cdn = URL(string: "https://cdn.cloudflare.steamstatic.com/steam/apps")!
    static let missingRetry: TimeInterval = 7 * 86_400

    private let steamRoot: URL?
    private let cacheDir: URL
    private let fetcher: any ArtworkFetcher
    private let now: @Sendable () -> Date

    public init(steamRoot: URL?, cacheDir: URL, fetcher: any ArtworkFetcher, now: @escaping @Sendable () -> Date = Date.init) {
        self.steamRoot = steamRoot
        self.cacheDir = cacheDir
        self.fetcher = fetcher
        self.now = now
    }

    /// Only files already on disk; never touches the network.
    public func local(_ kind: ArtworkKind, appID: Int) -> URL? {
        own(kind, key: "\(appID)") ?? steamCache(kind, appID: appID) ?? ownCache(kind, key: "\(appID)")
    }

    public func resolve(_ kind: ArtworkKind, appID: Int) async -> URL? {
        if let url = own(kind, key: "\(appID)") ?? steamCache(kind, appID: appID) { return url }
        return await cached(kind, key: "\(appID)", from: Self.cdn.appending(path: "\(appID)").appending(path: kind.cdnName))
    }

    /// A Mac app's art; nil (without asking anyone) when none is known for it.
    public func resolve(_ kind: ArtworkKind, bundleID: String) async -> URL? {
        if let file = own(kind, key: bundleID) { return file }
        guard let url = MacAppArtwork.url(kind, bundleID: bundleID) else { return nil }
        return await cached(kind, key: bundleID, from: url)
    }

    /// The image the owner put there for this game, by its `artKey`.
    public func own(_ kind: ArtworkKind, key: String) -> URL? {
        let dir = cacheDir.appending(path: "custom").appending(path: key)
        return ["png", "jpg", "jpeg"].lazy.map { dir.appending(path: "\(kind.rawValue).\($0)") }
            .first { FileManager.default.fileExists(atPath: $0.path) }
    }

    /// Unbound's copy, downloaded the first time; one the server doesn't have waits a week.
    private func cached(_ kind: ArtworkKind, key: String, from url: URL) async -> URL? {
        if let file = ownCache(kind, key: key) { return file }
        let dir = cacheDir.appending(path: key)
        let marker = dir.appending(path: "\(kind.rawValue).missing")
        if let text = try? String(contentsOf: marker, encoding: .utf8), let at = TimeInterval(text),
           now().timeIntervalSince1970 - at < Self.missingRetry {
            return nil
        }
        do {
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            guard let data = try await fetcher.fetch(url) else {
                try String(now().timeIntervalSince1970).write(to: marker, atomically: true, encoding: .utf8)
                return nil
            }
            let file = dir.appending(path: kind.cacheFileName)
            try data.write(to: file, options: .atomic)
            return file
        } catch {
            return nil  // offline or server error: try again next time
        }
    }

    private func ownCache(_ kind: ArtworkKind, key: String) -> URL? {
        let file = cacheDir.appending(path: key).appending(path: kind.cacheFileName)
        return FileManager.default.fileExists(atPath: file.path) ? file : nil
    }

    private func steamCache(_ kind: ArtworkKind, appID: Int) -> URL? {
        guard let steamRoot else { return nil }
        let fm = FileManager.default
        let cache = steamRoot.appending(path: "appcache/librarycache")
        let appDir = cache.appending(path: "\(appID)")
        var found: [String: URL] = [:]
        // Relative subpaths keep the returned URLs in the same form as `steamRoot` (no /private resolution).
        for relative in (try? fm.subpathsOfDirectory(atPath: appDir.path)) ?? [] {
            let name = (relative as NSString).lastPathComponent
            if found[name] == nil { found[name] = appDir.appending(path: relative) }
        }
        for name in kind.steamCacheNames {
            if let file = found[name] { return file }
            let legacy = cache.appending(path: "\(appID)_\(name)")
            if fm.fileExists(atPath: legacy.path) { return legacy }
        }
        return nil
    }
}
