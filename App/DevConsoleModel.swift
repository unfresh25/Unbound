import AppKit
import Foundation
import Observation
import UnboundCore

/// Developer window state. Not the final console UI.
@MainActor @Observable
final class DevConsoleModel {
    let paths = AppPaths.standard
    private let runner = SystemProcessRunner()
    private var installer: RuntimeInstaller { RuntimeInstaller(paths: paths, downloader: URLSessionDownloader(), runner: runner) }

    var rosettaOK = SystemCheck.rosettaInstalled()
    var wineRoot: URL?
    var dxvkRoot: URL?
    var installProgress: Double?
    var bottles: [Bottle] = []
    var selectedBottleID: Bottle.ID?
    var lastLog: URL?
    var errorMessage: String?

    var wine: WineInstallation? { wineRoot.map { WineInstallation(root: $0) } }
    private var manager: BottleManager? { wine.map { BottleManager(paths: paths, wine: $0, runner: runner) } }

    func refresh() async {
        wineRoot = await installer.installedRoot(Runtimes.wine)
        dxvkRoot = await installer.installedRoot(Runtimes.dxvk)
        bottles = (try? await manager?.list()) ?? []
        if selectedBottleID == nil || !bottles.contains(where: { $0.id == selectedBottleID }) {
            selectedBottleID = bottles.first?.id
        }
    }

    func installRuntimes() async {
        installProgress = 0
        defer { installProgress = nil }
        await perform {
            for (i, d) in [Runtimes.wine, Runtimes.dxvk].enumerated() {
                _ = try await self.installer.install(d) { p in
                    Task { @MainActor in self.installProgress = (Double(i) + p) / 2 }
                }
            }
        }
        await refresh()
    }

    func createBottle(named name: String) async {
        await perform { _ = try await self.manager?.create(name: name) }
        await refresh()
    }

    func setBackend(_ backend: GraphicsBackend, for bottle: Bottle) async {
        var b = bottle
        b.backend = backend
        await perform { try await self.manager?.save(b) }
        await refresh()
    }

    func installDXVK(in bottle: Bottle) async {
        guard let dxvkRoot else { return }
        await perform {
            try DXVKInstaller().install(dxvkRoot: dxvkRoot, into: self.paths.bottle(bottle.id))
            var b = bottle
            b.dxvkInstalled = true
            try await self.manager?.save(b)
        }
        await refresh()
    }

    func delete(_ bottle: Bottle) async {
        await perform { try await self.manager?.delete(id: bottle.id) }
        await refresh()
    }

    func open(_ exe: URL, in bottle: Bottle) async {
        guard let wine else { return }
        await perform {
            let launcher = Launcher(paths: self.paths, wine: wine, runner: self.runner)
            self.lastLog = launcher.spec(for: exe, arguments: [], in: bottle).logFile
            _ = try launcher.launch(exe, arguments: [], in: bottle)
        }
    }

    func revealLog() {
        if let lastLog { NSWorkspace.shared.activateFileViewerSelecting([lastLog]) }
    }

    private func perform(_ work: @escaping () async throws -> Void) async {
        do { try await work() } catch { errorMessage = Self.describe(error) }
    }

    static func describe(_ error: Error) -> String {
        switch error {
        case RuntimeError.checksumMismatch:
            String(localized: "La descarga llegó dañada. Inténtalo otra vez.")
        case RuntimeError.extractionFailed, RuntimeError.missingRoot:
            String(localized: "No se pudo descomprimir la descarga. Inténtalo otra vez.")
        case BottleError.initFailed:
            String(localized: "Wine no pudo preparar el bottle. Revisa que Rosetta esté instalado.")
        case BottleError.notFound:
            String(localized: "Ese bottle ya no existe.")
        default:
            error.localizedDescription
        }
    }
}
