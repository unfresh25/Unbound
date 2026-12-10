import AppKit
import Foundation
import Observation
import UnboundCore

/// SwiftUI also declares a `LibraryItem` (for the Xcode library); in the app it always means ours.
typealias LibraryItem = UnboundCore::LibraryItem

/// Everything the console screens show, and the one place that turns commands into work.
@Observable
final class ConsoleModel {
    private(set) var items: [LibraryItem] = []
    private(set) var navigator = ConsoleNavigator()
    private(set) var steam: SteamWindowsInstall?
    var installStep: SteamInstallStep?
    var errorText: String?
    var tracker = PlayTracker()

    let input = InputController()

    @ObservationIgnored let paths = AppPaths.standard
    @ObservationIgnored private let runner = SystemProcessRunner()
    @ObservationIgnored private var wine: WineInstallation?
    @ObservationIgnored private var watchTask: Task<Void, Never>?
    @ObservationIgnored private lazy var artworkResolver = makeArtworkResolver()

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
        items = Library.compose(
            apps: apps,
            playtime: { reader.playtimeMinutes(appID: $0.appID, owner: $0.ownerSteamID64) },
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
        let watcher = DirectoryWatcher(directories: SteamLibraryReader(install: steam).steamappsFolders())
        watchTask = Task { [weak self] in
            for await _ in watcher.changes() {
                self?.reloadLibrary()
            }
        }
    }

    // MARK: - Input

    func handle(_ action: ConsoleAction) {
        guard let command = navigator.handle(action) else { return }
        Task { await perform(command) }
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
            case .play(let id), .forcePlay(let id):
                guard let item = item(id) else { return }
                try await steamController?.play(appID: item.appID)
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
                try await steamController?.close()
            case .quit:
                NSApp.terminate(nil)
            case .installSteam, .restartSteamAndPlay, .dismissOpening:
                // Installing Steam, stepping aside while a game runs and the Opening panel
                // arrive with the play flow and the Steam installer.
                break
            }
        } catch {
            errorText = error.localizedDescription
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
