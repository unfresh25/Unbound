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
