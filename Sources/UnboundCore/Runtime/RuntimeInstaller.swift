import CryptoKit
import Foundation

public enum RuntimeError: Error, Equatable {
    case checksumMismatch(expected: String, actual: String)
    case extractionFailed(exitCode: Int32)
    case missingRoot(String)
}

/// Downloads, verifies and extracts runtimes. An install either completes fully or leaves nothing behind.
public actor RuntimeInstaller {
    private static let markerName = ".unbound-runtime.json"

    private let paths: AppPaths
    private let downloader: any Downloader
    private let runner: any ProcessRunner

    public init(paths: AppPaths, downloader: any Downloader, runner: any ProcessRunner) {
        self.paths = paths
        self.downloader = downloader
        self.runner = runner
    }

    public func installedRoot(_ d: RuntimeDescriptor) -> URL? {
        let dir = paths.runtime(d.id)
        guard let data = try? Data(contentsOf: dir.appending(path: Self.markerName)),
              let marker = try? JSONDecoder().decode(RuntimeDescriptor.self, from: data),
              marker.id == d.id, marker.sha256 == d.sha256 else { return nil }
        let root = dir.appending(path: d.rootSubpath)
        return FileManager.default.fileExists(atPath: root.path) ? root : nil
    }

    public func install(_ d: RuntimeDescriptor, progress: @escaping @Sendable (Double) -> Void) async throws -> URL {
        if let root = installedRoot(d) { return root }
        let fm = FileManager.default
        try paths.createDirectories()

        let archive = paths.downloads.appending(path: d.url.lastPathComponent)
        try await downloader.download(d.url, to: archive, progress: progress)
        defer { try? fm.removeItem(at: archive) }

        let actual = try Self.sha256(of: archive)
        guard actual == d.sha256 else {
            throw RuntimeError.checksumMismatch(expected: d.sha256, actual: actual)
        }

        let tmp = paths.runtimes.appending(path: ".\(d.id).partial-\(UUID().uuidString)")
        try fm.createDirectory(at: tmp, withIntermediateDirectories: true)
        do {
            let tar = try await runner.run(ProcessSpec(executable: URL(filePath: "/usr/bin/tar"),
                                                       arguments: ["-xf", archive.path, "-C", tmp.path]))
            guard tar.exitCode == 0 else { throw RuntimeError.extractionFailed(exitCode: tar.exitCode) }
            guard fm.fileExists(atPath: tmp.appending(path: d.rootSubpath).path) else {
                throw RuntimeError.missingRoot(d.rootSubpath)
            }
            _ = try await runner.run(ProcessSpec(executable: URL(filePath: "/usr/bin/xattr"),
                                                 arguments: ["-dr", "com.apple.quarantine", tmp.path]))
            try JSONEncoder().encode(d).write(to: tmp.appending(path: Self.markerName))
            let final = paths.runtime(d.id)
            try? fm.removeItem(at: final)
            try fm.moveItem(at: tmp, to: final)
        } catch {
            try? fm.removeItem(at: tmp)
            throw error
        }
        guard let root = installedRoot(d) else { throw RuntimeError.missingRoot(d.rootSubpath) }
        return root
    }

    // MARK: - Updating

    /// The newest other version of this kind of runtime already here: what to use after an update
    /// of Unbound pins a newer one, until that one is downloaded.
    public func earlierRoot(than d: RuntimeDescriptor) -> URL? {
        others(than: d)
            .max { $0.version.compare($1.version, options: .numeric) == .orderedAscending }
            .map { paths.runtime($0.id).appending(path: $0.rootSubpath) }
    }

    /// Deletes the other versions of this kind of runtime, with their D3DMetal copies, once `d` is
    /// installed. `isInUse` is asked for each one's folder; those stay for another time.
    public func removeEarlierVersions(than d: RuntimeDescriptor, isInUse: @Sendable (URL) -> Bool) {
        guard installedRoot(d) != nil else { return }
        for old in others(than: d) where !isInUse(paths.runtime(old.id)) {
            for id in [old.id, old.id + D3DMetal.copySuffix] {
                try? FileManager.default.removeItem(at: paths.runtime(id))
            }
        }
    }

    /// The installed runtimes of the same kind as `d` that aren't `d`.
    private func others(than d: RuntimeDescriptor) -> [RuntimeDescriptor] {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: paths.runtimes.path)) ?? []
        return names.compactMap { name in
            guard name != d.id, !name.hasPrefix("."), !name.hasSuffix(D3DMetal.copySuffix),
                  let data = try? Data(contentsOf: paths.runtime(name).appending(path: Self.markerName)),
                  let marker = try? JSONDecoder().decode(RuntimeDescriptor.self, from: data),
                  marker.id == name, marker.kind == d.kind,
                  FileManager.default.fileExists(atPath: paths.runtime(name).appending(path: marker.rootSubpath).path)
            else { return nil }
            return marker
        }
    }

    static func sha256(of url: URL) throws -> String {
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        var hasher = SHA256()
        while let chunk = try handle.read(upToCount: 1 << 20), !chunk.isEmpty {
            hasher.update(data: chunk)
        }
        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }
}
