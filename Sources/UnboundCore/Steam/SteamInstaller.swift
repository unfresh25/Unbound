import Foundation

public enum SteamInstallStep: Sendable, Equatable {
    case preparing(Double)
    case creatingBottle
    case downloadingSteam(Double)
    case installingSteam
}

public enum SteamInstallError: Error, Equatable {
    case setupFailed(exitCode: Int32)
    case steamMissing
}

/// Sets up Windows Steam from nothing: runtimes, a bottle named "Steam", DXVK and Valve's installer.
/// A failure leaves no half-made bottle behind.
public struct SteamInstaller: Sendable {
    public static let setupURL = URL(string: "https://cdn.cloudflare.steamstatic.com/client/installer/SteamSetup.exe")!

    /// Makes sure Wine and DXVK are installed and returns them.
    public typealias PrepareRuntimes = @Sendable (_ progress: @escaping @Sendable (Double) -> Void) async throws
        -> (wine: WineInstallation, dxvkRoot: URL)

    private let paths: AppPaths
    private let downloader: any Downloader
    private let runner: any ProcessRunner
    private let setupURL: URL
    private let prepareRuntimes: PrepareRuntimes

    public init(paths: AppPaths, downloader: any Downloader, runner: any ProcessRunner,
                setupURL: URL = SteamInstaller.setupURL, prepareRuntimes: @escaping PrepareRuntimes) {
        self.paths = paths
        self.downloader = downloader
        self.runner = runner
        self.setupURL = setupURL
        self.prepareRuntimes = prepareRuntimes
    }

    /// The usual runtime preparation: install the pinned Wine and DXVK if they're missing.
    public static func runtimes(_ installer: RuntimeInstaller) -> PrepareRuntimes {
        { progress in
            let wine = try await installer.install(Runtimes.wine) { progress($0 / 2) }
            let dxvk = try await installer.install(Runtimes.dxvk) { progress(0.5 + $0 / 2) }
            return (WineInstallation(root: wine), dxvk)
        }
    }

    public static let bottleName = "Steam"

    public func install(progress: @escaping @Sendable (SteamInstallStep) -> Void) async throws -> SteamWindowsInstall {
        progress(.preparing(0))
        let (wine, dxvkRoot) = try await prepareRuntimes { progress(.preparing($0)) }

        progress(.creatingBottle)
        let bottles = BottleManager(paths: paths, wine: wine, runner: runner)
        var bottle = try await bottles.create(name: Self.bottleName)
        do {
            try DXVKInstaller().install(dxvkRoot: dxvkRoot, into: paths.bottle(bottle.id))
            bottle.dxvkInstalled = true
            try await bottles.save(bottle)

            progress(.downloadingSteam(0))
            try paths.createDirectories()
            let setup = paths.downloads.appending(path: "SteamSetup.exe")
            try await downloader.download(setupURL, to: setup) { progress(.downloadingSteam($0)) }
            defer { try? FileManager.default.removeItem(at: setup) }

            progress(.installingSteam)
            let launcher = Launcher(paths: paths, wine: wine, runner: runner)
            let result = try await runner.run(launcher.spec(for: setup, arguments: ["/S"], in: bottle))
            guard result.exitCode == 0 else { throw SteamInstallError.setupFailed(exitCode: result.exitCode) }

            let install = SteamWindowsInstall(bottle: bottle, prefix: paths.bottle(bottle.id))
            guard FileManager.default.fileExists(atPath: install.steamExe.path) else { throw SteamInstallError.steamMissing }
            return install
        } catch {
            try? await bottles.delete(id: bottle.id)
            throw error
        }
    }
}
