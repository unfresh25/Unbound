/// Where the focus is in the console UI, and how each action moves it.
/// There is always exactly one focused element: the dialog's option, the page's control,
/// or the screen's own focus (a cover in Home's row or in the Library grid).
public struct ConsoleNavigator: Sendable, Equatable {
    public private(set) var screen: ConsoleScreen = .home
    public private(set) var tabs: [HomeTab] = []
    public private(set) var tabIndex = 0
    public private(set) var railIndex = 0
    public private(set) var library: [String] = []
    public private(set) var libraryIndex = 0
    public private(set) var libraryColumns = 1
    public private(set) var page: OpenPage?
    public private(set) var dialog: Dialog?
    public private(set) var steamInstalled = true
    public private(set) var antiCheat: Set<String> = []

    public init() {}

    /// The games in Home's row: those of the selected tab.
    public var homeGames: [String] {
        tabs.indices.contains(tabIndex) ? tabs[tabIndex].games : []
    }

    /// The game whose artwork should fill the background.
    public var focusedItemID: String? {
        if let page { return page.itemID }
        switch screen {
        case .home: return homeGame
        case .library: return libraryGame
        }
    }

    // MARK: - Updates from the app

    /// Keeps the tab by genre and the focus by game id; a vanished tab falls back to "Todos".
    public mutating func update(tabs newTabs: [HomeTab], library newLibrary: [String], antiCheat: Set<String>, steamInstalled: Bool) {
        let genreID = tabs.indices.contains(tabIndex) ? tabs[tabIndex].genre?.id : nil
        let homeID = homeGame
        let libraryID = libraryGame

        tabs = newTabs
        library = newLibrary
        self.antiCheat = antiCheat
        self.steamInstalled = steamInstalled

        tabIndex = tabs.firstIndex { $0.genre?.id == genreID } ?? 0
        railIndex = Self.index(of: homeID, in: homeGames, clamping: railIndex)
        libraryIndex = Self.index(of: libraryID, in: library, clamping: libraryIndex)

        if let id = page?.itemID, !library.contains(id), !tabs.contains(where: { $0.games.contains(id) }) {
            page = nil
        }
        if var dialog, dialog.kind == .menu {
            // Keep the option, or its Steam counterpart; never slide onto another one (it could be Quit).
            let focused: DialogOption = switch dialog.options[dialog.focused] {
            case .openSteam, .installSteam: steamInstalled ? .openSteam : .installSteam
            case let option: option
            }
            dialog.options = options(for: .menu)
            dialog.focused = dialog.options.firstIndex(of: focused) ?? 0
            self.dialog = dialog
        }
    }

    public mutating func setLibraryColumns(_ n: Int) {
        libraryColumns = max(n, 1)
    }

    /// Brings focus back to a game, for example after it closes. Home looks in the current tab,
    /// then in "Todos"; if the game is in neither (or not in the Library), nothing changes.
    public mutating func focus(itemID: String) {
        switch screen {
        case .library:
            guard let i = library.firstIndex(of: itemID) else { return }
            libraryIndex = i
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
        page = nil
    }

    // MARK: - Clicks

    /// A click on a genre tab. Like LB/RB, it focuses the tab's first game.
    public mutating func selectTab(_ index: Int) {
        guard isScreenFocused(.home), tabs.indices.contains(index) else { return }
        tabIndex = index
        railIndex = 0
    }

    /// A click on a cover in Home's row.
    public mutating func focusRail(_ index: Int) {
        guard isScreenFocused(.home), homeGames.indices.contains(index) else { return }
        railIndex = index
    }

    /// A click on a cover in the Library grid.
    public mutating func focusLibrary(_ index: Int) {
        guard isScreenFocused(.library), library.indices.contains(index) else { return }
        libraryIndex = index
    }

    /// A click on the open game page.
    public mutating func focusPage(_ target: PageFocus) {
        guard dialog == nil, var page else { return }
        if case .option(let i) = target, PageOption(rawValue: i) == nil { return }
        page.focus = target
        self.page = page
    }

    /// A click on one of the open dialog's options.
    public mutating func focusDialog(_ index: Int) {
        guard var dialog, dialog.options.indices.contains(index) else { return }
        dialog.focused = index
        self.dialog = dialog
    }

    public mutating func present(_ kind: DialogKind) {
        dialog = Dialog(kind: kind, options: options(for: kind))
    }

    public mutating func dismissDialog() {
        dialog = nil
    }

    // MARK: - Actions

    public mutating func handle(_ action: ConsoleAction) -> ConsoleCommand? {
        if dialog != nil { return handleDialog(action) }
        if page != nil { return handlePage(action) }
        if action == .menu {
            present(.menu)
            return nil
        }
        switch screen {
        case .home: return handleHome(action)
        case .library: return handleLibrary(action)
        }
    }

    // MARK: - Private

    private var homeGame: String? {
        homeGames.indices.contains(railIndex) ? homeGames[railIndex] : nil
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
        case .menu: steamInstalled ? [.library, .openSteam, .closeSteam, .quit] : [.library, .installSteam, .quit]
        case .antiCheat: [.playAnyway, .cancel]
        case .opening: [.back]
        case .openFailed: [.openSteam, .back]
        case .foreignSteam: [.restartSteam, .playAnyway]
        case .closeSteamWhileDownloading: [.closeAnyway, .cancel]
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
        page = OpenPage(itemID: id, focus: .play)
    }

    /// Opens the Library on the game focused now, if it is there.
    private mutating func openLibrary() {
        libraryIndex = focusedItemID.flatMap { library.firstIndex(of: $0) } ?? 0
        screen = .library
    }

    private mutating func moveTab(by delta: Int) {
        let next = tabIndex + delta
        guard tabs.indices.contains(next) else { return }
        tabIndex = next
        railIndex = 0
    }

    private mutating func handleHome(_ action: ConsoleAction) -> ConsoleCommand? {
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
            return nil
        }
        guard !library.isEmpty else { return nil }
        let column = libraryIndex % libraryColumns
        switch action {
        case .left: if column > 0 { libraryIndex -= 1 }
        case .right: if column < libraryColumns - 1, libraryIndex + 1 < library.count { libraryIndex += 1 }
        case .up: if libraryIndex - libraryColumns >= 0 { libraryIndex -= libraryColumns }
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

    private mutating func handlePage(_ action: ConsoleAction) -> ConsoleCommand? {
        guard var page else { return nil }
        let id = page.itemID
        let last = PageOption.allCases.count - 1
        switch (page.focus, action) {
        case (_, .back):
            self.page = nil
            return nil
        case (.play, .left), (.play, .up):
            page.focus = .option(0)
        case (.play, .confirm):
            return play(id)
        case (.option, .right):
            page.focus = .play
        case (.option(let i), .up):
            page.focus = .option(max(i - 1, 0))
        case (.option(let i), .down):
            page.focus = .option(min(i + 1, last))
        case (.option(let i), .confirm):
            switch PageOption(rawValue: i) {
            case .favorite: return .toggleFavorite(id)
            case .files: return .revealFiles(id)
            case .uninstall: return .uninstall(id)
            case nil: return nil
            }
        default:
            break
        }
        self.page = page
        return nil
    }

    private mutating func handleDialog(_ action: ConsoleAction) -> ConsoleCommand? {
        guard var dialog else { return nil }
        if case .opening = dialog.kind {
            guard action == .back || action == .confirm else { return nil }
            self.dialog = nil
            return .dismissOpening
        }
        switch action {
        case .up: dialog.focused = max(dialog.focused - 1, 0)
        case .down: dialog.focused = min(dialog.focused + 1, dialog.options.count - 1)
        case .back:
            self.dialog = nil
            return nil
        case .confirm:
            self.dialog = nil
            let option = dialog.options[dialog.focused]
            if option == .library {
                openLibrary()
                return nil
            }
            return command(for: option, in: dialog.kind)
        default: break
        }
        self.dialog = dialog
        return nil
    }

    private func command(for option: DialogOption, in kind: DialogKind) -> ConsoleCommand? {
        switch (option, kind) {
        case (.openSteam, _): .openSteam
        case (.installSteam, _): .installSteam
        case (.closeSteam, _), (.closeAnyway, _): .closeSteam
        case (.quit, _): .quit
        case (.playAnyway, .antiCheat(let id)), (.playAnyway, .foreignSteam(let id)): .forcePlay(id)
        case (.restartSteam, .foreignSteam(let id)): .restartSteamAndPlay(id)
        default: nil
        }
    }
}
