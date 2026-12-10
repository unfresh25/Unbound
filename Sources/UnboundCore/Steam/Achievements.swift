import Foundation

public struct Achievement: Sendable, Equatable, Identifiable {
    /// The achievement's API name.
    public var id: String
    public var name: String
    public var description: String
    public var hidden: Bool
    public var icon: String
    public var iconGray: String
    public var isUnlocked: Bool
    public var unlockedAt: Date?

    public init(id: String, name: String, description: String, hidden: Bool, icon: String, iconGray: String,
                isUnlocked: Bool, unlockedAt: Date?) {
        self.id = id
        self.name = name
        self.description = description
        self.hidden = hidden
        self.icon = icon
        self.iconGray = iconGray
        self.isUnlocked = isUnlocked
        self.unlockedAt = unlockedAt
    }
}

public struct AchievementProgress: Sendable, Equatable {
    public var unlocked: Int
    public var total: Int

    public init(_ list: [Achievement]) {
        unlocked = list.filter(\.isUnlocked).count
        total = list.count
    }

    /// Rounded down; 0 when there are no achievements.
    public var percent: Int { total == 0 ? 0 : unlocked * 100 / total }
}

public enum AchievementFilter: Int, CaseIterable, Sendable {
    case all, unlocked, locked

    public func apply(_ list: [Achievement]) -> [Achievement] {
        switch self {
        case .all: list
        case .unlocked: list.filter(\.isUnlocked)
        case .locked: list.filter { !$0.isUnlocked }
        }
    }
}

/// Reads achievements from Steam's local `appcache/stats` files. Never writes them.
public enum AchievementReader {
    private static let iconBase = URL(string: "https://shared.akamai.steamstatic.com/community_assets/images/apps")!

    public static func iconURL(appID: Int, file: String) -> URL {
        iconBase.appending(path: "\(appID)").appending(path: file)
    }

    /// `nil` when the schema or the user's file is missing or unreadable; otherwise the list in display
    /// order: unlocked newest first (undated last), then the pending ones by stat and bit.
    public static func read(statsDir: URL, appID: Int, accountID: UInt64, languages: [String]) -> [Achievement]? {
        guard let schemaData = try? Data(contentsOf: statsDir.appending(path: "UserGameStatsSchema_\(appID).bin")),
              let userData = try? Data(contentsOf: statsDir.appending(path: "UserGameStats_\(accountID)_\(appID).bin")),
              let schema = try? BinaryKV.parse(schemaData),
              let user = try? BinaryKV.parse(userData) else { return nil }

        let root = schema.object("\(appID)") ?? schema.entries.lazy.compactMap { entry -> BinaryKVObject? in
            if case .object(let o) = entry.value { o } else { nil }
        }.first
        guard let stats = root?.object("stats") else { return [] }
        let userStats = user.object("cache")
        let langs = languages + ["english"]

        var items: [(statID: Int, bit: Int, achievement: Achievement)] = []
        for entry in stats.entries {
            guard case .object(let stat) = entry.value, let bits = stat.object("bits") else { continue }
            let userStat = userStats?.object(entry.key)
            let mask = userStat.flatMap { unlockMask($0["data"]) } ?? 0
            let times = userStat?.object("AchievementTimes")
            for bitEntry in bits.entries {
                guard case .object(let def) = bitEntry.value, let apiName = def.string("name"),
                      let bit = Int(bitEntry.key), (0..<64).contains(bit) else { continue }
                let display = def.object("display")
                let unlocked = mask & (1 << UInt64(bit)) != 0
                let date = unlocked ? times?.int(bitEntry.key).map { Date(timeIntervalSince1970: TimeInterval($0)) } : nil
                items.append((Int(entry.key) ?? Int.max, bit, Achievement(
                    id: apiName,
                    name: localized(display?.object("name"), langs) ?? apiName,
                    description: localized(display?.object("desc"), langs) ?? "",
                    hidden: isTrue(display?["hidden"]),
                    icon: display?.string("icon") ?? "",
                    iconGray: display?.string("icon_gray") ?? "",
                    isUnlocked: unlocked,
                    unlockedAt: date)))
            }
        }

        let unlocked = items.filter(\.achievement.isUnlocked)
        let dated = unlocked.filter { $0.achievement.unlockedAt != nil }
            .enumerated()
            .sorted { a, b in
                let (da, db) = (a.element.achievement.unlockedAt!, b.element.achievement.unlockedAt!)
                return da != db ? da > db : a.offset < b.offset
            }.map(\.element)
        let undated = unlocked.filter { $0.achievement.unlockedAt == nil }
        let pending = items.filter { !$0.achievement.isUnlocked }
            .sorted { ($0.statID, $0.bit) < ($1.statID, $1.bit) }
        return (dated + undated + pending).map(\.achievement)
    }

    private static func unlockMask(_ value: BinaryKVValue?) -> UInt64? {
        switch value {
        case .int32(let v): UInt64(UInt32(bitPattern: v))
        case .uint64(let v): v
        default: nil
        }
    }

    private static func isTrue(_ value: BinaryKVValue?) -> Bool {
        switch value {
        case .int32(let v): v != 0
        case .uint64(let v): v != 0
        case .string(let s): s != "0" && !s.isEmpty
        default: false
        }
    }

    private static func localized(_ object: BinaryKVObject?, _ languages: [String]) -> String? {
        guard let object else { return nil }
        for language in languages {
            if let text = object.string(language), !text.isEmpty { return text }
        }
        return nil
    }
}

/// Achievement icons, downloaded once into `cacheDir/<appid>/<file>`.
public struct AchievementIcons: Sendable {
    private let cacheDir: URL
    private let fetcher: any ArtworkFetcher

    public init(cacheDir: URL, fetcher: any ArtworkFetcher) {
        self.cacheDir = cacheDir
        self.fetcher = fetcher
    }

    /// Only a file already on disk; never touches the network.
    public func local(appID: Int, file: String) -> URL? {
        guard !file.isEmpty else { return nil }
        let url = cacheDir.appending(path: "\(appID)").appending(path: file)
        return FileManager.default.fileExists(atPath: url.path) ? url : nil
    }

    public func resolve(appID: Int, file: String) async -> URL? {
        if let url = local(appID: appID, file: file) { return url }
        guard !file.isEmpty, !file.contains("/") else { return nil }
        let dir = cacheDir.appending(path: "\(appID)")
        do {
            guard let data = try await fetcher.fetch(AchievementReader.iconURL(appID: appID, file: file)) else { return nil }
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            let target = dir.appending(path: file)
            try data.write(to: target, options: .atomic)
            return target
        } catch {
            return nil
        }
    }
}
