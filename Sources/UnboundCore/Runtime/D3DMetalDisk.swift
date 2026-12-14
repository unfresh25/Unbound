import Foundation

/// Finds Apple's disk image with D3DMetal: the file in Downloads, or the disk once it's open.
public enum D3DMetalDisk {
    public static let page = URL(string: "https://developer.apple.com/games/game-porting-toolkit/")!

    /// The newest "Evaluation environment for Windows games" image. Browsers give it its final
    /// name only when the download ends.
    public static func image(inDownloads folder: URL) -> URL? {
        files(in: folder)
            .filter { url in
                let name = url.lastPathComponent.lowercased().replacingOccurrences(of: "_", with: " ")
                return name.hasPrefix("evaluation environment for windows games") && name.hasSuffix(".dmg")
            }
            .max { modified($0) < modified($1) }
    }

    /// The open disk that holds D3DMetal, where Apple puts it. Other disks aren't searched.
    public static func volume(in volumes: URL = URL(filePath: "/Volumes")) -> URL? {
        files(in: volumes).first { D3DMetal.isLibrary($0.appending(path: "redist/lib")) }
    }

    private static func files(in folder: URL) -> [URL] {
        (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.contentModificationDateKey],
                                                      options: .skipsHiddenFiles)) ?? []
    }

    private static func modified(_ url: URL) -> Date {
        (try? url.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate ?? .distantPast
    }
}
