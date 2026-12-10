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

/// Finds a game's artwork: Steam's own cache first, then Unbound's cache, then Steam's CDN.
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
        steamCache(kind, appID: appID) ?? ownCache(kind, appID: appID)
    }

    public func resolve(_ kind: ArtworkKind, appID: Int) async -> URL? {
        if let url = local(kind, appID: appID) { return url }
        let dir = cacheDir.appending(path: "\(appID)")
        let marker = dir.appending(path: "\(kind.rawValue).missing")
        if let text = try? String(contentsOf: marker, encoding: .utf8), let at = TimeInterval(text),
           now().timeIntervalSince1970 - at < Self.missingRetry {
            return nil
        }
        let url = Self.cdn.appending(path: "\(appID)").appending(path: kind.cdnName)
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

    private func ownCache(_ kind: ArtworkKind, appID: Int) -> URL? {
        let file = cacheDir.appending(path: "\(appID)").appending(path: kind.cacheFileName)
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
