import Foundation
import Testing
@testable import UnboundCore

@Suite struct SteamAppSearchTests {
    static let response = Data("""
    {"total":3,"items":[
      {"type":"app","name":"Overcooked! 2 - Season Pass","id":1067770},
      {"type":"app","name":"Overcooked! 2","id":728880},
      {"type":"app","name":"Overcooked","id":448510}
    ]}
    """.utf8)

    @Test func namesMatchIgnoringCaseAccentsSpacesAndSigns() {
        #expect(SteamAppSearch.normalized("Overcooked! 2") == SteamAppSearch.normalized("overcooked 2"))
        #expect(SteamAppSearch.normalized("Pokémon™: Edición") == "pokemonedicion")
        #expect(SteamAppSearch.normalized("A") != SteamAppSearch.normalized("B"))
    }

    @Test func onlyAnExactMatchCounts() {
        #expect(SteamAppSearch.match("Overcooked 2", in: Self.response) == 728880)
        #expect(SteamAppSearch.match("Overcooked", in: Self.response) == 448510)
        #expect(SteamAppSearch.match("Overcooked 3", in: Self.response) == nil)
        #expect(SteamAppSearch.match("Overcooked 2", in: Data("not json".utf8)) == nil)
    }

    @Test func asksTheStoreWithTheName() async throws {
        let fetcher = RecordingFetcher(data: Self.response)
        let id = try await SteamAppSearch(fetcher: fetcher).appID(named: "Overcooked! 2")
        #expect(id == 728880)
        let url = try #require(fetcher.urls.first)
        #expect(url.host == "store.steampowered.com")
        #expect(url.path == "/api/storesearch")
        #expect(URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first { $0.name == "term" }?.value
            == "Overcooked! 2")
    }
}

final class RecordingFetcher: ArtworkFetcher, @unchecked Sendable {
    private let lock = NSLock()
    private var _urls: [URL] = []
    let data: Data?

    init(data: Data?) { self.data = data }

    var urls: [URL] { lock.withLock { _urls } }

    func fetch(_ url: URL) async throws -> Data? {
        lock.withLock { _urls.append(url) }
        return data
    }
}
