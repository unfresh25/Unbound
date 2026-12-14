/// Where the focus is in the console UI, and how each action moves it.
/// There is always exactly one focused element: the dialog's option, the page's control,
/// or the screen's own focus (a cover in Home's row, or Steam or a cover in the Library).
public struct ConsoleNavigator: Sendable, Equatable {
    public private(set) var screen: ConsoleScreen = .home
    public private(set) var tabs: [HomeTab] = []
    public private(set) var tabIndex = 0
    public private(set) var railIndex = 0
    public private(set) var library: [String] = []
    public private(set) var libraryIndex = 0
    public private(set) var libraryColumns = 1
    /// In the Library, the store cover with focus, above the games: Steam (always, when there
    /// are no games) or Steam (Mac) to its right.
    public private(set) var libraryStore: SteamStore?
    /// In the Library, the "Instalador" cover at the end of the row above the games.
    public private(set) var libraryAddFocused = false
    /// The focus is in the row above the games: a Steam or the installer cover.
    public var libraryStoreFocused: Bool { libraryStore != nil || libraryAddFocused }
    /// Which way the last move went: -1 back (←, ↑, LB, an earlier item), 1 forward, 0 when the
    /// last change opened or closed something. Actions that move nothing leave it as it was.
    public private(set) var lastDirection = 0
    public private(set) var page: OpenPage?
    public private(set) var dialog: Dialog?
    public private(set) var steamInstalled = true
    public private(set) var macSteamInstalled = false
    /// The menu offers to add D3DMetal, while it isn't there.
    public var offersDirectX12 = false
    /// The newer Unbound the menu offers to install; nil when there is none.
    public var updateVersion: String?
    public private(set) var antiCheat: Set<String> = []
    /// Games that come from Mac Steam.
    public private(set) var macGames: Set<String> = []
    /// Games that are Mac apps from outside Steam.
    public private(set) var macApps: Set<String> = []
    /// Games installed in both Steams.
    public private(set) var withOtherCopy: Set<String> = []
    /// Windows games Unbound installed from an installer.
    public private(set) var windowsGames: Set<String> = []

    public init() {}

    /// The games in Home's row: those of the selected tab.
    public var homeGames: [String] {
        tabs.indices.contains(tabIndex) ? tabs[tabIndex].games : []
    }

    /// The open page's tabs: Logros only once its achievements are known.
    public var pageTabs: [PageTab] {
        page?.tabs ?? []
    }

    /// The game whose artwork should fill the background.
    public var focusedItemID: String? {
        if let page { return page.itemID }
        switch screen {
        case .home: return homeGame
        case .library: return libraryStoreFocused ? nil : libraryGame
        }
    }

    // MARK: - Updates from the app

    /// Keeps the tab by genre and the focus by game id; a vanished tab falls back to "Todos".
    public mutating func update(tabs newTabs: [HomeTab], library newLibrary: [String], antiCheat: Set<String>, steamInstalled: Bool,
                                macSteamInstalled: Bool = false, macGames: Set<String> = [], withOtherCopy: Set<String> = [],
                                macApps: Set<String> = [], windowsGames: Set<String> = []) {
        let genreID = tabs.indices.contains(tabIndex) ? tabs[tabIndex].genre?.id : nil
        let homeID = homeGame
        let libraryID = libraryGame

        tabs = newTabs
        library = newLibrary
        self.antiCheat = antiCheat
        self.steamInstalled = steamInstalled
        self.macSteamInstalled = macSteamInstalled
        self.macGames = macGames
        self.withOtherCopy = withOtherCopy
        self.macApps = macApps
        self.windowsGames = windowsGames

        tabIndex = tabs.firstIndex { $0.genre?.id == genreID } ?? 0
        railIndex = Self.index(of: homeID, in: homeGames, clamping: railIndex)
        libraryIndex = Self.index(of: libraryID, in: library, clamping: libraryIndex)

        if let id = page?.itemID, !library.contains(id), !tabs.contains(where: { $0.games.contains(id) }) {
            page = nil
        }
        if var open = page {
            open.setHasOtherCopy(withOtherCopy.contains(open.itemID))
            open.isMacApp = macApps.contains(open.itemID)
            page = open
        }
        if libraryStore == .mac, !macSteamInstalled { libraryStore = .windows }
        if library.isEmpty, !libraryStoreFocused { libraryStore = .windows }
        // A Steam's menu has nothing to open or close once that Steam is gone.
        if case .storeOptions(let store) = dialog?.kind, !(store == .mac ? macSteamInstalled : steamInstalled) {
            dialog = nil
        }
    }

    /// Which of the open page's achievements are unlocked, in display order; nil (or none) when
    /// the game shows no achievements. Ignored unless `itemID` is the open page's game.
    public mutating func setPageAchievements(itemID: String, unlocked: [Bool]?) {
        guard var page, page.itemID == itemID else { return }
        page.setAchievements(unlocked)
        self.page = page
    }

    public mutating func setLibraryColumns(_ n: Int) {
        libraryColumns = max(n, 1)
    }

    /// Brings focus back to a game, for example after it closes. Home looks in the current tab,
    /// then in "Todos"; if the game is in neither (or not in the Library), nothing changes.
    /// That game's own page stays open as it was; another game's page closes.
    public mutating func focus(itemID: String) {
        switch screen {
        case .library:
            guard let i = library.firstIndex(of: itemID) else { return }
            libraryIndex = i
            libraryStore = nil
            libraryAddFocused = false
        case .home:
            if let i = homeGames.firstIndex(of: itemID) {
                railIndex = i
            } else if let all = tabs.firstIndex(where: { $0.genre == nil }),
                      let i = tabs[all].games.firstIndex(of: itemID) {
                tabIndex = all
                railIndex = i
            } else {
                return
            }
        }
        if page?.itemID != itemID { page = nil }
    }

    // MARK: - Clicks

    /// A click on a genre tab. Like LB/RB, it focuses the tab's first game.
    public mutating func selectTab(_ index: Int) {
        guard isScreenFocused(.home), tabs.indices.contains(index) else { return }
        note(from: tabIndex, to: index)
        tabIndex = index
        railIndex = 0
    }

    /// A click on a cover in Home's row.
    public mutating func focusRail(_ index: Int) {
        guard isScreenFocused(.home), homeGames.indices.contains(index) else { return }
        note(from: railIndex, to: index)
        railIndex = index
    }

    /// A click on a cover in the Library grid.
    public mutating func focusLibrary(_ index: Int) {
        guard isScreenFocused(.library), library.indices.contains(index) else { return }
        note(from: libraryPosition, to: index)
        libraryIndex = index
        libraryStore = nil
        libraryAddFocused = false
    }

    /// A click on a store cover in the Library (Steam unless said otherwise).
    public mutating func focusStore(_ store: SteamStore = .windows) {
        guard isScreenFocused(.library), store == .windows || macSteamInstalled else { return }
        note(from: libraryPosition, to: Self.position(of: store))
        libraryStore = store
        libraryAddFocused = false
    }

    /// A click on the "Instalador" cover in the Library.
    public mutating func focusAddTile() {
        guard isScreenFocused(.library) else { return }
        note(from: libraryPosition, to: Self.addPosition)
        libraryStore = nil
        libraryAddFocused = true
    }

    /// The other copy of the open page's game now has `new` as its id: the page stays on it.
    public mutating func follow(itemID old: String, to new: String) {
        guard var open = page, open.itemID == old else { return }
        open.itemID = new
        page = open
    }

    /// A click on a control of the open game page's current tab.
    public mutating func focusPage(_ target: PageFocus) {
        guard dialog == nil, var page, page.canFocus(target) else { return }
        page.move(to: target)
        self.page = page
    }

    /// A click on one of the open game page's tabs. Like LB/RB.
    public mutating func selectPageTab(_ tab: PageTab) {
        guard dialog == nil, var page else { return }
        let before = page.tabIndex
        page.select(tab)
        note(from: before, to: page.tabIndex)
        self.page = page
    }

    /// A click on one of the open dialog's options.
    public mutating func focusDialog(_ index: Int) {
        guard var dialog, dialog.options.indices.contains(index) else { return }
        dialog.focused = index
        self.dialog = dialog
    }

    public mutating func present(_ kind: DialogKind) {
        let options = options(for: kind)
        // The menu offers the other place: the Library from Home, Home from anywhere else.
        let suggested: DialogOption = screen == .home && page == nil ? .library : .home
        let focused = switch kind {
        case .menu: options.firstIndex(of: suggested) ?? 0
        // Deleting a game starts on Cancelar: a stray press keeps it.
        case .confirmUninstall: options.firstIndex(of: .cancel) ?? 0
        default: 0
        }
        dialog = Dialog(kind: kind, options: options, focused: focused)
        lastDirection = 0
    }

    public mutating func dismissDialog() {
        dialog = nil
    }

    // MARK: - Actions

    public mutating func handle(_ action: ConsoleAction) -> ConsoleCommand? {
        if dialog != nil { return handleDialog(action) }
        if action == .menu {
            present(.menu)
            return nil
        }
        if page != nil { return handlePage(action) }
        switch screen {
        case .home: return handleHome(action)
        case .library: return handleLibrary(action)
        }
    }

    // MARK: - Private

    private var homeGame: String? {
        homeGames.indices.contains(railIndex) ? homeGames[railIndex] : nil
    }

    /// The Library's focus as one number: Steam is -3, Steam (Mac) -2 and the installer cover -1,
    /// above every game.
    private var libraryPosition: Int {
        if libraryAddFocused { return Self.addPosition }
        return libraryStore.map(Self.position(of:)) ?? libraryIndex
    }

    private static func position(of store: SteamStore) -> Int {
        store == .windows ? -3 : -2
    }

    private static let addPosition = -1

    /// Remembers which way focus went, only when it actually moved.
    private mutating func note(from old: Int, to new: Int) {
        if new != old { lastDirection = new > old ? 1 : -1 }
    }

    private var libraryGame: String? {
        library.indices.contains(libraryIndex) ? library[libraryIndex] : nil
    }

    private func isScreenFocused(_ target: ConsoleScreen) -> Bool {
        page == nil && dialog == nil && screen == target
    }

    /// Where `id` sits in `list`, or the old index clamped to the new range.
    private static func index(of id: String?, in list: [String], clamping old: Int) -> Int {
        if let id, let i = list.firstIndex(of: id) { return i }
        return min(old, max(list.count - 1, 0))
    }

    private func options(for kind: DialogKind) -> [DialogOption] {
        switch kind {
        case .menu:
            [.home, .library] + (offersDirectX12 ? [.directX12] : []) + (updateVersion == nil ? [] : [.update]) + [.quit]
        case .antiCheat: [.playAnyway, .cancel]
        case .opening: [.back]
        case .openFailed(let id): macApps.contains(id) || windowsGames.contains(id) ? [.back] : [.openSteam, .back]
        case .foreignSteam: [.restartSteam, .playAnyway]
        case .closeSteamWhileDownloading: [.closeAnyway, .cancel]
        case .storeOptions: [.openSteam, .closeSteam]
        case .addGame(let installers): installers.indices.map(DialogOption.installer) + [.chooseFile, .cancel]
        case .confirmUninstall: [.uninstall, .cancel]
        case .confirmUpdate: [.update, .cancel]
        }
    }

    private mutating func play(_ id: String) -> ConsoleCommand? {
        if antiCheat.contains(id) {
            present(.antiCheat(itemID: id))
            return nil
        }
        return .play(id)
    }

    private mutating func openPage(_ id: String) {
        page = OpenPage(itemID: id)
        page?.setHasOtherCopy(withOtherCopy.contains(id))
        page?.isMacApp = macApps.contains(id)
        lastDirection = 0
    }

    /// Opens the Library on the game focused now, if it is there; on Steam when there are no games.
    private mutating func openLibrary() {
        libraryIndex = focusedItemID.flatMap { library.firstIndex(of: $0) } ?? 0
        libraryStore = library.isEmpty ? .windows : nil
        libraryAddFocused = false
        page = nil
        screen = .library
        lastDirection = 0
    }

    private mutating func openHome() {
        page = nil
        screen = .home
        lastDirection = 0
    }

    private mutating func moveTab(by delta: Int) {
        let next = tabIndex + delta
        guard tabs.indices.contains(next) else { return }
        tabIndex = next
        railIndex = 0
    }

    private mutating func handleHome(_ action: ConsoleAction) -> ConsoleCommand? {
        let (oldTab, oldRail) = (tabIndex, railIndex)
        defer {
            if tabIndex != oldTab { note(from: oldTab, to: tabIndex) } else { note(from: oldRail, to: railIndex) }
        }
        switch action {
        case .previousSection: moveTab(by: -1)
        case .nextSection: moveTab(by: 1)
        case .left: railIndex = max(railIndex - 1, 0)
        case .right: railIndex = max(min(railIndex + 1, homeGames.count - 1), 0)
        case .confirm:
            guard let game = homeGame else { return steamInstalled ? nil : .installSteam }
            return play(game)
        case .options:
            if let game = homeGame { openPage(game) }
        default: break
        }
        return nil
    }

    private mutating func handleLibrary(_ action: ConsoleAction) -> ConsoleCommand? {
        if action == .back {
            screen = .home
            lastDirection = 0
            return nil
        }
        let before = libraryPosition
        defer { note(from: before, to: libraryPosition) }
        if let store = libraryStore { return handleStore(store, action) }
        if libraryAddFocused { return handleAddTile(action) }
        guard !library.isEmpty else { return nil }
        let column = libraryIndex % libraryColumns
        switch action {
        case .left: if column > 0 { libraryIndex -= 1 }
        case .right: if column < libraryColumns - 1, libraryIndex + 1 < library.count { libraryIndex += 1 }
        case .up:
            if libraryIndex - libraryColumns >= 0 {
                libraryIndex -= libraryColumns
            } else {
                libraryStore = .windows  // the first row sits under Steam
            }
        case .down:
            if libraryIndex + libraryColumns < library.count {
                libraryIndex += libraryColumns
            } else if libraryIndex / libraryColumns < (library.count - 1) / libraryColumns {
                libraryIndex = library.count - 1  // last row is shorter: land on its last item
            }
        case .confirm: return play(library[libraryIndex])
        case .options: openPage(library[libraryIndex])
        default: break
        }
        return nil
    }

    /// A store cover: open it (or install Steam), its small menu, the other cover beside it, or
    /// down to the first game.
    private mutating func handleStore(_ store: SteamStore, _ action: ConsoleAction) -> ConsoleCommand? {
        switch (store, action) {
        case (_, .down):
            guard !library.isEmpty else { return nil }
            libraryStore = nil
            libraryIndex = 0
        case (.windows, .right):
            if macSteamInstalled {
                libraryStore = .mac
            } else {
                libraryStore = nil
                libraryAddFocused = true
            }
        case (.mac, .right):
            libraryStore = nil
            libraryAddFocused = true
        case (.mac, .left):
            libraryStore = .windows
        case (.windows, .confirm):
            return steamInstalled ? .openSteam : .installSteam
        case (.mac, .confirm):
            return .openMacSteam
        case (.windows, .options):
            if steamInstalled { present(.storeOptions(.windows)) }
        case (.mac, .options):
            present(.storeOptions(.mac))
        default: break
        }
        return nil
    }

    /// The installer cover: back to the Steam beside it, down to the first game, or look for installers.
    private mutating func handleAddTile(_ action: ConsoleAction) -> ConsoleCommand? {
        switch action {
        case .left:
            libraryAddFocused = false
            libraryStore = macSteamInstalled ? .mac : .windows
        case .down:
            guard !library.isEmpty else { return nil }
            libraryAddFocused = false
            libraryIndex = 0
        case .confirm:
            return .addGame
        default: break
        }
        return nil
    }

    private mutating func handlePage(_ action: ConsoleAction) -> ConsoleCommand? {
        guard var page else { return nil }
        let id = page.itemID
        switch (page.focus, action) {
        case (_, .back):
            self.page = nil
            lastDirection = 0
            return nil
        case (.playButton, .confirm):
            return play(id)
        case (.option(let option), .confirm):
            return switch option {
            case .favorite: .toggleFavorite(id)
            case .files: .revealFiles(id)
            case .switchCopy: .switchCopy(id)
            case .uninstall where windowsGames.contains(id):
                askToUninstall(id)
            case .uninstall: .uninstall(id)
            case .hide: .toggleHidden(id)
            }
        default:
            let before = page.tabIndex
            page.handle(action)
            note(from: before, to: page.tabIndex)
            self.page = page
            return nil
        }
    }

    private mutating func handleDialog(_ action: ConsoleAction) -> ConsoleCommand? {
        guard var dialog else { return nil }
        if case .opening = dialog.kind {
            guard action == .back || action == .confirm else { return nil }
            self.dialog = nil
            return .dismissOpening
        }
        // The menu's buttons sit in a row; every other dialog stacks its options.
        let horizontal = dialog.kind == .menu
        switch action {
        case .up where !horizontal, .left where horizontal:
            dialog.focused = max(dialog.focused - 1, 0)
        case .down where !horizontal, .right where horizontal:
            dialog.focused = min(dialog.focused + 1, dialog.options.count - 1)
        case .back:
            self.dialog = nil
            return nil
        case .confirm:
            self.dialog = nil
            let option = dialog.options[dialog.focused]
            switch option {
            case .library:
                openLibrary()
                return nil
            case .home:
                openHome()
                return nil
            case .update where dialog.kind == .menu:
                if let updateVersion { present(.confirmUpdate(version: updateVersion)) }
                return nil
            default: break
            }
            return command(for: option, in: dialog.kind)
        default: break
        }
        self.dialog = dialog
        return nil
    }

    /// Shows the confirmation; nothing to do until the owner answers.
    private mutating func askToUninstall(_ id: String) -> ConsoleCommand? {
        present(.confirmUninstall(itemID: id))
        return nil
    }

    private func command(for option: DialogOption, in kind: DialogKind) -> ConsoleCommand? {
        switch (option, kind) {
        case (.installer(let i), .addGame(let installers)) where installers.indices.contains(i): .install(installers[i].url)
        case (.chooseFile, _): .chooseInstallerFile
        case (.uninstall, .confirmUninstall(let id)): .uninstall(id)
        case (.openSteam, .storeOptions(.mac)): .openMacSteam
        case (.closeSteam, .storeOptions(.mac)): .closeMacSteam
        case (.openSteam, .openFailed(let id)) where macGames.contains(id): .openMacSteam
        case (.openSteam, _): .openSteam
        case (.closeSteam, _), (.closeAnyway, _): .closeSteam
        case (.directX12, _): .setUpD3DMetal
        case (.update, .confirmUpdate): .installUpdate
        case (.quit, _): .quit
        case (.playAnyway, .antiCheat(let id)), (.playAnyway, .foreignSteam(let id)): .forcePlay(id)
        case (.restartSteam, .foreignSteam(let id)): .restartSteamAndPlay(id)
        default: nil
        }
    }
}

// MARK: - Game page

/// The page has two zones: the left column of the current tab, and "Jugar" on the right.
extension OpenPage {
    var tabs: [PageTab] {
        unlocked == nil ? [.play, .manage] : PageTab.allCases
    }

    /// How many achievements the applied filter shows.
    /// Where the current tab sits among the page's tabs.
    var tabIndex: Int {
        tabs.firstIndex(of: tab) ?? 0
    }

    var achievementCount: Int {
        unlocked.map { filter.count(in: $0) } ?? 0
    }

    func canFocus(_ target: PageFocus) -> Bool {
        switch (target, tab) {
        case (.playButton, _), (.filter, .achievements): true
        case (.option(let o), .manage): options.contains(o)
        case (.achievement(let i), .achievements): (0..<achievementCount).contains(i)
        default: false
        }
    }

    /// Moves the focus, remembering the left one when it leaves for "Jugar".
    mutating func move(to target: PageFocus) {
        if target == .playButton, focus != .playButton { lastLeft = focus }
        focus = target
    }

    /// Focus stays on "Jugar"; from the left it goes to the new tab's first control, or "Jugar".
    mutating func select(_ newTab: PageTab) {
        guard newTab != tab, tabs.contains(newTab) else { return }
        tab = newTab
        if focus != .playButton { move(to: firstLeft ?? .playButton) }
    }

    /// Without the other copy, a focus on its option moves to the one above it.
    mutating func setHasOtherCopy(_ value: Bool) {
        hasOtherCopy = value
        if !value, focus == .option(.switchCopy) { focus = .option(.files) }
        if !value, lastLeft == .option(.switchCopy) { lastLeft = .option(.files) }
    }

    mutating func setAchievements(_ flags: [Bool]?) {
        unlocked = flags?.isEmpty == false ? flags : nil
        if unlocked == nil, tab == .achievements { select(.play) }
        focus = clamped(focus)
        lastLeft = lastLeft.map(clamped)
    }

    mutating func handle(_ action: ConsoleAction) {
        switch action {
        case .previousSection: selectTab(by: -1)
        case .nextSection: selectTab(by: 1)
        case .confirm:
            guard case .filter(let applied) = focus else { return }
            filter = applied
            if achievementCount > 0 { focus = .achievement(0) }
        default:
            if let target = destination(for: action) { move(to: target) }
        }
    }

    private var firstLeft: PageFocus? {
        switch tab {
        case .play: nil
        case .achievements: .filter(filter)
        case .manage: .option(.favorite)
        }
    }

    private mutating func selectTab(by delta: Int) {
        guard let i = tabs.firstIndex(of: tab), tabs.indices.contains(i + delta) else { return }
        select(tabs[i + delta])
    }

    /// An achievement index past the filtered list moves to its last one, or to the filter if it's empty.
    private func clamped(_ target: PageFocus) -> PageFocus {
        guard case .achievement(let i) = target else { return target }
        let count = achievementCount
        return count == 0 ? .filter(filter) : .achievement(min(i, count - 1))
    }

    /// Achievements sit in two columns: row `i / 2`, column `i % 2`, below the row of filters.
    private func destination(for action: ConsoleAction) -> PageFocus? {
        let count = achievementCount
        switch (focus, action) {
        case (.playButton, .left):
            if let lastLeft, canFocus(lastLeft) { return lastLeft }
            return firstLeft
        case (.filter(let f), .left):
            return AchievementFilter(rawValue: f.rawValue - 1).map(PageFocus.filter)
        case (.filter(let f), .right):
            return AchievementFilter(rawValue: f.rawValue + 1).map(PageFocus.filter) ?? .playButton
        case (.filter, .down):
            return count > 0 ? .achievement(0) : nil
        case (.achievement(let i), .left):
            return i % 2 == 1 ? .achievement(i - 1) : nil
        case (.achievement(let i), .right):
            return i % 2 == 0 && i + 1 < count ? .achievement(i + 1) : .playButton
        case (.achievement(let i), .up):
            return i < 2 ? .filter(filter) : .achievement(i - 2)
        case (.achievement(let i), .down):
            return i + 2 < count ? .achievement(i + 2) : nil
        case (.option(let o), .up):
            return options.firstIndex(of: o).flatMap { options.indices.contains($0 - 1) ? .option(options[$0 - 1]) : nil }
        case (.option(let o), .down):
            return options.firstIndex(of: o).flatMap { options.indices.contains($0 + 1) ? .option(options[$0 + 1]) : nil }
        case (.option, .right):
            return .playButton
        default:
            return nil
        }
    }
}

private extension AchievementFilter {
    func count(in unlocked: [Bool]) -> Int {
        switch self {
        case .all: unlocked.count
        case .unlocked: unlocked.count { $0 }
        case .locked: unlocked.count { !$0 }
        }
    }
}
