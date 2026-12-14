import ArgumentParser
import Foundation
import UnboundCore

/// Shared wiring for every command.
struct Context {
    let paths = AppPaths.standard
    let runner = SystemProcessRunner()
    var installer: RuntimeInstaller { RuntimeInstaller(paths: paths, downloader: URLSessionDownloader(), runner: runner) }

    func wine() async throws -> WineInstallation {
        guard let root = await installer.installedRoot(Runtimes.wine) else {
            throw ValidationError("Wine no está instalado. Ejecuta: unbound runtime install")
        }
        return try D3DMetal(paths: paths).prepare(WineInstallation(root: root))
    }

    func bottles() async throws -> BottleManager {
        BottleManager(paths: paths, wine: try await wine(), runner: runner)
    }
}

extension GraphicsBackend: ExpressibleByArgument {}
