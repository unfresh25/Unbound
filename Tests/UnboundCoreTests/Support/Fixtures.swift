import CryptoKit
import Foundation
@testable import UnboundCore

extension AppPaths {
    static func temp() -> AppPaths {
        AppPaths(root: FileManager.default.temporaryDirectory.appending(path: "unbound-tests-\(UUID().uuidString)"))
    }
}

enum Fixtures {
    static func tempDir() throws -> URL {
        let d = FileManager.default.temporaryDirectory.appending(path: "fx-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
        return d
    }

    static func sha256(of url: URL) throws -> String {
        SHA256.hash(data: try Data(contentsOf: url)).map { String(format: "%02x", $0) }.joined()
    }

    /// Builds a .tar.gz containing `rootSubpath/<file>` for each file.
    static func makeTarball(rootSubpath: String, files: [String], quarantine: Bool = false) throws -> (url: URL, sha256: String) {
        let src = try tempDir()
        for f in files {
            let file = src.appending(path: rootSubpath).appending(path: f)
            try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Data("x".utf8).write(to: file)
            if quarantine {
                try run("/usr/bin/xattr", ["-w", "com.apple.quarantine", "0081;00000000;Test;", file.path])
            }
        }
        let out = try tempDir().appending(path: "pkg.tar.gz")
        let top = rootSubpath.split(separator: "/").first.map(String.init) ?? rootSubpath
        try run("/usr/bin/tar", ["-czf", out.path, "-C", src.path, top])
        return (out, try sha256(of: out))
    }

    static func makeGarbage() throws -> (url: URL, sha256: String) {
        let out = try tempDir().appending(path: "bad.tar.gz")
        try Data("not a tarball at all".utf8).write(to: out)
        return (out, try sha256(of: out))
    }

    @discardableResult
    static func run(_ exe: String, _ args: [String]) throws -> Int32 {
        let p = Process()
        p.executableURL = URL(filePath: exe)
        p.arguments = args
        p.standardOutput = FileHandle.nullDevice
        p.standardError = FileHandle.nullDevice
        try p.run()
        p.waitUntilExit()
        return p.terminationStatus
    }
}

/// Copies the source file (a local fixture) to the destination, counting calls.
final class FakeDownloader: Downloader, @unchecked Sendable {
    private let lock = NSLock()
    private var _calls = 0
    var calls: Int { lock.withLock { _calls } }

    func download(_ url: URL, to destination: URL, progress: @escaping @Sendable (Double) -> Void) async throws {
        lock.withLock { _calls += 1 }
        try? FileManager.default.removeItem(at: destination)
        try FileManager.default.createDirectory(at: destination.deletingLastPathComponent(), withIntermediateDirectories: true)
        try FileManager.default.copyItem(at: url, to: destination)
        progress(1)
    }
}

extension WineInstallation {
    static let fake = WineInstallation(root: URL(filePath: "/fake/wine"))
}
