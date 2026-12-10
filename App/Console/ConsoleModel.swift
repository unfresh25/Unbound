import AppKit
import Foundation
import Observation
import OSLog
import UnboundCore

/// SwiftUI also declares a `LibraryItem` (for the Xcode library); in the app it always means ours.
typealias LibraryItem = UnboundCore::LibraryItem

/// Everything the console screens show, and the one place that turns commands into work.
@Observable
final class ConsoleModel {
    private(set) var items: [LibraryItem] = []
    private(set) var navigator = ConsoleNavigator()
    private(set) var steam: SteamWindowsInstall?
    private(set) var installStep: SteamInstallStep?
    private(set) var installFailed = false
    /// On the failed-install screen: true when "Reintentar" has focus, false for "Volver".
    private(set) var installRetryFocused = true
    /// A one-line notice over the console, such as Steam finishing a download before quitting.
    var notice: String?
    var errorText: String?
    private(set) var tracker = PlayTracker()

    let input = InputController()

    @ObservationIgnored let paths = AppPaths.standard
    @ObservationIgnored private let runner = SystemProcessRunner()
    @ObservationIgnored private var wine: WineInstallation?
    @ObservationIgnored private var watchTask: Task<Void, Never>?
    @ObservationIgnored private var playTask: Task<Void, Never>?
    @ObservationIgnored private let log = Logger(subsystem: "io.github.unbound", category: "play")
    /// The game to start once the player agrees to close Steam mid-download.
    @ObservationIgnored private var pendingRestart: String?
    /// Set when the player confirmed closing Steam despite a download, so it isn't asked again.
    @ObservationIgnored private var closeConfirmed = false
    @ObservationIgnored private lazy var artworkResolver = makeArtworkResolver()
    /// Set while Unbound waits to quit; a game ending then doesn't bring the console back.
    @ObservationIgnored var isQuitting = false

    init() {
        input.onAction = { [weak self] action in self?.handle(action) }
    }

    // MARK: - Lookups

    func item(_ id: String) -> LibraryItem? {
        items.first { $0.id == id }
    }

    var focusedItem: LibraryItem? {
        navigator.focusedItemID.flatMap(item)
    }

    func artwork(_ kind: ArtworkKind, for item: LibraryItem) async -> URL? {
        await artworkResolver.resolve(kind, appID: item.appID)
    }

    // MARK: - Lifecycle

    /// Finds Steam, reads the library and keeps it fresh while Steam changes its files.
    func start() async {
        let installer = RuntimeInstaller(paths: paths, downloader: URLSessionDownloader(), runner: runner)
        wine = await installer.installedRoot(Runtimes.wine).map(WineInstallation.init(root:))
        await locateSteam()
        reloadLibrary()
        watchLibrary()
    }

    private func locateSteam() async {
        var bottles: [Bottle] = []
        if let wine {
            bottles = (try? await BottleManager(paths: paths, wine: wine, runner: runner).list()) ?? []
        }
        steam = SteamWindowsInstall.locate(in: bottles, paths: paths)
        artworkResolver = makeArtworkResolver()
    }

    func reloadLibrary() {
        guard let steam else {
            items = []
            navigator.update(rail: [.steam], grid: [], antiCheat: [], steamInstalled: false)
            return
        }
        let reader = SteamLibraryReader(install: steam)
        let apps = reader.installedGames()
        let owner = apps.lazy.compactMap(\.ownerSteamID64).first
        let playtimes = reader.playtimes(owner: owner)
        items = Library.compose(
            apps: apps,
            playtime: { playtimes[$0.appID] },
            steamWroteAt: reader.localConfigModified(owner: owner),
            state: LibraryStateStore(paths: paths).load()
        )
        navigator.update(
            rail: Library.homeRail(items).map { .game($0.id) } + [.steam],
            grid: Library.grid(items).map(\.id),
            antiCheat: Set(items.filter(\.hasAntiCheat).map(\.id)),
            steamInstalled: true
        )
    }

    private func watchLibrary() {
        watchTask?.cancel()
        guard let steam else { return }
        // Only manifests and the library list change the library; a game's logs or a download's chunks don't.
        let watcher = DirectoryWatcher(directories: SteamLibraryReader(install: steam).steamappsFolders(),
                                       relevant: SteamLibraryReader.isLibraryFile)
        watchTask = Task { [weak self] in
            for await _ in watcher.changes() {
                self?.reloadLibrary()
            }
        }
    }

    // MARK: - Input

    var isInstallingSteam: Bool { installStep != nil || installFailed }

    func handle(_ action: ConsoleAction) {
        if isInstallingSteam {
            handleInstallScreen(action)
            return
        }
        let confirmingDownloadClose = navigator.dialog?.kind == .closeSteamWhileDownloading
        let command = navigator.handle(action)
        if command == .closeSteam, confirmingDownloadClose { closeConfirmed = true }
        if navigator.dialog == nil, command != .closeSteam { pendingRestart = nil }
        guard let command else { return }
        Task { await perform(command) }
    }

    func focusDialog(_ index: Int) {
        navigator.focusDialog(index)
    }

    func select(_ section: ConsoleSection) {
        navigator.select(section)
    }

    func focusHome(_ target: HomeFocus) {
        navigator.focusHome(target)
    }

    func focusPage(_ target: PageFocus) {
        navigator.focusPage(target)
    }

    func focusGrid(_ index: Int) {
        navigator.focusGrid(index)
    }

    func setGridColumns(_ columns: Int) {
        navigator.setGridColumns(columns)
    }

    func perform(_ command: ConsoleCommand) async {
        do {
            switch command {
            case .play(let id):
                try await play(id, checkSteam: true)
            case .forcePlay(let id):
                try await play(id, checkSteam: false)
            case .restartSteamAndPlay(let id):
                if let steam, SteamLibraryReader(install: steam).isDownloading() {
                    pendingRestart = id
                    navigator.present(.closeSteamWhileDownloading)
                    return
                }
                try await steamController?.close()
                try await play(id, checkSteam: false)
            case .dismissOpening:
                tracker.dismissPanel()
            case .toggleFavorite(let id):
                let store = LibraryStateStore(paths: paths)
                var state = store.load()
                state.toggleFavorite(id)
                try store.save(state)
                reloadLibrary()
            case .revealFiles(let id):
                guard let item = item(id) else { return }
                NSWorkspace.shared.activateFileViewerSelecting([item.installDir])
            case .uninstall(let id):
                guard let item = item(id) else { return }
                try await steamController?.uninstall(appID: item.appID)
            case .openSteam:
                try await steamController?.open()
            case .closeSteam:
                let confirmed = closeConfirmed
                closeConfirmed = false
                if !confirmed, steamIsDownloading {
                    navigator.present(.closeSteamWhileDownloading)
                    return
                }
                try await closeSteam()
                if let id = pendingRestart {
                    pendingRestart = nil
                    try await play(id, checkSteam: false)
                }
            case .quit:
                NSApp.terminate(nil)
            case .installSteam:
                await installSteam()
            }
        } catch {
            errorText = error.localizedDescription
        }
    }

    // MARK: - Playing

    /// Shows "Opening…" before the first `await`, so a second press already lands on the panel,
    /// then asks Steam to start the game and watches for it.
    private func play(_ id: String, checkSteam: Bool) async throws {
        guard let item = item(id), let steam, let controller = steamController else { return }
        if checkSteam, PlayWatch.steamEnvironment(prefix: steam.prefix) == .foreign {
            navigator.present(.foreignSteam(itemID: id))
            return
        }
        // One launch at a time: a second Play while one is watched would send Steam another
        // -applaunch and race the first watch.
        guard tracker.start(itemID: id, at: .now) else { return }
        navigator.present(.opening(itemID: id))
        watchPlay(item, prefix: steam.prefix)
        try await controller.play(appID: item.appID)
    }

    /// One task for the whole play: every 2 s while opening, every 5 s while playing.
    /// The task owns its activity, which keeps App Nap from stretching the checks while Unbound
    /// is hidden behind the game. A cancelled task stops before touching the tracker.
    private func watchPlay(_ item: LibraryItem, prefix: URL) {
        playTask?.cancel()
        let dirName = item.installDir.lastPathComponent
        playTask = Task {
            let activity = ProcessInfo.processInfo.beginActivity(
                options: .userInitiatedAllowingIdleSystemSleep, reason: "Watching a game Unbound started")
            defer { ProcessInfo.processInfo.endActivity(activity) }
            while true {
                let interval: Duration
                switch tracker.phase {
                case .opening: interval = .seconds(2)
                case .playing: interval = .seconds(5)
                case .idle, .failed: return
                }
                do { try await Task.sleep(for: interval) } catch { return }
                let running = await PlayWatch.isRunning(installDirName: dirName, prefix: prefix)
                guard !Task.isCancelled else { return }
                if let event = tracker.observe(gameRunning: running, at: .now) {
                    react(to: event)
                }
            }
        }
    }

    private func react(to event: PlayEvent) {
        log.notice("play event: \(String(describing: event), privacy: .public)")
        switch event {
        case .started:
            navigator.dismissDialog()
            NSApp.hide(nil)
        case .ended(let session):
            let store = LibraryStateStore(paths: paths)
            var state = store.load()
            state.record(session)
            try? store.save(state)
            reloadLibrary()
            navigator.focus(itemID: session.itemID)
            guard !isQuitting else { return }
            NSApp.unhide(nil)
            // Activation is cooperative since macOS 14: ask on behalf of whatever is in front now
            // (the game just quit), so Unbound gets the controller again without a click.
            if let front = NSWorkspace.shared.frontmostApplication, front != .current {
                NSRunningApplication.current.activate(from: front, options: [.activateAllWindows])
            } else {
                NSApp.activate()
            }
            log.notice("back: hidden=\(NSApp.isHidden, privacy: .public) active=\(NSApp.isActive, privacy: .public)")
            // Steam writes its playtime and manifest a few seconds after the game exits.
            Task {
                try? await Task.sleep(for: .seconds(5))
                reloadLibrary()
            }
        case .timedOut(let id):
            navigator.present(.openFailed(itemID: id))
        }
    }

    // MARK: - Steam

    var steamIsDownloading: Bool {
        steam.map { SteamLibraryReader(install: $0).isDownloading() } ?? false
    }

    /// Whether Steam is running in its bottle, with or without Unbound's settings.
    var steamIsRunning: Bool {
        guard let steam else { return false }
        return PlayWatch.steamEnvironment(prefix: steam.prefix) != .notRunning
    }

    /// Closes Steam and everything else in its bottle.
    func closeSteam() async throws {
        try await steamController?.close()
    }

    /// Whether any library game is running in Steam's bottle, however it was started.
    func gameIsRunning() async -> Bool {
        guard let steam else { return false }
        if case .playing = tracker.phase { return true }
        return await PlayWatch.anyRunning(installDirNames: items.map(\.installDir.lastPathComponent), prefix: steam.prefix)
    }

    func quitPlan(systemShuttingDown: Bool) async -> QuitPlan {
        let gameRunning = await gameIsRunning()
        return QuitPlan(steamRunning: steamIsRunning, downloading: steamIsDownloading,
                        gameRunning: gameRunning, systemShuttingDown: systemShuttingDown)
    }

    // MARK: - Installing Steam

    func installSteam() async {
        guard steam == nil, installStep == nil else { return }
        installFailed = false
        installStep = .preparing(0)
        let runtimes = RuntimeInstaller(paths: paths, downloader: URLSessionDownloader(), runner: runner)
        let installer = SteamInstaller(paths: paths, downloader: URLSessionDownloader(), runner: runner,
                                       prepareRuntimes: SteamInstaller.runtimes(runtimes))
        do {
            let install = try await installer.install { [weak self] step in
                Task { @MainActor in
                    guard let self, self.installStep != nil else { return }
                    self.installStep = step
                }
            }
            installStep = nil
            wine = await runtimes.installedRoot(Runtimes.wine).map(WineInstallation.init(root:))
            steam = install
            artworkResolver = makeArtworkResolver()
            reloadLibrary()
            watchLibrary()
            try await steamController?.open()
        } catch {
            log.error("Steam install failed: \(String(describing: error), privacy: .public)")
            installStep = nil
            installFailed = true
            installRetryFocused = true
        }
    }

    /// Quitting mid-install: stop the installer's Wine and remove the half-made bottle,
    /// so nothing keeps running and the next launch starts clean.
    func abandonSteamInstall() async {
        let runtimes = RuntimeInstaller(paths: paths, downloader: URLSessionDownloader(), runner: runner)
        guard let root = await runtimes.installedRoot(Runtimes.wine) else { return }
        let bottles = BottleManager(paths: paths, wine: WineInstallation(root: root), runner: runner)
        let list = (try? await bottles.list()) ?? []
        for bottle in SteamWindowsInstall.unfinished(in: list, paths: paths) {
            log.notice("removing unfinished Steam bottle \(bottle.id, privacy: .public)")
            try? await bottles.delete(id: bottle.id)
        }
    }

    func chooseInstallOption(retry: Bool) {
        installFailed = false
        if retry { Task { await installSteam() } }
    }

    private func handleInstallScreen(_ action: ConsoleAction) {
        guard installFailed else { return }  // nothing to choose while it runs
        switch action {
        case .left, .up: installRetryFocused = true
        case .right, .down: installRetryFocused = false
        case .back: chooseInstallOption(retry: false)
        case .confirm: chooseInstallOption(retry: installRetryFocused)
        default: break
        }
    }

    // MARK: - Collaborators

    private var steamController: SteamController? {
        guard let steam, let wine else { return nil }
        return SteamController(
            install: steam,
            launcher: Launcher(paths: paths, wine: wine, runner: runner),
            bottles: BottleManager(paths: paths, wine: wine, runner: runner),
            runner: runner
        )
    }

    private func makeArtworkResolver() -> ArtworkResolver {
        ArtworkResolver(steamRoot: steam?.root, cacheDir: paths.artwork, fetcher: URLSessionArtworkFetcher())
    }
}
