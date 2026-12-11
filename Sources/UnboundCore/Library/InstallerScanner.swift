import Foundation

/// A Windows installer the owner can pick, with the name to show and what it weighs.
public struct InstallerFile: Sendable, Equatable, Identifiable {
    public var url: URL
    public var name: String
    /// The installer and the `.bin` files that go with it.
    public var bytes: Int64
    public var modified: Date

    public var id: String { url.path }

    public init(url: URL, name: String, bytes: Int64, modified: Date) {
        self.url = url
        self.name = name
        self.bytes = bytes
        self.modified = modified
    }
}

/// How an installer can be run.
public enum InstallerKind: Sendable, Equatable {
    /// Inno Setup (GOG's offline installers): it installs on its own, without windows.
    case innoSetup
    case msi
    /// Anything else shows its own window.
    case other
}

/// Finds Windows installers in a folder (Downloads) and in the folders inside it, one level down.
/// It only looks at names, sizes and dates.
public struct InstallerScanner: Sendable {
    public let folder: URL

    public init(folder: URL) {
        self.folder = folder
    }

    public static var downloads: URL {
        FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask)[0]
    }

    /// Newest first.
    public func installers(limit: Int = 6) -> [InstallerFile] {
        let fm = FileManager.default
        let keys: [URLResourceKey] = [.isDirectoryKey, .isPackageKey]
        guard let top = try? fm.contentsOfDirectory(at: folder, includingPropertiesForKeys: keys, options: [.skipsHiddenFiles]) else {
            return []
        }
        var files: [URL] = []
        for url in top {
            let values = try? url.resourceValues(forKeys: Set(keys))
            if values?.isDirectory == true, values?.isPackage != true {
                files += (try? fm.contentsOfDirectory(at: url, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles])) ?? []
            } else {
                files.append(url)
            }
        }
        return files.compactMap(Self.file(at:))
            .sorted { $0.modified > $1.modified }
            .prefix(limit)
            .map { $0 }
    }

    /// The installer at `url`, or nil if it isn't one Unbound offers.
    public static func file(at url: URL) -> InstallerFile? {
        let ext = url.pathExtension.lowercased()
        guard ext == "exe" || ext == "msi" else { return nil }
        let lower = url.lastPathComponent.lowercased()
        // Patches need a game already installed; GOG Galaxy and Steam aren't games.
        guard !lower.hasPrefix("patch_"), !lower.hasPrefix("gog_galaxy"), !lower.hasPrefix("steamsetup") else { return nil }
        guard let values = try? url.resourceValues(forKeys: [.fileSizeKey, .contentModificationDateKey, .isRegularFileKey]),
              values.isRegularFile == true else { return nil }
        let companions = companions(of: url).reduce(Int64(0)) { total, bin in
            total + Int64((try? bin.resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0)
        }
        return InstallerFile(url: url, name: displayName(for: url), bytes: Int64(values.fileSize ?? 0) + companions,
                             modified: values.contentModificationDate ?? .distantPast)
    }

    /// The `.bin` files beside a GOG installer: `<name>-1.bin`, `<name>-2.bin`…
    public static func companions(of url: URL) -> [URL] {
        let base = url.deletingPathExtension().lastPathComponent + "-"
        let names = (try? FileManager.default.contentsOfDirectory(atPath: url.deletingLastPathComponent().path)) ?? []
        return names.filter { $0.hasPrefix(base) && $0.lowercased().hasSuffix(".bin") }
            .map { url.deletingLastPathComponent().appending(path: $0) }
    }

    /// `setup_overcooked_2_6.231.1_dlcfix_(85597).exe` → "Overcooked 2". A file called only
    /// setup or install takes its folder's name.
    public static func displayName(for url: URL) -> String {
        let stem = url.deletingPathExtension().lastPathComponent
        if ["setup", "install", "installer"].contains(stem.lowercased()) {
            return url.deletingLastPathComponent().lastPathComponent
        }
        var words = stem.split(separator: "_").map(String.init)
        if words.first?.lowercased() == "setup", words.count > 1 { words.removeFirst() }
        // GOG puts the version and build after the name: the first part with a dot or a bracket.
        if let end = words.firstIndex(where: { $0.contains(".") || $0.hasPrefix("(") }), end > 0 {
            words = Array(words[..<end])
        }
        let name = words.joined(separator: " ")
        guard name == name.lowercased() else { return name }
        return name.split(separator: " ").map { $0.prefix(1).uppercased() + $0.dropFirst() }.joined(separator: " ")
    }

    /// Reads the start of the file: Inno Setup leaves its signature there.
    public static func kind(of url: URL) -> InstallerKind {
        if url.pathExtension.lowercased() == "msi" { return .msi }
        guard let handle = try? FileHandle(forReadingFrom: url) else { return .other }
        defer { try? handle.close() }
        let head = (try? handle.read(upToCount: 4 << 20)) ?? Data()
        return head.range(of: Data("Inno Setup Setup Data".utf8)) != nil ? .innoSetup : .other
    }
}
