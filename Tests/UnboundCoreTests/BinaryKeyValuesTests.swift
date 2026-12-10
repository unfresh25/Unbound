import Foundation
import Testing
@testable import UnboundCore

struct BinaryKeyValuesTests {
    private static let sample = BinaryKVObject(entries: [
        ("name", .string("CHARMED")),
        ("id", .int32(-465534161)),
        ("ratio", .float(1.5)),
        ("stamp", .uint64(76561198185567994)),
        ("AchievementTimes", .object(BinaryKVObject(entries: [("ACH_1", .int32(1700000000))]))),
    ])

    @Test func parsesEveryType() throws {
        let obj = try BinaryKV.parse(BinaryKVWriter.encode(Self.sample))
        #expect(obj == Self.sample)
        #expect(obj.string("name") == "CHARMED")
        #expect(obj["id"] == .int32(-465534161))
        #expect(obj["ratio"] == .float(1.5))
        #expect(obj["stamp"] == .uint64(76561198185567994))
        #expect(obj.int("id") == -465534161)
        #expect(obj.int("stamp") == 76561198185567994)
        #expect(obj.int("name") == nil)
        #expect(obj.object("AchievementTimes")?.int("ACH_1") == 1700000000)
    }

    @Test func lookupIgnoresCase() throws {
        let obj = try BinaryKV.parse(BinaryKVWriter.encode(Self.sample))
        #expect(obj.object("achievementtimes") != nil)
    }

    @Test func truncatedFileThrows() {
        let bytes = BinaryKVWriter.encode(Self.sample).dropLast(2)
        #expect(throws: BinaryKVError.truncated) { try BinaryKV.parse(Data(bytes)) }
    }

    @Test func unknownTypeThrows() {
        #expect(throws: BinaryKVError.unknownType(5)) { try BinaryKV.parse(Data([0x05, 0x61, 0x00])) }
    }
}

@Suite(.enabled(if: ProcessInfo.processInfo.environment["UNBOUND_INTEGRATION"] == "1"))
struct BinaryKeyValuesIntegrationTests {
    @Test func parsesRealSchema() throws {
        let url = URL.homeDirectory.appending(path:
            "Library/Application Support/Unbound/Bottles/c210b9bb-6bcf-4b3f-b5c9-e7fc92c1ebbe/drive_c/Program Files (x86)/Steam/appcache/stats/UserGameStatsSchema_367520.bin")
        let root = try BinaryKV.parse(Data(contentsOf: url))
        let stats = try #require(root.object("367520")?.object("stats"))
        let bits = stats.entries.compactMap { entry -> Int? in
            guard case .object(let stat) = entry.value else { return nil }
            return stat.object("bits")?.entries.count
        }
        #expect(bits.reduce(0, +) == 63)
    }
}
