import Foundation
import Testing
@testable import UnboundCore

@Suite struct AchievementsTests {
    typealias Entries = [(key: String, value: BinaryKVValue)]

    static func obj(_ entries: Entries) -> BinaryKVValue { .object(BinaryKVObject(entries: entries)) }

    static func bit(_ api: String, hidden: BinaryKVValue? = nil, names: [String: String] = ["english": "N-\("")"], desc: [String: String] = ["english": "D"]) -> BinaryKVValue {
        var display: Entries = [
            ("name", obj(names.sorted { $0.key < $1.key }.map { ($0.key, .string($0.value)) })),
            ("desc", obj(desc.sorted { $0.key < $1.key }.map { ($0.key, .string($0.value)) })),
        ]
        if let hidden { display.append(("hidden", hidden)) }
        display.append(("icon", .string("\(api).jpg")))
        display.append(("icon_gray", .string("\(api)_g.jpg")))
        return obj([("name", .string(api)), ("display", obj(display))])
    }

    /// stat 1: bits 0,1,2 (A, B, C); stat 2: no bits; stat 3: bit 0 (D).
    static func schema(hidden: [String: BinaryKVValue] = [:], names: [String: [String: String]] = [:]) -> BinaryKVObject {
        func b(_ api: String) -> BinaryKVValue {
            bit(api, hidden: hidden[api], names: names[api] ?? ["english": api], desc: ["english": "d \(api)"])
        }
        return BinaryKVObject(entries: [("5", obj([("stats", obj([
            ("1", obj([("type", .int32(4)), ("bits", obj([("0", b("A")), ("1", b("B")), ("2", b("C"))]))])),
            ("2", obj([("type", .int32(1))])),
            ("3", obj([("type", .int32(4)), ("bits", obj([("0", b("D"))]))])),
        ]))]))])
    }

    static func user(_ stats: [(id: String, data: Int32, times: [(String, Int32)])]) -> BinaryKVObject {
        BinaryKVObject(entries: [("cache", obj([("crc", .int32(1)), ("PendingChanges", .int32(0))]
            + stats.map { s in
                (s.id, obj([("data", .int32(s.data)), ("AchievementTimes", obj(s.times.map { ($0.0, .int32($0.1)) }))]))
            }))])
    }

    func dir(schema: BinaryKVObject?, user: BinaryKVObject?, userData: Data? = nil) throws -> URL {
        let d = try Fixtures.tempDir()
        if let schema { try BinaryKVWriter.encode(schema).write(to: d.appending(path: "UserGameStatsSchema_5.bin")) }
        if let userData { try userData.write(to: d.appending(path: "UserGameStats_9_5.bin")) }
        else if let user { try BinaryKVWriter.encode(user).write(to: d.appending(path: "UserGameStats_9_5.bin")) }
        return d
    }

    func read(_ d: URL, languages: [String] = []) -> [Achievement]? {
        AchievementReader.read(statsDir: d, appID: 5, accountID: 9, languages: languages)
    }

    @Test func unlockedFollowsDataBits() throws {
        let d = try dir(schema: Self.schema(), user: Self.user([("1", 0b101, [("0", 1000), ("2", 2000)])]))
        let list = try #require(read(d))
        let byID = Dictionary(uniqueKeysWithValues: list.map { ($0.id, $0) })
        #expect(byID["A"]?.isUnlocked == true)
        #expect(byID["A"]?.unlockedAt == Date(timeIntervalSince1970: 1000))
        #expect(byID["B"]?.isUnlocked == false)
        #expect(byID["B"]?.unlockedAt == nil)
        #expect(byID["C"]?.isUnlocked == true)
        #expect(byID["C"]?.unlockedAt == Date(timeIntervalSince1970: 2000))
        #expect(byID["D"]?.isUnlocked == false)
        #expect(byID["A"]?.icon == "A.jpg")
        #expect(byID["A"]?.iconGray == "A_g.jpg")
    }

    @Test func unlockedWithoutTimeHasNilDate() throws {
        let d = try dir(schema: Self.schema(), user: Self.user([("1", 0b010, [])]))
        let b = try #require(read(d)?.first { $0.id == "B" })
        #expect(b.isUnlocked)
        #expect(b.unlockedAt == nil)
    }

    @Test func statsWithoutBitsAreIgnored() throws {
        let d = try dir(schema: Self.schema(), user: Self.user([]))
        #expect(read(d)?.count == 4)
    }

    @Test func displayOrderIsRecentFirstThenSchema() throws {
        // A (t=100), B (no date), C (t=300), D (t=200) all unlocked except none pending: unlock A, B, C, D
        let all = try dir(schema: Self.schema(), user: Self.user([("1", 0b111, [("0", 100), ("2", 300)]), ("3", 1, [("0", 200)])]))
        #expect(read(all)?.map(\.id) == ["C", "D", "A", "B"])
        // Pending ones come after, by numeric stat then bit.
        let some = try dir(schema: Self.schema(), user: Self.user([("1", 0b010, [("1", 50)]), ("3", 1, [("0", 60)])]))
        #expect(read(some)?.map(\.id) == ["D", "B", "A", "C"])
    }

    @Test func hiddenFlagIsRead() throws {
        let s = Self.schema(hidden: ["A": .int32(1), "B": .string("1"), "C": .string("0")])
        let list = try #require(read(try dir(schema: s, user: Self.user([]))))
        let byID = Dictionary(uniqueKeysWithValues: list.map { ($0.id, $0.hidden) })
        #expect(byID == ["A": true, "B": true, "C": false, "D": false])
    }

    @Test func prefersRequestedLanguageThenEnglish() throws {
        let s = Self.schema(names: ["A": ["english": "Hello", "spanish": "Hola"], "B": ["english": "Only English"]])
        let list = try #require(read(try dir(schema: s, user: Self.user([])), languages: ["spanish"]))
        #expect(list.first { $0.id == "A" }?.name == "Hola")
        #expect(list.first { $0.id == "B" }?.name == "Only English")
    }

    @Test func userFileWithoutStatsIsZeroUnlocked() throws {
        let list = try #require(read(try dir(schema: Self.schema(), user: Self.user([]))))
        #expect(list.count == 4)
        #expect(list.filter(\.isUnlocked).isEmpty)
    }

    @Test func missingUserFileIsUnknown() throws {
        #expect(read(try dir(schema: Self.schema(), user: nil)) == nil)
    }

    @Test func missingSchemaIsUnknown() throws {
        #expect(read(try dir(schema: nil, user: Self.user([]))) == nil)
    }

    @Test func truncatedUserStatsIsUnknown() throws {
        let full = BinaryKVWriter.encode(Self.user([("1", 1, [("0", 5)])]))
        let d = try dir(schema: Self.schema(), user: nil, userData: full.prefix(full.count - 6))
        #expect(read(d) == nil)
    }

    @Test func progressAndFilters() {
        func a(_ id: String, _ u: Bool) -> Achievement {
            Achievement(id: id, name: id, description: "", hidden: false, icon: "", iconGray: "", isUnlocked: u, unlockedAt: nil)
        }
        let list = [a("1", true), a("2", false), a("3", false)]
        #expect(AchievementProgress(list).percent == 33)
        #expect(AchievementProgress([]).percent == 0)
        #expect(AchievementFilter.unlocked.apply(list).map(\.id) == ["1"])
        #expect(AchievementFilter.locked.apply(list).map(\.id) == ["2", "3"])
        #expect(AchievementFilter.all.apply(list) == list)
    }

    @Test func iconURLFormat() {
        #expect(AchievementReader.iconURL(appID: 367520, file: "abc.jpg").absoluteString
            == "https://shared.akamai.steamstatic.com/community_assets/images/apps/367520/abc.jpg")
    }

    @Test func iconIsDownloadedOnceAndCached() async throws {
        let url = AchievementReader.iconURL(appID: 5, file: "x.jpg")
        let fetcher = FakeArtworkFetcher([url: Data("img".utf8)])
        let cache = try Fixtures.tempDir()
        let icons = AchievementIcons(cacheDir: cache, fetcher: fetcher)
        #expect(icons.local(appID: 5, file: "x.jpg") == nil)
        let first = await icons.resolve(appID: 5, file: "x.jpg")
        let second = await icons.resolve(appID: 5, file: "x.jpg")
        #expect(first == cache.appending(path: "5/x.jpg"))
        #expect(second == first)
        #expect(fetcher.requests == [url])
    }
}

@Suite(.enabled(if: ProcessInfo.processInfo.environment["UNBOUND_INTEGRATION"] == "1"))
struct RealAchievementsTests {
    @Test func readsRealAchievements() throws {
        let paths = AppPaths.standard
        let ids = try FileManager.default.contentsOfDirectory(atPath: paths.bottles.path)
        let bottles = ids.map { Bottle(id: $0, name: $0, createdAt: .distantPast) }
        let install = try #require(SteamWindowsInstall.locate(in: bottles, paths: paths))
        let list = try #require(SteamLibraryReader(install: install)
            .achievements(appID: 5037200, owner: 76561198185567994, languages: ["spanish"]))
        let dated = list.compactMap(\.unlockedAt)
        #expect(!dated.isEmpty)
        #expect(dated.allSatisfy { Calendar.current.component(.year, from: $0) == 2026 })
        #expect(list.first?.isUnlocked == true)
    }
}
