import Foundation
import Testing
@testable import UnboundCore

/// Real Wine. Run with UNBOUND_INTEGRATION=1. Set UNBOUND_WINE_ARCHIVE to a local copy of the
/// pinned Wine archive to skip the ~230 MB download (it is still checksum-verified).
@Suite(.enabled(if: ProcessInfo.processInfo.environment["UNBOUND_INTEGRATION"] == "1"), .serialized)
struct IntegrationTests {
    @Test(.timeLimit(.minutes(10))) func realBottleBootsAndRunsCmd() async throws {
        let paths = AppPaths.temp()
        let runner = SystemProcessRunner()
        let downloader: any Downloader = ProcessInfo.processInfo.environment["UNBOUND_WINE_ARCHIVE"]
            .map { LocalArchiveDownloader(archive: URL(filePath: $0)) } ?? URLSessionDownloader()
        let installer = RuntimeInstaller(paths: paths, downloader: downloader, runner: runner)
        let wine = WineInstallation(root: try await installer.install(Runtimes.wine) { _ in })

        let manager = BottleManager(paths: paths, wine: wine, runner: runner)
        let bottle = try await manager.create(name: "it")
        #expect(FileManager.default.fileExists(atPath: paths.bottle(bottle.id).appending(path: "drive_c/windows/system32").path))

        let env = WineEnvironment.make(wine: wine, prefix: paths.bottle(bottle.id), backend: .wined3d,
                                       base: ProcessInfo.processInfo.environment)
        let result = try await runner.run(ProcessSpec(executable: wine.wine, arguments: ["cmd", "/c", "echo", "hola"], environment: env))
        #expect(result.exitCode == 0)
        #expect(result.output.contains("hola"))

        try await manager.delete(id: bottle.id)
        try? FileManager.default.removeItem(at: paths.root)
    }
}

struct LocalArchiveDownloader: Downloader {
    let archive: URL
    func download(_ url: URL, to destination: URL, progress: @escaping @Sendable (Double) -> Void) async throws {
        try FileManager.default.createDirectory(at: destination.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? FileManager.default.removeItem(at: destination)
        try FileManager.default.copyItem(at: archive, to: destination)
    }
}
