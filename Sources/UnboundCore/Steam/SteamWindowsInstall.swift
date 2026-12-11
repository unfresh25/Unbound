import Foundation

/// Windows Steam installed inside one of Unbound's bottles.
public struct SteamWindowsInstall: Sendable, Equatable {
    public static let relativeRoot = "drive_c/Program Files (x86)/Steam"

    public let bottle: Bottle
    public let prefix: URL

    public init(bottle: Bottle, prefix: URL) {
        self.bottle = bottle
        self.prefix = prefix
    }

    public var root: URL { prefix.appending(path: Self.relativeRoot) }
    public var steamExe: URL { root.appending(path: "steam.exe") }

    /// Maps `C:\…` or `D:\…` to the Mac path behind the bottle's `dosdevices` link for that drive.
    public func hostURL(windowsPath: String) -> URL? {
        let chars = Array(windowsPath)
        guard chars.count >= 2, chars[1] == ":", chars[0].isLetter else { return nil }
        let dosdevices = prefix.appending(path: "dosdevices")
        let link = dosdevices.appending(path: "\(chars[0].lowercased()):")
        guard let destination = try? FileManager.default.destinationOfSymbolicLink(atPath: link.path) else { return nil }
        var base = destination.hasPrefix("/")
            ? URL(filePath: destination, directoryHint: .isDirectory)
            : dosdevices.appending(path: destination).standardizedFileURL
        let rest = String(chars.dropFirst(2)).split(whereSeparator: { $0 == "\\" || $0 == "/" })
        for part in rest { base.append(path: String(part)) }
        return base
    }

    /// The most recently created bottle that contains `steam.exe`.
    /// Bottles the Steam installer made but never finished (Unbound quit mid-install), to clean up.
    public static func unfinished(in bottles: [Bottle], paths: AppPaths) -> [Bottle] {
        bottles.filter { bottle in
            bottle.name == SteamInstaller.bottleName
                && !FileManager.default.fileExists(atPath: SteamWindowsInstall(bottle: bottle, prefix: paths.bottle(bottle.id)).steamExe.path)
        }
    }

    public static func locate(in bottles: [Bottle], paths: AppPaths) -> SteamWindowsInstall? {
        bottles
            .map { SteamWindowsInstall(bottle: $0, prefix: paths.bottle($0.id)) }
            .filter { FileManager.default.fileExists(atPath: $0.steamExe.path) }
            // A game's bottle can hold a copy of steam.exe (some games ship one); it isn't Steam's.
            .filter { !WindowsGameStore(paths: paths).isGameBottle($0.bottle.id) }
            .max { $0.bottle.createdAt < $1.bottle.createdAt }
    }
}
