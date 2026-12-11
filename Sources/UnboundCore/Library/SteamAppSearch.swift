import Foundation

/// Finds a game from elsewhere in the Steam store by its name, for its artwork, genres and
/// trailer. Only the name leaves the Mac, and only an exact match counts.
public struct SteamAppSearch: Sendable {
    private let fetcher: any ArtworkFetcher

    public init(fetcher: any ArtworkFetcher) {
        self.fetcher = fetcher
    }

    /// Nil when the store has no game by that name; throws when the store can't be reached.
    public func appID(named name: String) async throws -> Int? {
        var url = URLComponents(string: "https://store.steampowered.com/api/storesearch/")!
        url.queryItems = [.init(name: "term", value: name), .init(name: "l", value: "english"), .init(name: "cc", value: "US")]
        guard let data = try await fetcher.fetch(url.url!) else { return nil }
        return Self.match(name, in: data)
    }

    /// Lowercased letters and digits only, without accents: "Overcooked! 2" and "overcooked 2" are one name.
    static func normalized(_ name: String) -> String {
        String(String.UnicodeScalarView(
            name.folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: Locale(identifier: "en_US_POSIX"))
                .unicodeScalars.filter(CharacterSet.alphanumerics.contains)))
            .lowercased()
    }

    private struct Response: Decodable {
        struct Item: Decodable {
            var id: Int
            var name: String
        }

        var items: [Item]
    }

    static func match(_ name: String, in data: Data) -> Int? {
        guard let response = try? JSONDecoder().decode(Response.self, from: data) else { return nil }
        let wanted = normalized(name)
        return response.items.first { normalized($0.name) == wanted }?.id
    }
}
