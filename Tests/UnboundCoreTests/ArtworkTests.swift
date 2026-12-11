import Foundation
import Testing
@testable import UnboundCore

/// Serves programmed responses by URL and counts calls. A URL with no response is a 404 (`nil`).
final class FakeArtworkFetcher: ArtworkFetcher, @unchecked Sendable {
    private let lock = NSLock()
    private var _requests: [URL] = []
    private let responses: [URL: Data]

    init(_ responses: [URL: Data] = [:]) { self.responses = responses }

    var requests: [URL] { lock.withLock { _requests } }

    func fetch(_ url: URL) async throws -> Data? {
        lock.withLock { _requests.append(url) }
        return responses[url]
    }
}

@Suite struct ArtworkTests {
    let steamRoot: URL
    let cacheDir: URL

    init() throws {
        steamRoot = try Fixtures.tempDir().appending(path: "Steam")
        cacheDir = try Fixtures.tempDir().appending(path: "Artwork")
    }

    func put(_ relative: String) throws -> URL {
        let file = steamRoot.appending(path: "appcache/librarycache").appending(path: relative)
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("img".utf8).write(to: file)
        return file
    }

    func resolver(_ fetcher: FakeArtworkFetcher = FakeArtworkFetcher(), now: Date = Date(timeIntervalSince1970: 1_000_000)) -> ArtworkResolver {
        ArtworkResolver(steamRoot: steamRoot, cacheDir: cacheDir, fetcher: fetcher, now: { now })
    }

    @Test func findsHashedFileInSteamCache() throws {
        let file = try put("5037200/6b5a8fb8b153cb5619b924f09b88dfe82b267d14/library_capsule.jpg")
        let logo = try put("5037200/f5c7c5d7a61834d91c32c91139811b4ec5c21836/logo.png")
        #expect(resolver().local(.capsule, appID: 5037200) == file)
        #expect(resolver().local(.logo, appID: 5037200) == logo)
        #expect(resolver().local(.hero, appID: 5037200) == nil)
    }

    @Test func findsFlatLegacyFile() throws {
        let file = try put("570_library_600x900.jpg")
        #expect(resolver().local(.capsule, appID: 570) == file)
    }

    @Test func capsulePrefersLargest() throws {
        _ = try put("1/aaa/library_capsule.jpg")
        let big = try put("1/bbb/library_600x900_2x.jpg")
        #expect(resolver().local(.capsule, appID: 1) == big)
    }

    @Test func downloadsFromCDNWhenMissing() async throws {
        let url = URL(string: "https://cdn.cloudflare.steamstatic.com/steam/apps/570/library_hero.jpg")!
        let fetcher = FakeArtworkFetcher([url: Data("hero".utf8)])
        let r = resolver(fetcher)
        let result = await r.resolve(.hero, appID: 570)
        #expect(fetcher.requests == [url])
        #expect(result == cacheDir.appending(path: "570/hero.jpg"))
        #expect(try Data(contentsOf: try #require(result)) == Data("hero".utf8))
        #expect(r.local(.hero, appID: 570) == result)
    }

    @Test func steamCacheIsUsedBeforeNetwork() async throws {
        let file = try put("570/x/library_hero.jpg")
        let fetcher = FakeArtworkFetcher()
        #expect(await resolver(fetcher).resolve(.hero, appID: 570) == file)
        #expect(fetcher.requests.isEmpty)
    }

    @Test func remembers404For7Days() async {
        let fetcher = FakeArtworkFetcher()
        let start = Date(timeIntervalSince1970: 1_000_000)
        #expect(await resolver(fetcher, now: start).resolve(.logo, appID: 5037200) == nil)
        #expect(await resolver(fetcher, now: start + 86_400).resolve(.logo, appID: 5037200) == nil)
        #expect(fetcher.requests.count == 1)
        _ = await resolver(fetcher, now: start + 8 * 86_400).resolve(.logo, appID: 5037200)
        #expect(fetcher.requests.count == 2)
    }

    @Test func worksWithoutSteam() async {
        let r = ArtworkResolver(steamRoot: nil, cacheDir: cacheDir, fetcher: FakeArtworkFetcher(), now: { Date() })
        #expect(r.local(.capsule, appID: 1) == nil)
        #expect(await r.resolve(.capsule, appID: 1) == nil)
    }

    // MARK: - Mac apps

    @Test func leagueArtComesFromRiot() async throws {
        let cover = URL(string: "https://ddragon.leagueoflegends.com/cdn/img/champion/loading/Yasuo_0.jpg")!
        let splash = URL(string: "https://ddragon.leagueoflegends.com/cdn/img/champion/splash/Yasuo_0.jpg")!
        let fetcher = FakeArtworkFetcher([cover: Data("c".utf8), splash: Data("s".utf8)])
        let resolver = resolver(fetcher)
        let id = "com.riotgames.leagueoflegends"
        let file = try #require(await resolver.resolve(.capsule, bundleID: id))
        #expect(try Data(contentsOf: file) == Data("c".utf8))
        #expect(await resolver.resolve(.capsule, bundleID: id) == file)
        #expect(await resolver.resolve(.hero, bundleID: id) != nil)
        #expect(await resolver.resolve(.logo, bundleID: id) == nil)
        #expect(fetcher.requests == [cover, splash])
    }

    @Test func missingLeagueArtIsNotAskedAgainForAWeek() async {
        let fetcher = FakeArtworkFetcher()
        #expect(await resolver(fetcher).resolve(.hero, bundleID: "com.riotgames.leagueoflegends") == nil)
        #expect(await resolver(fetcher).resolve(.hero, bundleID: "com.riotgames.leagueoflegends") == nil)
        #expect(fetcher.requests.count == 1)
    }

    @Test func appsWithoutArtNeverAskTheNetwork() async {
        let fetcher = FakeArtworkFetcher()
        for kind in ArtworkKind.allCases {
            #expect(await resolver(fetcher).resolve(kind, bundleID: "com.example.game") == nil)
        }
        #expect(fetcher.requests.isEmpty)
        #expect(!FileManager.default.fileExists(atPath: cacheDir.appending(path: "com.example.game").path))
    }

    // MARK: - The owner's own images

    func putOwn(_ relative: String) throws -> URL {
        let file = cacheDir.appending(path: "custom").appending(path: relative)
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("own".utf8).write(to: file)
        return file
    }

    @Test func ownImagesWinOverEverything() async throws {
        let fetcher = FakeArtworkFetcher()
        let id = "com.riotgames.leagueoflegends"
        let cover = try putOwn("\(id)/capsule.png")
        let hero = try putOwn("\(id)/hero.jpg")
        _ = try put("570_library_600x900.jpg")
        let steam = try putOwn("570/capsule.jpeg")
        #expect(await resolver(fetcher).resolve(.capsule, bundleID: id) == cover)
        #expect(await resolver(fetcher).resolve(.hero, bundleID: id) == hero)
        #expect(await resolver(fetcher).resolve(.capsule, appID: 570) == steam)
        #expect(fetcher.requests.isEmpty)
    }

    @Test func appsWithoutKnownArtCanHaveTheirOwn() async throws {
        let cover = try putOwn("com.example.game/capsule.png")
        #expect(await resolver().resolve(.capsule, bundleID: "com.example.game") == cover)
        #expect(resolver().own(.capsule, key: "com.example.game") == cover)
        #expect(resolver().own(.hero, key: "com.example.game") == nil)
    }
}
