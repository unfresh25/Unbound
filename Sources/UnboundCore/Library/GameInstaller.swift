import Foundation

public enum GameInstallStep: Sendable, Equatable {
    case preparing(Double)
    case creatingBottle
    /// An installer working on its own; `copied` is what its folder holds so far, when known.
    case installing(copied: Int64?)
    case unchanged
    /// An installer with its own window: the owner follows its steps.
    case waitingForInstaller
    case finding
}

struct InstallProgressMonitor {
    private var lastChange: (bytes: Int64, time: ContinuousClock.Instant)?

    mutating func step(bytes: Int64, at time: ContinuousClock.Instant) -> GameInstallStep {
        if let lastChange, lastChange.bytes == bytes {
            if time - lastChange.time >= .seconds(180) { return .unchanged }
        } else {
            lastChange = (bytes, time)
        }
        return .installing(copied: bytes)
    }
}

public enum GameInstallError: Error, Equatable {
    case notEnoughSpace(needed: Int64)
    case installerFailed(exitCode: Int32)
    case noGameFound
}

/// An install that left several programs: the owner picks the game. Until then the bottle stays
/// marked as installing.
public struct PendingGameChoice: Sendable, Equatable {
    public var bottleID: String
    public var name: String
    /// Biggest first.
    public var candidates: [GameCandidate]
    /// Where an installer working on its own was told to install, relative to `drive_c`.
    var installRoot: String?
}

public enum GameInstallOutcome: Sendable, Equatable {
    case installed(InstalledGame)
    case choose(PendingGameChoice)
}

/// Installs a Windows game into a new bottle with DXVK and works out which program is the game.
/// A failure or a cancellation leaves no bottle behind.
public struct GameInstaller: Sendable {
    public typealias PrepareRuntimes = SteamInstaller.PrepareRuntimes

    private let paths: AppPaths
    private let runner: any ProcessRunner
    private let freeSpace: @Sendable (URL) -> Int64?
    private let now: @Sendable () -> Date
    private let prepareRuntimes: PrepareRuntimes

    public init(paths: AppPaths, runner: any ProcessRunner,
                freeSpace: @escaping @Sendable (URL) -> Int64? = GameInstaller.availableSpace,
                now: @escaping @Sendable () -> Date = Date.init, prepareRuntimes: @escaping PrepareRuntimes) {
        self.paths = paths
        self.runner = runner
        self.freeSpace = freeSpace
        self.now = now
        self.prepareRuntimes = prepareRuntimes
    }

    /// Room on the disk that holds Unbound's bottles, as macOS counts it for things the user asked for.
    public static let availableSpace: @Sendable (URL) -> Int64? = { url in
        var probe = url
        while !FileManager.default.fileExists(atPath: probe.path), probe.pathComponents.count > 1 {
            probe.deleteLastPathComponent()
        }
        return (try? probe.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey]))?
            .volumeAvailableCapacityForImportantUsage
    }

    public func install(_ file: InstallerFile,
                        progress: @escaping @Sendable (GameInstallStep) -> Void) async throws -> GameInstallOutcome {
        let needed = file.bytes * 2
        if let free = freeSpace(paths.bottles), free < needed { throw GameInstallError.notEnoughSpace(needed: needed) }

        progress(.preparing(0))
        let (wine, dxvkRoot) = try await prepareRuntimes { progress(.preparing($0)) }
        try Task.checkCancellation()

        progress(.creatingBottle)
        let bottles = BottleManager(paths: paths, wine: wine, runner: runner)
        var bottle = try await bottles.create(name: file.name)
        let store = WindowsGameStore(paths: paths)
        do {
            try store.markInstalling(bottle.id)
            try Task.checkCancellation()
            try DXVKInstaller().install(dxvkRoot: dxvkRoot, into: paths.bottle(bottle.id))
            bottle.dxvkInstalled = true
            try await bottles.save(bottle)

            let driveC = store.driveC(bottle.id)
            let before = GameFinder.executables(in: driveC)
            let launcher = Launcher(paths: paths, wine: wine, runner: runner)
            let kind = InstallerScanner.kind(of: file.url)
            let installRoot = kind == .innoSetup ? "Games/\(Self.folderName(for: file.name))" : nil

            let spec: ProcessSpec
            switch kind {
            case .innoSetup:
                spec = launcher.spec(for: file.url, arguments: [
                    "/VERYSILENT", "/SUPPRESSMSGBOXES", "/NORESTART", "/SP-",
                    "/DIR=" + WindowsGameStore.windowsPath(installRoot ?? ""),
                ], in: bottle)
            case .msi:
                let windowsPath = "Z:" + file.url.path.replacingOccurrences(of: "/", with: #"\"#)
                spec = launcher.builtinSpec(["msiexec", "/i", windowsPath], in: bottle)
            case .other:
                spec = launcher.spec(for: file.url, arguments: [], in: bottle)
            }
            let result = try await runInstaller(spec, bottle: bottle, bottles: bottles,
                                                watching: installRoot.map { driveC.appending(path: $0) }, progress: progress)
            try Task.checkCancellation()
            // 3010 and 1641: installed, and asks for a restart Wine doesn't need.
            guard [0, 3010, 1641].contains(result.exitCode) else { throw GameInstallError.installerFailed(exitCode: result.exitCode) }

            progress(.finding)
            switch GameFinder.find(in: driveC, before: before) {
            case .gog(let gog):
                let game = WindowsGame(name: gog.name, exe: gog.exe, folder: gog.folder, arguments: gog.arguments,
                                       gogID: gog.gogID, installedAt: now())
                return .installed(try save(game, bottleID: bottle.id))
            case .candidates(let candidates) where candidates.count == 1:
                let choice = PendingGameChoice(bottleID: bottle.id, name: file.name, candidates: candidates, installRoot: installRoot)
                return .installed(try finish(choice, exe: candidates[0]))
            case .candidates(let candidates) where !candidates.isEmpty:
                return .choose(PendingGameChoice(bottleID: bottle.id, name: file.name, candidates: candidates,
                                                 installRoot: installRoot))
            case .candidates:
                throw GameInstallError.noGameFound
            }
        } catch {
            try? await bottles.delete(id: bottle.id)
            throw error
        }
    }

    /// Saves the program the owner picked as the game.
    public func finish(_ choice: PendingGameChoice, exe: GameCandidate) throws -> InstalledGame {
        // An installer told where to go keeps the whole folder as the game's; otherwise, the program's own.
        let folder = choice.installRoot.flatMap { exe.exe.hasPrefix($0 + "/") ? $0 : nil } ?? exe.folder
        let game = WindowsGame(name: choice.name, exe: exe.exe, folder: folder, installedAt: now())
        return try save(game, bottleID: choice.bottleID)
    }

    /// Stops whatever runs in the bottle and deletes it. The runtimes are already there by then,
    /// so preparing them only finds them.
    public func abandon(bottleID: String) async {
        if let wine = try? await prepareRuntimes({ _ in }).wine {
            try? await BottleManager(paths: paths, wine: wine, runner: runner).delete(id: bottleID)
        }
        let prefix = paths.bottle(bottleID)
        if FileManager.default.fileExists(atPath: prefix.path) { try? FileManager.default.removeItem(at: prefix) }
    }

    /// A folder name Windows accepts.
    static func folderName(for name: String) -> String {
        let banned = CharacterSet(charactersIn: #"\/:*?"<>|"#).union(.controlCharacters)
        let cleaned = String(String.UnicodeScalarView(name.unicodeScalars.filter { !banned.contains($0) }))
            .split(separator: " ", omittingEmptySubsequences: true).joined(separator: " ")
            .trimmingCharacters(in: CharacterSet(charactersIn: ". "))
        return cleaned.isEmpty ? "Game" : cleaned
    }

    // MARK: - Private

    private func save(_ game: WindowsGame, bottleID: String) throws -> InstalledGame {
        let store = WindowsGameStore(paths: paths)
        try store.save(game, bottleID: bottleID)
        try store.clearInstalling(bottleID)
        return InstalledGame(bottleID: bottleID, game: game)
    }

    /// Runs the installer. Cancelling stops everything in the bottle, which ends the installer.
    /// While an installer works on its own, its folder is weighed every 3 s.
    private func runInstaller(_ spec: ProcessSpec, bottle: Bottle, bottles: BottleManager, watching folder: URL?,
                              progress: @escaping @Sendable (GameInstallStep) -> Void) async throws -> ProcessResult {
        progress(folder == nil ? .waitingForInstaller : .installing(copied: nil))
        let weigh = folder.map { folder in
            Task.detached(priority: .utility) {
                var monitor = InstallProgressMonitor()
                while !Task.isCancelled {
                    do { try await Task.sleep(for: .seconds(3)) } catch { return }
                    let bytes = DirectorySize.bytes(of: folder)
                    guard !Task.isCancelled else { return }
                    progress(monitor.step(bytes: bytes, at: .now))
                }
            }
        }
        defer { weigh?.cancel() }
        let runner = runner
        return try await withTaskCancellationHandler {
            if let log = spec.logFile {
                try? FileManager.default.createDirectory(at: log.deletingLastPathComponent(), withIntermediateDirectories: true)
            }
            if folder != nil, let source = spec.arguments.first,
               let argument = FreeArcSetup.loaderArgument(for: URL(filePath: source)) {
                let setup = FreeArcSetup(drive: paths.bottle(bottle.id).appending(path: "drive_c"), installer: URL(filePath: source))
                return try await setup.run(spec: spec, argument: argument, runner: runner) {
                    try await bottles.killAll(in: bottle)
                }
            }
            return try await runner.run(spec)
        } onCancel: {
            Task { try? await bottles.killAll(in: bottle) }
        }
    }
}

/// What a folder's files take on disk.
public enum DirectorySize {
    public static func bytes(of folder: URL) -> Int64 {
        guard let walker = FileManager.default.enumerator(
            at: folder, includingPropertiesForKeys: [.totalFileAllocatedSizeKey, .isRegularFileKey]) else { return 0 }
        var total: Int64 = 0
        for case let url as URL in walker {
            let values = try? url.resourceValues(forKeys: [.totalFileAllocatedSizeKey, .isRegularFileKey])
            if values?.isRegularFile == true { total += Int64(values?.totalFileAllocatedSize ?? 0) }
        }
        return total
    }
}
