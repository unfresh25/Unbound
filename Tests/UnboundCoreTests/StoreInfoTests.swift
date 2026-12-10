import Foundation
import Testing
@testable import UnboundCore

private final class FakeFetcher: ArtworkFetcher, @unchecked Sendable {
    private let lock = NSLock()
    private var _requested: [URL] = []
    let failing: Set<String>
    let body: @Sendable (URL) -> Data?

    init(failing: Set<String> = [], body: @escaping @Sendable (URL) -> Data?) {
        self.failing = failing
        self.body = body
    }

    var requested: [URL] { lock.withLock { _requested } }

    func fetch(_ url: URL) async throws -> Data? {
        lock.withLock { _requested.append(url) }
        if failing.contains(where: { url.absoluteString.contains("appids=\($0)&") }) { throw URLError(.notConnectedToInternet) }
        return body(url)
    }
}

private actor Updates {
    var ids: [Int] = []
    func add(_ id: Int) { ids.append(id) }
}

private func fixture() throws -> Data {
    let url = try #require(Bundle.module.url(forResource: "appdetails-5037200", withExtension: "json", subdirectory: "Fixtures"))
    return try Data(contentsOf: url)
}

private func tempDir() -> URL {
    FileManager.default.temporaryDirectory.appending(path: "storeinfo-\(UUID().uuidString)")
}

private final class Clock: @unchecked Sendable {
    private let lock = NSLock()
    private var date = Date()
    var now: Date { lock.withLock { date } }
    func advance(_ seconds: TimeInterval) { lock.withLock { date += seconds } }
}

private func ok(_ id: Int) -> Data {
    Data(#"{"\#(id)":{"success":true,"data":{"genres":[{"id":"1","description":"Action"}],"movies":[]}}}"#.utf8)
}

@Suite struct StoreInfoTests {
    @Test func parsesGenresAndHighlightedTrailer() throws {
        let info = try #require(try StoreInfoParser.parse(fixture(), appID: 5037200))
        #expect(info.genres.map(\.id) == ["1", "4", "23", "18"])
        #expect(info.genres.map(\.name) == ["Acción", "Casual", "Indie", "Deportes"])
        let trailer = try #require(info.trailer).absoluteString
        #expect(trailer.contains("hls_264_master.m3u8?t="))
    }

    @Test func trailerFallsBackToFirstWithHLS() throws {
        let json = #"{"1":{"success":true,"data":{"genres":[],"movies":[{"id":1,"name":"a"},{"id":2,"name":"b","hls_h264":"https://x/b.m3u8"},{"id":3,"name":"c","hls_h264":"https://x/c.m3u8"}]}}}"#
        #expect(try StoreInfoParser.parse(Data(json.utf8), appID: 1)?.trailer?.absoluteString == "https://x/b.m3u8")
        let none = #"{"1":{"success":true,"data":{"genres":[],"movies":[{"id":1,"name":"a"}]}}}"#
        #expect(try StoreInfoParser.parse(Data(none.utf8), appID: 1)?.trailer == nil)
    }

    @Test func notInStoreIsNil() throws {
        #expect(try StoreInfoParser.parse(Data(#"{"5":{"success":false}}"#.utf8), appID: 5) == nil)
    }

    @Test func languageFromLocale() {
        #expect(StoreLanguage.steam(for: Locale(identifier: "es_CO")) == "spanish")
        #expect(StoreLanguage.steam(for: Locale(identifier: "en_US")) == "english")
        #expect(StoreLanguage.steam(for: Locale(identifier: "fr_FR")) == "english")
    }

    @Test func urlFormat() {
        #expect(StoreInfoService.url(appID: 570, language: "spanish").absoluteString
            == "https://store.steampowered.com/api/appdetails?appids=570&filters=genres,movies&l=spanish")
    }

    @Test func cacheFreshThenStale() throws {
        let dir = tempDir()
        defer { try? FileManager.default.removeItem(at: dir) }
        let clock = Clock()
        let cache = StoreInfoCache(dir: dir, now: { clock.now })
        #expect(cache.load(appID: 1, language: "spanish") == nil)
        let info = StoreInfo(genres: [Genre(id: "1", name: "Acción")], trailer: nil)
        try cache.save(info, appID: 1, language: "spanish")
        let fresh = try #require(cache.load(appID: 1, language: "spanish"))
        #expect(fresh.isFresh && fresh.info == info)
        clock.advance(8 * 24 * 3600)
        let stale = try #require(cache.load(appID: 1, language: "spanish"))
        #expect(!stale.isFresh && stale.info == info)
        #expect(cache.load(appID: 1, language: "english") == nil)
    }

    @Test func refreshSkipsFreshAndFetchesStale() async throws {
        let dir = tempDir()
        defer { try? FileManager.default.removeItem(at: dir) }
        let clock = Clock()
        let cache = StoreInfoCache(dir: dir, now: { clock.now })
        try cache.save(nil, appID: 1, language: "spanish")
        clock.advance(8 * 24 * 3600)
        try cache.save(nil, appID: 2, language: "spanish") // fresh
        let fetcher = FakeFetcher { url in
            let id = Int(url.absoluteString.components(separatedBy: "appids=")[1].prefix { $0.isNumber })!
            return ok(id)
        }
        let service = StoreInfoService(cache: cache, fetcher: fetcher, language: "spanish")
        let updates = Updates()
        await service.refresh([1, 2, 3]) { id, _ in await updates.add(id) }
        #expect(fetcher.requested.map(\.absoluteString) == [1, 3].map { StoreInfoService.url(appID: $0, language: "spanish").absoluteString })
        #expect(await updates.ids == [1, 3])
    }

    @Test func refreshContinuesAfterAFailure() async throws {
        let dir = tempDir()
        defer { try? FileManager.default.removeItem(at: dir) }
        let cache = StoreInfoCache(dir: dir)
        let fetcher = FakeFetcher(failing: ["1"]) { _ in ok(2) }
        let service = StoreInfoService(cache: cache, fetcher: fetcher, language: "spanish")
        let updates = Updates()
        await service.refresh([1, 2]) { id, _ in await updates.add(id) }
        #expect(await updates.ids == [2])
        #expect(cache.load(appID: 1, language: "spanish") == nil)
        #expect(cache.load(appID: 2, language: "spanish")?.info?.genres.first?.name == "Action")
    }

    @Test func nilFetchResultIsSkipped() async {
        let dir = tempDir()
        defer { try? FileManager.default.removeItem(at: dir) }
        let cache = StoreInfoCache(dir: dir)
        let service = StoreInfoService(cache: cache, fetcher: FakeFetcher { _ in nil }, language: "spanish")
        let updates = Updates()
        await service.refresh([1]) { id, _ in await updates.add(id) }
        #expect(await updates.ids.isEmpty)
        #expect(cache.load(appID: 1, language: "spanish") == nil)
    }

    @Test func cancelledRefreshFetchesNothingFurther() async {
        let dir = tempDir()
        defer { try? FileManager.default.removeItem(at: dir) }
        let fetcher = FakeFetcher { url in
            let id = Int(url.absoluteString.components(separatedBy: "appids=")[1].prefix { $0.isNumber })!
            return ok(id)
        }
        let service = StoreInfoService(cache: StoreInfoCache(dir: dir), fetcher: fetcher, language: "spanish")
        let updates = Updates()
        // The first update cancels the refresh, as the app does when the library reloads.
        await Task {
            await service.refresh([1, 2, 3]) { id, _ in
                await updates.add(id)
                withUnsafeCurrentTask { $0?.cancel() }
            }
        }.value
        #expect(fetcher.requested.count == 1)
        #expect(await updates.ids == [1])
    }

    @Test func staleCacheIsUsedWhenOffline() throws {
        let dir = tempDir()
        defer { try? FileManager.default.removeItem(at: dir) }
        let clock = Clock()
        let cache = StoreInfoCache(dir: dir, now: { clock.now })
        let info = StoreInfo(genres: [Genre(id: "23", name: "Indie")], trailer: nil)
        try cache.save(info, appID: 7, language: "spanish")
        clock.advance(30 * 24 * 3600)
        let service = StoreInfoService(cache: cache, fetcher: FakeFetcher { _ in nil }, language: "spanish")
        #expect(service.cached([7, 8]) == [7: info])
    }
}
