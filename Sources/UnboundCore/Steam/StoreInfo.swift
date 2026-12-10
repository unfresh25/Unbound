import Foundation

public struct Genre: Sendable, Equatable, Hashable, Codable {
    public var id: String
    public var name: String

    public init(id: String, name: String) {
        self.id = id
        self.name = name
    }
}

public struct StoreInfo: Sendable, Equatable, Codable {
    public var genres: [Genre]
    public var trailer: URL?

    public init(genres: [Genre], trailer: URL?) {
        self.genres = genres
        self.trailer = trailer
    }
}

public enum StoreInfoParser {
    private struct Entry: Decodable {
        struct Payload: Decodable {
            struct RawGenre: Decodable { let id: String; let description: String }
            struct Movie: Decodable { let hls_h264: String?; let highlight: Bool? }
            let genres: [RawGenre]?
            let movies: [Movie]?
        }
        let success: Bool
        let data: Payload?
    }

    /// `nil` when the store doesn't have the game (`success: false`).
    public static func parse(_ data: Data, appID: Int) throws -> StoreInfo? {
        let entries = try JSONDecoder().decode([String: Entry].self, from: data)
        guard let entry = entries[String(appID)], entry.success, let payload = entry.data else { return nil }
        let genres = (payload.genres ?? []).map { Genre(id: $0.id, name: $0.description) }
        let withHLS = (payload.movies ?? []).filter { $0.hls_h264 != nil }
        let chosen = withHLS.first { $0.highlight == true } ?? withHLS.first
        return StoreInfo(genres: genres, trailer: chosen?.hls_h264.flatMap { URL(string: $0) })
    }
}

public enum StoreLanguage {
    public static func steam(for locale: Locale) -> String {
        locale.language.languageCode?.identifier == "es" ? "spanish" : "english"
    }
}

public struct StoreInfoCache: Sendable {
    public static let maxAge: TimeInterval = 7 * 24 * 3600

    private struct Entry: Codable {
        var fetchedAt: Date
        var info: StoreInfo?
    }

    private let dir: URL
    private let now: @Sendable () -> Date

    public init(dir: URL, now: @escaping @Sendable () -> Date = Date.init) {
        self.dir = dir
        self.now = now
    }

    private func file(appID: Int, language: String) -> URL {
        dir.appending(path: language).appending(path: "\(appID).json")
    }

    private static var decoder: JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }

    /// `nil` if never saved; `info == nil` if the store doesn't have the game.
    public func load(appID: Int, language: String) -> (info: StoreInfo?, isFresh: Bool)? {
        guard let data = try? Data(contentsOf: file(appID: appID, language: language)),
              let entry = try? Self.decoder.decode(Entry.self, from: data) else { return nil }
        return (entry.info, now().timeIntervalSince(entry.fetchedAt) < Self.maxAge)
    }

    public func save(_ info: StoreInfo?, appID: Int, language: String) throws {
        let url = file(appID: appID, language: language)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        try encoder.encode(Entry(fetchedAt: now(), info: info)).write(to: url, options: .atomic)
    }
}

public struct StoreInfoService: Sendable {
    private let cache: StoreInfoCache
    private let fetcher: any ArtworkFetcher
    private let language: String

    public init(cache: StoreInfoCache, fetcher: any ArtworkFetcher, language: String) {
        self.cache = cache
        self.fetcher = fetcher
        self.language = language
    }

    public static func url(appID: Int, language: String) -> URL {
        URL(string: "https://store.steampowered.com/api/appdetails?appids=\(appID)&filters=genres,movies&l=\(language)")!
    }

    /// Any saved copy, even a stale one. No network.
    public func cached(_ appIDs: [Int]) -> [Int: StoreInfo] {
        var result: [Int: StoreInfo] = [:]
        for id in appIDs {
            if let info = cache.load(appID: id, language: language)?.info { result[id] = info }
        }
        return result
    }

    /// One game at a time (the store rate-limits). A failure skips that game and carries on;
    /// cancelling the task stops before the next game.
    public func refresh(_ appIDs: [Int], onUpdate: @Sendable (Int, StoreInfo?) async -> Void) async {
        for id in appIDs {
            guard !Task.isCancelled else { return }
            if cache.load(appID: id, language: language)?.isFresh == true { continue }
            do {
                guard let data = try await fetcher.fetch(Self.url(appID: id, language: language)) else { continue }
                let info = try StoreInfoParser.parse(data, appID: id)
                try cache.save(info, appID: id, language: language)
                await onUpdate(id, info)
            } catch {
                continue
            }
        }
    }
}
