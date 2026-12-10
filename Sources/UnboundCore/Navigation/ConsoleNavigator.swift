/// Where the focus is in the console UI, and how each action moves it.
/// There is always exactly one focused element: the dialog's option, the page's control,
/// or the section's own focus.
public struct ConsoleNavigator: Sendable, Equatable {
    public private(set) var section: ConsoleSection = .home
    public private(set) var rail: [RailEntry] = [.steam]
    public private(set) var grid: [String] = []
    public private(set) var gridIndex = 0
    public private(set) var gridColumns = 1
    public private(set) var page: OpenPage?
    public private(set) var dialog: Dialog?
    public private(set) var steamInstalled = true
    public private(set) var antiCheat: Set<String> = []

    private var railIndex = 0
    private var onButtons = false
    private var onMore = false

    public init() {}

    public var homeFocus: HomeFocus {
        guard onButtons else { return .rail(railIndex) }
        return onMore ? .more : .play
    }

    /// The game whose artwork should fill the background.
    public var focusedItemID: String? {
        if let page { return page.itemID }
        switch section {
        case .home: return railGame(railIndex)
        case .games: return grid.indices.contains(gridIndex) ? grid[gridIndex] : nil
        case .add: return nil
        }
    }

    // MARK: - Updates from the app

    public mutating func update(rail newRail: [RailEntry], grid newGrid: [String], antiCheat: Set<String>, steamInstalled: Bool) {
        // Keep the focused card, the Steam card included, unless it was only focused for lack of games.
        var railEntry = rail.indices.contains(railIndex) ? rail[railIndex] : nil
        if railEntry == .steam, rail.count == 1 { railEntry = nil }
        let gridID = grid.indices.contains(gridIndex) ? grid[gridIndex] : nil

        rail = newRail
        grid = newGrid
        self.antiCheat = antiCheat
        self.steamInstalled = steamInstalled

        if let railEntry, let i = rail.firstIndex(of: railEntry) {
            railIndex = i
        } else {
            railIndex = min(railIndex, max(rail.count - 1, 0))
            onButtons = false
        }
        if railGame(railIndex) == nil { onButtons = false }

        if let gridID, let i = grid.firstIndex(of: gridID) {
            gridIndex = i
        } else {
            gridIndex = min(gridIndex, max(grid.count - 1, 0))
        }

        if let id = page?.itemID, !grid.contains(id), !rail.contains(.game(id)) { page = nil }
    }

    public mutating func setGridColumns(_ n: Int) {
        gridColumns = max(n, 1)
    }

    /// Brings focus back to a game, for example after it closes.
    public mutating func focus(itemID: String) {
        guard let i = rail.firstIndex(of: .game(itemID)) else { return }
        section = .home
        railIndex = i
        onButtons = false
        page = nil
    }

    /// A click on Home. The buttons only take focus while a game is focused in the rail.
    public mutating func focusHome(_ target: HomeFocus) {
        guard page == nil, dialog == nil else { return }
        switch target {
        case .rail(let i):
            guard rail.indices.contains(i) else { return }
            section = .home
            railIndex = i
            onButtons = false
        case .play, .more:
            guard section == .home, railGame(railIndex) != nil else { return }
            onButtons = true
            onMore = target == .more
        }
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

    /// A click on a cover in the Games grid.
    public mutating func focusGrid(_ index: Int) {
        guard page == nil, dialog == nil, section == .games, grid.indices.contains(index) else { return }
        gridIndex = index
    }

    /// A click on a tab. Like LB/RB, it does nothing while a page or dialog is open.
    public mutating func select(_ newSection: ConsoleSection) {
        guard page == nil, dialog == nil else { return }
        section = newSection
    }

    public mutating func present(_ kind: DialogKind) {
        dialog = Dialog(kind: kind, options: Self.options(for: kind))
    }

    public mutating func dismissDialog() {
        dialog = nil
    }

    // MARK: - Actions

    public mutating func handle(_ action: ConsoleAction) -> ConsoleCommand? {
        if dialog != nil { return handleDialog(action) }
        if page != nil { return handlePage(action) }
        switch action {
        case .menu:
            present(.menu)
            return nil
        case .previousSection:
            moveSection(by: -1)
            return nil
        case .nextSection:
            moveSection(by: 1)
            return nil
        default:
            break
        }
        switch section {
        case .home: return handleHome(action)
        case .games: return handleGrid(action)
        case .add: return action == .confirm ? steamCardCommand : nil
        }
    }

    // MARK: - Private

    private static func options(for kind: DialogKind) -> [DialogOption] {
        switch kind {
        case .menu: [.openSteam, .closeSteam, .quit]
        case .antiCheat: [.playAnyway, .cancel]
        case .opening: [.back]
        case .openFailed: [.openSteam, .back]
        case .foreignSteam: [.restartSteam, .playAnyway]
        case .closeSteamWhileDownloading: [.closeAnyway, .cancel]
        }
    }

    private var steamCardCommand: ConsoleCommand {
        steamInstalled ? .openSteam : .installSteam
    }

    private func railGame(_ i: Int) -> String? {
        guard rail.indices.contains(i), case .game(let id) = rail[i] else { return nil }
        return id
    }

    private mutating func moveSection(by delta: Int) {
        guard let next = ConsoleSection(rawValue: section.rawValue + delta) else { return }
        section = next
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

    private mutating func handleHome(_ action: ConsoleAction) -> ConsoleCommand? {
        let game = railGame(railIndex)
        if onButtons, let game {
            switch action {
            case .up, .back: onButtons = false
            case .left: onMore = false
            case .right: onMore = true
            case .confirm:
                if onMore { openPage(game); return nil }
                return play(game)
            case .options: openPage(game)
            default: break
            }
            return nil
        }
        switch action {
        case .left: railIndex = max(railIndex - 1, 0)
        case .right: railIndex = min(railIndex + 1, rail.count - 1)
        case .down:
            if game != nil { onButtons = true; onMore = false }
        case .confirm:
            guard let game else { return steamCardCommand }
            return play(game)
        case .options:
            if let game { openPage(game) }
        default: break
        }
        return nil
    }

    private mutating func handleGrid(_ action: ConsoleAction) -> ConsoleCommand? {
        guard !grid.isEmpty else { return nil }
        let column = gridIndex % gridColumns
        switch action {
        case .left: if column > 0 { gridIndex -= 1 }
        case .right: if column < gridColumns - 1, gridIndex + 1 < grid.count { gridIndex += 1 }
        case .up: if gridIndex - gridColumns >= 0 { gridIndex -= gridColumns }
        case .down:
            if gridIndex + gridColumns < grid.count {
                gridIndex += gridColumns
            } else if gridIndex / gridColumns < (grid.count - 1) / gridColumns {
                gridIndex = grid.count - 1  // last row is shorter: land on its last item
            }
        case .confirm: return play(grid[gridIndex])
        case .options: openPage(grid[gridIndex])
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
            return command(for: dialog.options[dialog.focused], in: dialog.kind)
        default: break
        }
        self.dialog = dialog
        return nil
    }

    private func command(for option: DialogOption, in kind: DialogKind) -> ConsoleCommand? {
        switch (option, kind) {
        case (.openSteam, _): .openSteam
        case (.closeSteam, _), (.closeAnyway, _): .closeSteam
        case (.quit, _): .quit
        case (.playAnyway, .antiCheat(let id)), (.playAnyway, .foreignSteam(let id)): .forcePlay(id)
        case (.restartSteam, .foreignSteam(let id)): .restartSteamAndPlay(id)
        default: nil
        }
    }
}
