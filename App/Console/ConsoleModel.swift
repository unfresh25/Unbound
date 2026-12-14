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
    /// Games whose cover is the owner's own image, which carries the name already.
    private(set) var ownCovers: Set<String> = []
    private(set) var navigator = ConsoleNavigator()
    /// False until the first look for Steam and its games ends, so Home doesn't say "no games" while it looks.
    private(set) var libraryLoaded = false
    private(set) var steam: SteamWindowsInstall?
    /// The native Mac Steam, when it is installed.
    private(set) var macSteam: SteamMacInstall?
    private(set) var installStep: SteamInstallStep?
    private(set) var installFailed = false
    /// On the failed-install screen: true when "Reintentar" has focus, false for "Volver".
    private(set) var installRetryFocused = true
    /// A one-line notice over the console, such as Steam finishing a download before quitting.
    var notice: String?
    var errorText: String?
    private(set) var tracker = PlayTracker()
    /// Genres and trailer per app id: the saved copies first, then what the store sends.
    private(set) var storeInfo: [Int: StoreInfo] = [:]
    /// The open page's achievements; nil while unknown or when the game shows none.
    private(set) var pageAchievements: [Achievement]?
    /// Home's idle trailer: set while it plays (even before its first frame shows), nil otherwise.
    private(set) var trailerURL: URL?
    /// The screen over the console while a Windows game installs; nil otherwise.
    private(set) var gameInstall: GameInstallScreen?
    /// Set once Cancelar was pressed, while the installer is being stopped.
    private(set) var gameInstallCancelling = false

    let input = InputController()
    /// The first-launch setup and the D3DMetal guide.
    let setup: SetupModel
    /// Newer versions of Unbound itself.
    let updater = AppUpdater()

    @ObservationIgnored let paths: AppPaths
    @ObservationIgnored private let runner: SystemProcessRunner
    @ObservationIgnored private lazy var runtimes = RuntimeInstaller(paths: paths, downloader: URLSessionDownloader(), runner: runner)
    /// Downloads a newer Wine while the console runs on the one already here.
    @ObservationIgnored private var wineUpdate: Task<Void, Never>?
    @ObservationIgnored private var wine: WineInstallation?
    @ObservationIgnored private var watchTask: Task<Void, Never>?
    @ObservationIgnored private var playTask: Task<Void, Never>?
    @ObservationIgnored private let log = Logger(subsystem: "io.github.unbound", category: "play")
    /// The game to start once the player agrees to close Steam mid-download.
    @ObservationIgnored private var pendingRestart: String?
    /// Set when the player confirmed closing Steam despite a download, so it isn't asked again.
    @ObservationIgnored private var closeConfirmed = false
    @ObservationIgnored private lazy var artworkResolver = makeArtworkResolver()
    @ObservationIgnored private let storeLanguage = StoreLanguage.steam(for: .current)
    @ObservationIgnored private lazy var storeCache = StoreInfoCache(dir: paths.storeInfo)
    @ObservationIgnored private lazy var storeService = StoreInfoService(
        cache: storeCache, fetcher: URLSessionArtworkFetcher(), language: storeLanguage)
    @ObservationIgnored private lazy var achievementIcons = AchievementIcons(
        cacheDir: paths.achievementIcons, fetcher: URLSessionArtworkFetcher())
    /// The one store refresh in flight.
    @ObservationIgnored private var storeTask: Task<Void, Never>?
    /// Games already asked for since launch: one that failed waits for the next launch.
    @ObservationIgnored private var storeRequested: Set<Int> = []
    /// Trailers that failed to play this session; they count as no trailer.
    @ObservationIgnored private var failedTrailers: Set<URL> = []
    @ObservationIgnored private var achievementsTask: Task<Void, Never>?
    /// The page whose achievements `pageAchievements` holds (or is reading).
    @ObservationIgnored private var achievementsItemID: String?
    /// The Steam account that owns each Steam's installed games, for playtime and achievements.
    @ObservationIgnored private var owners: [SteamStore: UInt64] = [:]
    /// Games installed in both Steams, as shown now.
    @ObservationIgnored private var withOtherCopy: Set<String> = []
    /// Size on disk of each Mac app, by item id: nobody else says it, so Unbound adds it up.
    @ObservationIgnored private var appSizes: [String: Int64] = [:]
    /// Mac apps whose size was added up since they were last played.
    @ObservationIgnored private var measuredApps: Set<String> = []
    /// The install in flight; it removes its bottle when cancelled.
    @ObservationIgnored private var gameInstallTask: Task<Void, Never>?
    /// Windows games whose Steam art is being looked up.
    @ObservationIgnored private var artSearches: Set<String> = []
    /// Set while Unbound waits to quit; a game ending then doesn't bring the console back.
    @ObservationIgnored var isQuitting = false
    @ObservationIgnored private var idle = IdleTimer(now: .now)
    /// Ticks the idle timer once a second, only while Unbound is the active app.
    @ObservationIgnored private var idleTask: Task<Void, Never>?
    /// The game the idle count is for; a new one starts the count again.
    @ObservationIgnored private var idleItemID: String?
    @ObservationIgnored private var appObservers: [NSObjectProtocol] = []
    /// While the display sleeps the app can stay active; nothing should play then.
    @ObservationIgnored private var screensAsleep = false

    init() {
        paths = .standard
        runner = SystemProcessRunner()
        setup = SetupModel(paths: paths, runner: runner)
        setup.console = self
        updater.console = self
        input.onAction = { [weak self] action in self?.handle(action) }
        input.onAnyInput = { [weak self] in self?.noteInput() }
        let center = NotificationCenter.default
        appObservers.append(center.addObserver(forName: NSApplication.didResignActiveNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.stopIdleClock() }
        })
        appObservers.append(center.addObserver(forName: NSApplication.didBecomeActiveNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.startIdleClock() }
        })
        let workspace = NSWorkspace.shared.notificationCenter
        appObservers.append(workspace.addObserver(forName: NSWorkspace.screensDidSleepNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.screensAsleep = true
                self?.stopIdleClock()
            }
        })
        appObservers.append(workspace.addObserver(forName: NSWorkspace.screensDidWakeNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.screensAsleep = false
                if NSApp.isActive { self?.startIdleClock() }
            }
        })
    }

    // MARK: - Lookups

    func item(_ id: String) -> LibraryItem? {
        items.first { $0.id == id }
    }

    var focusedItem: LibraryItem? {
        navigator.focusedItemID.flatMap(item)
    }

    func artwork(_ kind: ArtworkKind, for item: LibraryItem) async -> URL? {
        switch item.origin {
        case .steam(let appID, _): await artworkResolver.resolve(kind, appID: appID)
        case .macApp(let bundleID): await artworkResolver.resolve(kind, bundleID: bundleID)
        case .windows(_, _, let artAppID?): await artworkResolver.resolve(kind, appID: artAppID)
        case .windows: artworkResolver.own(kind, key: item.artKey)
        }
    }

    /// The colour icon once unlocked, the grey one while pending; none for a hidden pending one.
    func achievementIcon(_ achievement: Achievement, for item: LibraryItem) async -> URL? {
        guard let appID = item.appID, !achievement.hidden || achievement.isUnlocked else { return nil }
        let file = achievement.isUnlocked ? achievement.icon : achievement.iconGray
        return await achievementIcons.resolve(appID: appID, file: file)
    }

    /// Unlocked of total for the open page; nil when its achievements are unknown or there are none.
    var progress: AchievementProgress? {
        guard let pageAchievements, !pageAchievements.isEmpty else { return nil }
        return AchievementProgress(pageAchievements)
    }

    // MARK: - Lifecycle

    /// Finds Steam, reads the library and keeps it fresh while Steam changes its files.
    func start() async {
        wine = await installedWine()
        await removeUnfinishedInstalls()
        await locateSteam()
        reloadLibrary(refreshingStore: true)
        setup.startIfNeeded(hasSteam: steam != nil, hasGames: items.contains(where: \.isWindowsGame))
        updateWine()
        watchLibrary()
        if NSApp.isActive, idleTask == nil { startIdleClock() }
    }

    /// The installed Wine, with its D3DMetal copy when the owner added D3DMetal. If that copy can't
    /// be made (a full disk), games still run on DXVK.
    private func installedWine() async -> WineInstallation? {
        guard let root = await wineRoot() else { return nil }
        let plain = WineInstallation(root: root)
        do {
            return try await Self.prepare(plain, with: D3DMetal(paths: paths))
        } catch {
            log.error("D3DMetal copy of Wine failed: \(String(describing: error), privacy: .public)")
            return plain
        }
    }

    /// The Wine this Unbound asks for. An earlier one stands in until it's downloaded, and while
    /// something still runs on it: two versions mustn't share a bottle.
    private func wineRoot() async -> URL? {
        let pinned = await runtimes.installedRoot(Runtimes.wine)
        let processes = await Self.processes()
        if let earlier = await runtimes.earlierRoot(than: Runtimes.wine),
           pinned == nil || GameDetector.isInUse(runtime: earlier.deletingLastPathComponent(), in: processes) {
            return earlier
        }
        await runtimes.removeEarlierVersions(than: Runtimes.wine) { GameDetector.isInUse(runtime: $0, in: processes) }
        return pinned
    }

    @concurrent
    private nonisolated static func processes() async -> [ProcessSnapshot] {
        SystemProcessLister().snapshot()
    }

    /// After an update of Unbound that brings a newer Wine, downloads it behind the console. Games
    /// use it from the next launch.
    private func updateWine() {
        guard wine != nil, wineUpdate == nil else { return }
        wineUpdate = Task {
            guard await runtimes.installedRoot(Runtimes.wine) == nil else { return }
            do {
                _ = try await runtimes.install(Runtimes.wine) { _ in }
                flash(String(localized: "Hay un Wine nuevo. Se usará la próxima vez que abras Unbound."))
            } catch {
                guard !Task.isCancelled else { return }
                log.error("Wine update failed: \(String(describing: error), privacy: .public)")
            }
        }
    }

    /// Wine and DXVK, for an install that needs them now: the download behind the console steps
    /// aside, because both would write the same file.
    private var prepareRuntimes: SteamInstaller.PrepareRuntimes {
        let runtimes = runtimes, update = wineUpdate
        return { progress in
            update?.cancel()
            await update?.value
            return try await SteamInstaller.runtimes(runtimes)(progress)
        }
    }

    /// For the first-launch setup. False when it failed.
    func installRuntimes(progress: @escaping @Sendable (Double) -> Void) async -> Bool {
        do {
            _ = try await prepareRuntimes(progress)
            wine = await installedWine()
            return true
        } catch {
            log.error("runtimes install failed: \(String(describing: error), privacy: .public)")
            return false
        }
    }

    /// The owner just added D3DMetal: games use it from now on.
    func d3dMetalAdded() async {
        wine = await installedWine()
        updateNavigator()
    }

    @concurrent
    private nonisolated static func prepare(_ wine: WineInstallation, with d3dMetal: D3DMetal) async throws -> WineInstallation {
        try d3dMetal.prepare(wine)
    }

    private func locateSteam() async {
        var bottles: [Bottle] = []
        if let wine {
            bottles = (try? await BottleManager(paths: paths, wine: wine, runner: runner).list()) ?? []
        }
        steam = SteamWindowsInstall.locate(in: bottles, paths: paths)
        macSteam = MacSteam.locate()
        artworkResolver = makeArtworkResolver()
    }

    func reloadLibrary() {
        reloadLibrary(refreshingStore: false)
    }

    /// Reads the installed games and their saved store copies. The store is asked on start, and
    /// afterwards only for a game with no saved copy that wasn't asked for yet (a new install).
    private func reloadLibrary(refreshingStore: Bool) {
        macSteam = MacSteam.locate()
        owners = [:]
        let state = LibraryStateStore(paths: paths).load()
        let windows = reader(for: .windows).map { compose($0, store: .windows, state: state) } ?? []
        let mac = reader(for: .mac).map { compose($0, store: .mac, state: state) } ?? []
        let merged = Library.merge(windows: windows, mac: mac, preferWindows: state.preferWindows)
        let apps = Library.compose(macApps: MacAppGames.scanner.games(), sizes: appSizes, state: state)
        let installed = WindowsGameStore(paths: paths).all()
        let windowsGames = Library.compose(windowsGames: installed, paths: paths, sizes: appSizes, state: state)
        items = merged.items + apps + windowsGames
        findArt(for: installed.filter { !$0.game.artSearched })
        withOtherCopy = merged.withOtherCopy
        ownCovers = Set(items.filter { artworkResolver.own(.capsule, key: $0.artKey) != nil }.map(\.id))
        let appIDs = items.compactMap(\.storeAppID)
        storeInfo = storeService.cached(appIDs)
        updateNavigator()

        let unsaved = appIDs.filter { storeCache.load(appID: $0, language: storeLanguage) == nil }
        if refreshingStore || !Set(unsaved).isSubset(of: storeRequested) {
            refreshStore(appIDs)
        }
    }

    /// The reader of one Steam, when that Steam is installed.
    private func reader(for store: SteamStore) -> SteamLibraryReader? {
        switch store {
        case .windows: steam.map { SteamLibraryReader(install: $0) }
        case .mac: macSteam.map { SteamLibraryReader(mac: $0) }
        }
    }

    /// One Steam's games, with its owner's playtime; remembers that owner for achievements.
    private func compose(_ reader: SteamLibraryReader, store: SteamStore, state: LibraryState) -> [LibraryItem] {
        let apps = reader.installedGames()
        let owner = apps.lazy.compactMap(\.ownerSteamID64).first
        owners[store] = owner
        let playtimes = reader.playtimes(owner: owner)
        return Library.compose(apps: apps, playtime: { playtimes[$0.appID] },
                               steamWroteAt: reader.localConfigModified(owner: owner), state: state, store: store)
    }

    private func updateNavigator() {
        libraryLoaded = true
        navigator.offersDirectX12 = !D3DMetal(paths: paths).isInstalled
        navigator.update(
            tabs: Library.homeTabs(items, genres: storeInfo.mapValues(\.genres)),
            library: Library.grid(items).map(\.id),
            antiCheat: Set(items.filter(\.hasAntiCheat).map(\.id)),
            steamInstalled: steam != nil,
            macSteamInstalled: macSteam != nil,
            macGames: Set(items.filter { $0.store == .mac }.map(\.id)),
            withOtherCopy: withOtherCopy,
            macApps: Set(items.filter(\.isMacApp).map(\.id)),
            windowsGames: Set(items.filter(\.isWindowsGame).map(\.id))
        )
        syncPageAchievements()
    }

    /// One refresh at a time: a new one replaces the one in flight.
    private func refreshStore(_ appIDs: [Int]) {
        storeTask?.cancel()
        storeRequested.formUnion(appIDs)
        let service = storeService
        storeTask = Task {
            await service.refresh(appIDs) { [weak self] appID, info in
                await self?.applyStoreInfo(info, appID: appID)
            }
        }
    }

    private func applyStoreInfo(_ info: StoreInfo?, appID: Int) {
        guard items.contains(where: { $0.storeAppID == appID }) else { return }
        storeInfo[appID] = info
        updateNavigator()
    }

    private func watchLibrary() {
        watchTask?.cancel()
        let apps = MacAppGames.scanner
        let folders = SteamStore.allCases.compactMap(reader(for:)).flatMap { $0.steamappsFolders() } + apps.folders
        // Only manifests, the library list and apps coming or going change the library; a game's
        // logs or a download's chunks don't.
        let watcher = DirectoryWatcher(directories: folders) { path in
            SteamLibraryReader.isLibraryFile(path) || apps.isAppChange(path)
        }
        watchTask = Task { [weak self] in
            for await _ in watcher.changes() {
                self?.reloadLibrary()
            }
        }
    }

    // MARK: - Input

    var isInstallingSteam: Bool { installStep != nil || installFailed }

    /// Every input stops the trailer before doing what it does.
    func handle(_ action: ConsoleAction) {
        noteInput()
        if isInstallingSteam {
            handleInstallScreen(action)
            return
        }
        if gameInstall != nil {
            handleGameInstallScreen(action)
            return
        }
        if setup.isShowing {
            setup.handle(action)
            return
        }
        let confirmingDownloadClose = navigator.dialog?.kind == .closeSteamWhileDownloading
        let command = navigator.handle(action)
        syncPageAchievements()
        if command == .closeSteam, confirmingDownloadClose { closeConfirmed = true }
        if navigator.dialog == nil, command != .closeSteam { pendingRestart = nil }
        guard let command else { return }
        Task { await perform(command) }
    }

    // MARK: - Clicks

    func chooseSetupOption(_ index: Int) {
        noteInput()
        setup.choose(index)
    }

    func focusDialog(_ index: Int) {
        noteInput()
        navigator.focusDialog(index)
        syncPageAchievements()
    }

    func selectTab(_ index: Int) {
        noteInput()
        navigator.selectTab(index)
        syncPageAchievements()
    }

    func focusRail(_ index: Int) {
        noteInput()
        navigator.focusRail(index)
        syncPageAchievements()
    }

    func focusLibrary(_ index: Int) {
        noteInput()
        navigator.focusLibrary(index)
        syncPageAchievements()
    }

    func focusStore(_ store: SteamStore = .windows) {
        noteInput()
        navigator.focusStore(store)
        syncPageAchievements()
    }

    func focusAddTile() {
        noteInput()
        navigator.focusAddTile()
        syncPageAchievements()
    }

    func focusPage(_ target: PageFocus) {
        noteInput()
        navigator.focusPage(target)
        syncPageAchievements()
    }

    func selectPageTab(_ tab: PageTab) {
        noteInput()
        navigator.selectPageTab(tab)
        syncPageAchievements()
    }

    func setLibraryColumns(_ columns: Int) {
        navigator.setLibraryColumns(columns)
    }

    // MARK: - Idle trailer

    /// Any pad, keyboard, click or mouse movement over the window: stops the trailer at once
    /// and starts the 30 s count again.
    func noteInput() {
        idle.noteInput(at: .now)
        if trailerURL != nil { trailerURL = nil }
    }

    /// The trailer finished or couldn't play; the art comes back and the count starts again.
    /// One that failed is not tried again until the app restarts.
    func trailerEnded(_ url: URL, failed: Bool) {
        guard trailerURL == url else { return }
        if failed { failedTrailers.insert(url) }
        idle.trailerEnded(at: .now)
        trailerURL = nil
    }

    /// Only while Unbound is active and the display is awake.
    private func startIdleClock() {
        guard !screensAsleep else { return }
        idleTask?.cancel()
        idle.noteInput(at: .now)
        idleTask = Task { [weak self] in
            while true {
                do { try await Task.sleep(for: .seconds(1)) } catch { return }
                self?.tickIdle()
            }
        }
    }

    /// In the background or with the display asleep nothing ticks, and the trailer is let go.
    private func stopIdleClock() {
        idleTask?.cancel()
        idleTask = nil
        noteInput()
    }

    private func tickIdle() {
        let now = Date.now
        if navigator.focusedItemID != idleItemID {
            idleItemID = navigator.focusedItemID
            idle.noteInput(at: now)
        }
        let trailer = idleTrailer
        if idle.tick(at: now, eligible: trailer != nil) {
            trailerURL = trailer
        } else if trailerURL != nil, !idle.isPlaying || trailerURL != trailer {
            noteInput()
        }
    }

    /// The focused game's trailer when Home may play it: on view with no page or panel, Unbound
    /// in front and no game opening or running. Nil otherwise, or when the game has none.
    private var idleTrailer: URL? {
        guard navigator.screen == .home, navigator.page == nil, navigator.dialog == nil,
              let item = focusedItem, NSApp.isActive, !tracker.isWatching,
              !isInstallingSteam, gameInstall == nil, !setup.isShowing, !isQuitting else { return nil }
        guard let trailer = item.storeAppID.flatMap({ storeInfo[$0] })?.trailer, !failedTrailers.contains(trailer) else { return nil }
        return trailer
    }

    // MARK: - Achievements

    /// Reads the achievements when the open page changes game; closing the page forgets them.
    private func syncPageAchievements() {
        let id = navigator.page?.itemID
        guard id != achievementsItemID else { return }
        achievementsItemID = id
        achievementsTask?.cancel()
        pageAchievements = nil
        if let id {
            readAchievements(itemID: id)
            measureApp(itemID: id)
        }
    }

    /// Adds up the size of a game nobody else measures (a Mac app, a Windows game Unbound installed)
    /// when its page opens, once until it is played again.
    private func measureApp(itemID: String) {
        guard let item = item(itemID), item.isMacApp || item.isWindowsGame, measuredApps.insert(itemID).inserted else { return }
        Task {
            let size = await MacAppGames.size(of: item.installDir)
            appSizes[itemID] = size
            if let i = items.firstIndex(where: { $0.id == itemID }) { items[i].sizeOnDisk = size }
        }
    }

    /// Off the main thread; the result only lands if that game's page is still open.
    /// `keepingOnFailure`: an unreadable result leaves the list the page already has (Steam may
    /// still be writing the file); with `retry` it asks once more 5 s later.
    private func readAchievements(itemID: String, keepingOnFailure: Bool = false, retry: Bool = false) {
        guard let item = item(itemID), let appID = item.appID, let store = item.store,
              let reader = reader(for: store) else { return }
        let owner = owners[store]
        let languages = storeLanguage == "spanish" ? ["spanish", "latam"] : ["english"]
        achievementsTask?.cancel()
        achievementsTask = Task {
            let list = await Self.achievements(in: reader, appID: appID, owner: owner, languages: languages)
            guard !Task.isCancelled, achievementsItemID == itemID else { return }
            if list == nil, keepingOnFailure, pageAchievements != nil {
                guard retry else { return }
                do { try await Task.sleep(for: .seconds(5)) } catch { return }
                guard !Task.isCancelled, achievementsItemID == itemID else { return }
                readAchievements(itemID: itemID, keepingOnFailure: true)
                return
            }
            pageAchievements = list
            navigator.setPageAchievements(itemID: itemID, unlocked: list?.map(\.isUnlocked))
        }
    }

    @concurrent
    private nonisolated static func achievements(in reader: SteamLibraryReader, appID: Int, owner: UInt64?,
                                                 languages: [String]) async -> [Achievement]? {
        reader.achievements(appID: appID, owner: owner, languages: languages)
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
                // A game installed in both Steams is one favorite, whichever copy shows.
                if let appID = item(id)?.appID {
                    state.toggleFavorite(id, aliases: LibraryItem.steamIDs(appID))
                } else {
                    state.toggleFavorite(id)
                }
                try store.save(state)
                reloadLibrary()
            case .revealFiles(let id):
                guard let item = item(id) else { return }
                NSWorkspace.shared.activateFileViewerSelecting([item.installDir])
            case .uninstall(let id):
                if case .windows(let bottleID, _, _) = item(id)?.origin {
                    return try await uninstallWindowsGame(id, bottleID: bottleID)
                }
                // A Mac app has no uninstall: Unbound doesn't delete apps.
                guard case .steam(let appID, let store) = item(id)?.origin else { return }
                if store == .mac {
                    MacSteam.uninstall(appID: appID)
                } else {
                    try await steamController?.uninstall(appID: appID)
                }
            case .toggleHidden(let id):
                let store = LibraryStateStore(paths: paths)
                var state = store.load()
                state.toggleHidden(id)
                try store.save(state)
                reloadLibrary()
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
            case .setUpD3DMetal:
                setup.showGuide()
            case .installUpdate:
                await updater.install()
            case .quit:
                NSApp.terminate(nil)
            case .installSteam:
                await installSteam()
            case .openMacSteam:
                MacSteam.open()
            case .closeMacSteam:
                MacSteam.quit()
            case .switchCopy(let id):
                try switchCopy(id)
            case .addGame:
                navigator.present(.addGame(await WindowsGames.installersInDownloads()))
            case .install(let url):
                startGameInstall(url)
            case .chooseInstallerFile:
                if let url = await WindowsGames.chooseInstaller() { startGameInstall(url) }
            }
        } catch {
            errorText = error.localizedDescription
        }
    }

    // MARK: - Playing

    /// Shows "Opening…" before the first `await`, so a second press already lands on the panel,
    /// then asks Steam to start the game and watches for it.
    private func play(_ id: String, checkSteam: Bool) async throws {
        guard let item = item(id) else { return }
        // A game that closed soon after opening may still be waited for: asking to play ends that.
        if let session = tracker.endIfUnseen() {
            playTask?.cancel()
            record(session)
            reloadLibrary()
        }
        if tracker.isWatching { return playWhileWatching(item) }
        if case .windows(let bottleID, _, _) = item.origin { return try await playWindowsGame(item, bottleID: bottleID) }
        guard case .steam(let appID, let store) = item.origin else { return try await playApp(item) }
        if store == .mac { return playOnMac(item, appID: appID) }
        guard let steam, let controller = steamController else { return }
        let d3dMetal = steam.bottle.backend.resolved(dxvkInstalled: steam.bottle.dxvkInstalled,
                                                     d3dMetalAvailable: wine?.d3dMetalRoot != nil) == .d3dMetal
        if checkSteam, PlayWatch.steamEnvironment(prefix: steam.prefix, d3dMetal: d3dMetal) == .foreign {
            navigator.present(.foreignSteam(itemID: id))
            return
        }
        // One launch at a time: a second Play while one is watched would send Steam another
        // -applaunch and race the first watch.
        guard tracker.start(itemID: id, at: .now) else { return }
        navigator.present(.opening(itemID: id))
        let dirName = item.installDir.lastPathComponent, prefix = steam.prefix
        watchPlay { await PlayWatch.isRunning(installDirName: dirName, prefix: prefix) }
        try await controller.play(appID: appID)
    }

    /// Mac Steam starts the game (opening itself first if needed); its own process says when it runs.
    private func playOnMac(_ item: LibraryItem, appID: Int) {
        guard macSteam != nil, tracker.start(itemID: item.id, at: .now) else { return }
        navigator.present(.opening(itemID: item.id))
        let dir = item.installDir
        watchPlay { await PlayWatch.isRunningNatively(installDir: dir) }
        MacSteam.play(appID: appID)
    }

    /// Opens a Mac app, or brings it forward if it was already open.
    private func playApp(_ item: LibraryItem) async throws {
        guard tracker.start(itemID: item.id, at: .now, mayRestart: true) else { return }
        navigator.present(.opening(itemID: item.id))
        let app = item.installDir
        watchPlay { await PlayWatch.isAppRunning(app) }
        if !MacAppGames.bringForward(folder: app) { try await MacAppGames.open(app) }
    }

    /// Starts a Windows game Unbound installed, from its folder in its own bottle.
    private func playWindowsGame(_ item: LibraryItem, bottleID: String) async throws {
        guard let wine, let installed = WindowsGameStore(paths: paths).all().first(where: { $0.bottleID == bottleID }) else { return }
        let bottle = try await BottleManager(paths: paths, wine: wine, runner: runner).bottle(id: bottleID)
        // Launchers that start the game and quit are given time to hand over.
        guard tracker.start(itemID: item.id, at: .now, mayRestart: true) else { return }
        navigator.present(.opening(itemID: item.id))
        let folder = installed.game.folder, prefix = paths.bottle(bottleID)
        watchPlay { await PlayWatch.isRunning(gameFolder: folder, prefix: prefix) }
        let exe = WindowsGameStore(paths: paths).driveC(bottleID).appending(path: installed.game.exe)
        _ = try Launcher(paths: paths, wine: wine, runner: runner).launch(exe, arguments: installed.game.arguments, in: bottle)
    }

    /// Play with another launch still watched. Only one is watched at a time, so instead of doing
    /// nothing it goes back to that game, or says which one is open.
    private func playWhileWatching(_ item: LibraryItem) {
        switch tracker.phase {
        case .playing(let id, _) where id == item.id:
            if item.isMac { _ = MacAppGames.bringForward(folder: item.installDir) }
            NSApp.hide(nil)
        case .playing(let id, _):
            flash(String(localized: "\(self.item(id)?.name ?? "") sigue abierto"))
        case .opening(let id, _):
            flash(String(localized: "\(self.item(id)?.name ?? "") se está abriendo"))
        case .idle, .failed:
            break
        }
    }

    /// A notice that goes away on its own.
    func flash(_ text: String) {
        guard !isQuitting else { return }
        notice = text
        Task {
            try? await Task.sleep(for: .seconds(3))
            if notice == text { notice = nil }
        }
    }

    /// Shows the game's other copy: the choice is saved, and the open page follows the game.
    private func switchCopy(_ id: String) throws {
        guard case .steam(let appID, let shown) = item(id)?.origin else { return }
        let store = LibraryStateStore(paths: paths)
        var state = store.load()
        state.togglePreferWindows(appID)
        try store.save(state)
        let other: SteamStore = shown == .mac ? .windows : .mac
        navigator.follow(itemID: id, to: LibraryItem.steamID(appID, store: other))
        reloadLibrary()
    }

    /// One task for the whole play: every 2 s while opening, every 5 s while playing.
    /// The task owns its activity, which keeps App Nap from stretching the checks while Unbound
    /// is hidden behind the game. A cancelled task stops before touching the tracker.
    private func watchPlay(isRunning: @escaping @Sendable () async -> Bool) {
        playTask?.cancel()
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
                let running = await isRunning()
                guard !Task.isCancelled else { return }
                if let event = tracker.observe(gameRunning: running, at: .now) {
                    react(to: event)
                }
            }
        }
    }

    private func record(_ session: PlaySession) {
        let store = LibraryStateStore(paths: paths)
        var state = store.load()
        state.record(session)
        try? store.save(state)
        measuredApps.remove(session.itemID)
    }

    private func react(to event: PlayEvent) {
        log.notice("play event: \(String(describing: event), privacy: .public)")
        switch event {
        case .started:
            navigator.dismissDialog()
            NSApp.hide(nil)
        case .ended(let session):
            record(session)
            reloadLibrary()
            navigator.focus(itemID: session.itemID)
            syncPageAchievements()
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
            // Steam writes its playtime, manifest and stats a few seconds after the game exits.
            Task {
                try? await Task.sleep(for: .seconds(5))
                reloadLibrary()
                guard navigator.page?.itemID == session.itemID else { return }
                measureApp(itemID: session.itemID)
                readAchievements(itemID: session.itemID, keepingOnFailure: true, retry: true)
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

    /// Whether a Windows game Unbound watches is running, or any game in Steam's bottle, however it was started.
    func gameIsRunning() async -> Bool {
        // A Mac game runs outside Wine: closing Windows Steam doesn't touch it.
        if case .playing(let id, _) = tracker.phase, item(id)?.isMac != true { return true }
        guard let steam else { return false }
        let windowsGames = items.filter { $0.store == .windows }
        return await PlayWatch.anyRunning(installDirNames: windowsGames.map(\.installDir.lastPathComponent), prefix: steam.prefix)
    }

    /// Whether Unbound is watching a Windows game it installed (opening or playing): it runs in its
    /// own bottle, so Steam's state says nothing about it.
    var watchedWindowsGameRunning: Bool {
        switch tracker.phase {
        case .opening(let id, _), .playing(let id, _): item(id)?.isWindowsGame == true
        case .idle, .failed: false
        }
    }

    func quitPlan(systemShuttingDown: Bool) async -> QuitPlan {
        let gameRunning = await gameIsRunning()
        return QuitPlan(steamRunning: steamIsRunning, downloading: steamIsDownloading, gameRunning: gameRunning,
                        watchedGameRunning: watchedWindowsGameRunning, systemShuttingDown: systemShuttingDown)
    }

    // MARK: - Updating Unbound

    /// The newer Unbound the menu offers; nil when there is none.
    var updateVersion: String? {
        get { navigator.updateVersion }
        set { navigator.updateVersion = newValue }
    }

    /// Asks whether to update now, unless something else has the screen.
    func offerUpdate(_ version: String) {
        guard !isInstallingSteam, gameInstall == nil, !setup.isShowing else {
            flash(String(localized: "Unbound \(version) está disponible. Actualízalo desde el menú."))
            return
        }
        navigator.present(.confirmUpdate(version: version))
    }

    /// Why Unbound can't close and reopen now; nil when it can.
    func updateBlocker() async -> String? {
        if isInstallingSteam || gameInstall != nil || setup.isShowing {
            return String(localized: "Termina la instalación antes de actualizar.")
        }
        if tracker.isWatching { return String(localized: "Cierra el juego antes de actualizar.") }
        return switch await quitPlan(systemShuttingDown: false) {
        case .waitForGame: String(localized: "Cierra el juego antes de actualizar.")
        case .waitForDownload: String(localized: "Steam está descargando. Actualiza cuando termine.")
        case .closeSteamThenQuit, .quitNow: nil
        }
    }

    // MARK: - Installing Steam

    func installSteam() async {
        guard steam == nil, installStep == nil else { return }
        installFailed = false
        installStep = .preparing(0)
        let installer = SteamInstaller(paths: paths, downloader: URLSessionDownloader(), runner: runner,
                                       prepareRuntimes: prepareRuntimes)
        do {
            let install = try await installer.install { [weak self] step in
                Task { @MainActor in
                    guard let self, self.installStep != nil else { return }
                    self.installStep = step
                }
            }
            installStep = nil
            wine = await installedWine()
            steam = install
            setup.steamInstalled()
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
        guard let root = await runtimes.installedRoot(Runtimes.wine) else { return }
        let bottles = BottleManager(paths: paths, wine: WineInstallation(root: root), runner: runner)
        let list = (try? await bottles.list()) ?? []
        for bottle in SteamWindowsInstall.unfinished(in: list, paths: paths) {
            log.notice("removing unfinished Steam bottle \(bottle.id, privacy: .public)")
            try? await bottles.delete(id: bottle.id)
        }
    }

    func chooseInstallOption(retry: Bool) {
        noteInput()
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

    // MARK: - Windows games

    /// Installs a Windows game from `url` behind the install screen. One at a time, and never
    /// while Steam installs.
    func startGameInstall(_ url: URL) {
        guard gameInstall == nil, !isInstallingSteam, !setup.isShowing, let file = InstallerScanner.file(at: url) else { return }
        navigator.dismissDialog()
        gameInstall = .working(name: file.name, step: .preparing(0))
        gameInstallCancelling = false
        let installer = gameInstaller
        gameInstallTask = Task {
            do {
                let outcome = try await installer.install(file) { step in
                    Task { @MainActor in self.showInstallStep(step) }
                }
                // The install may have brought Wine for the first time.
                if wine == nil { wine = await installedWine() }
                // A cancel that came while the installer was finishing: the game goes too.
                if gameInstallCancelling || Task.isCancelled {
                    if case .installed(let installed) = outcome { await installer.abandon(bottleID: installed.bottleID) }
                    if case .choose(let choice) = outcome { await installer.abandon(bottleID: choice.bottleID) }
                    gameInstall = nil
                    gameInstallCancelling = false
                    return
                }
                switch outcome {
                case .installed(let installed): finishGameInstall(installed)
                case .choose(let choice): gameInstall = .choosing(choice, focused: 0)
                }
            } catch is CancellationError {
                gameInstall = nil
            } catch {
                log.error("game install failed: \(String(describing: error), privacy: .public)")
                gameInstall = .failed(name: file.name, reason: error as? GameInstallError)
            }
            gameInstallCancelling = false
        }
    }

    private func showInstallStep(_ step: GameInstallStep) {
        guard case .working(let name, _) = gameInstall, !gameInstallCancelling else { return }
        gameInstall = .working(name: name, step: step)
    }

    /// The new game shows in the Library with the focus on it.
    private func finishGameInstall(_ installed: InstalledGame) {
        gameInstall = nil
        reloadLibrary()
        navigator.focus(itemID: LibraryItem.windowsGameID(installed.bottleID))
    }

    /// A click on a program or Cancelar of the install screen.
    func focusGameInstall(_ index: Int) {
        noteInput()
        gameInstall?.focus(index)
    }

    func handleGameInstallScreen(_ action: ConsoleAction) {
        guard var screen = gameInstall else { return }
        let command = screen.handle(action)
        gameInstall = screen
        switch command {
        case .cancel:
            Task { await cancelGameInstall() }
        case .choose(let exe):
            guard case .choosing(let choice, _) = screen else { return }
            do {
                finishGameInstall(try gameInstaller.finish(choice, exe: exe))
            } catch {
                gameInstall = .failed(name: choice.name, reason: nil)
            }
        case .close:
            gameInstall = nil
        case nil:
            break
        }
    }

    /// Stops the installer and removes what it left; also when Unbound quits mid-install.
    func cancelGameInstall() async {
        switch gameInstall {
        case .working:
            guard !gameInstallCancelling else { return }
            gameInstallCancelling = true
            gameInstallTask?.cancel()
            await gameInstallTask?.value
        case .choosing(let choice, _):
            gameInstall = nil
            await gameInstaller.abandon(bottleID: choice.bottleID)
        case .failed, nil:
            gameInstall = nil
        }
    }

    /// Accepts installers dropped on the console; false for anything else.
    func dropInstaller(_ urls: [URL]) -> Bool {
        guard let url = urls.first(where: { InstallerScanner.file(at: $0) != nil }), gameInstall == nil, !isInstallingSteam, !setup.isShowing else {
            return false
        }
        noteInput()
        startGameInstall(url)
        return true
    }

    /// Deletes the game's bottle, saved games included; the page asked first. Never while it runs,
    /// however it was started.
    private func uninstallWindowsGame(_ id: String, bottleID: String) async throws {
        let watched: Bool = switch tracker.phase {
        case .opening(let watchedID, _), .playing(let watchedID, _): watchedID == id
        case .idle, .failed: false
        }
        let folder = WindowsGameStore(paths: paths).all().first { $0.bottleID == bottleID }?.game.folder
        var running = watched
        if !running, let folder { running = await PlayWatch.isRunning(gameFolder: folder, prefix: paths.bottle(bottleID)) }
        if running {
            flash(String(localized: "Cierra \(item(id)?.name ?? "") antes de desinstalarlo"))
            return
        }
        guard let wine else { return }
        try await BottleManager(paths: paths, wine: wine, runner: runner).delete(id: bottleID)
        reloadLibrary()
    }

    /// Bottles of installs that never finished (Unbound closed or crashed mid-install). Without
    /// Wine nothing can run in them, so the folder just goes.
    private func removeUnfinishedInstalls() async {
        for bottleID in WindowsGameStore(paths: paths).unfinished() {
            log.notice("removing unfinished game bottle \(bottleID, privacy: .public)")
            if let wine {
                try? await BottleManager(paths: paths, wine: wine, runner: runner).delete(id: bottleID)
            }
            try? FileManager.default.removeItem(at: paths.bottle(bottleID))
        }
    }

    /// Looks up the Steam art of games that don't have it yet, each once per launch.
    private func findArt(for games: [InstalledGame]) {
        for installed in games where artSearches.insert(installed.bottleID).inserted {
            let paths = paths
            Task {
                if await WindowsGames.findArt(for: installed, paths: paths) { reloadLibrary() }
            }
        }
    }

    private var gameInstaller: GameInstaller {
        GameInstaller(paths: paths, runner: runner, prepareRuntimes: prepareRuntimes)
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
