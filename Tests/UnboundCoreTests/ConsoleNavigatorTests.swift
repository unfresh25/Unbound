import Testing
@testable import UnboundCore

@Suite struct ConsoleNavigatorTests {
    static let action = Genre(id: "1", name: "Action")
    static let indie = Genre(id: "23", name: "Indie")
    static let tabs = [
        HomeTab(genre: nil, games: ["a", "b", "c"]),
        HomeTab(genre: action, games: ["b", "c"]),
        HomeTab(genre: indie, games: ["a", "c"]),
    ]

    func navigator(antiCheat: Set<String> = [], steamInstalled: Bool = true,
                   tabs: [HomeTab] = tabs, library: [String] = ["a", "b", "c"],
                   macSteamInstalled: Bool = false, macGames: Set<String> = [],
                   withOtherCopy: Set<String> = [], macApps: Set<String> = []) -> ConsoleNavigator {
        var nav = ConsoleNavigator()
        nav.update(tabs: tabs, library: library, antiCheat: antiCheat, steamInstalled: steamInstalled,
                   macSteamInstalled: macSteamInstalled, macGames: macGames, withOtherCopy: withOtherCopy, macApps: macApps)
        nav.setLibraryColumns(3)
        return nav
    }

    @discardableResult
    func press(_ nav: inout ConsoleNavigator, _ actions: ConsoleAction...) -> ConsoleCommand? {
        var last: ConsoleCommand?
        for a in actions { last = nav.handle(a) }
        return last
    }

    /// "+" from Home, which opens on Biblioteca, then confirm.
    func openLibrary(_ nav: inout ConsoleNavigator) {
        press(&nav, .menu)
        #expect(nav.dialog.map { $0.options[$0.focused] } == .library)
        #expect(nav.handle(.confirm) == nil)
    }

    // MARK: - Home

    @Test func startsOnFirstGameOfAll() {
        let nav = navigator()
        #expect(nav.screen == .home)
        #expect(nav.tabIndex == 0)
        #expect(nav.railIndex == 0)
        #expect(nav.homeGames == ["a", "b", "c"])
        #expect(nav.focusedItemID == "a")
    }

    @Test func railMovesAndClamps() {
        var nav = navigator()
        press(&nav, .right, .right, .right, .right)
        #expect(nav.railIndex == 2)
        #expect(nav.focusedItemID == "c")
        press(&nav, .left, .left, .left, .left)
        #expect(nav.railIndex == 0)
        press(&nav, .up, .down)
        #expect(nav.railIndex == 0 && nav.focusedItemID == "a")
    }

    @Test func lbRbChangeTabToFirstGameWithoutWrapping() {
        var nav = navigator()
        press(&nav, .right, .previousSection)
        #expect(nav.tabIndex == 0)
        #expect(nav.railIndex == 1)
        press(&nav, .nextSection)
        #expect(nav.tabIndex == 1)
        #expect(nav.railIndex == 0)
        #expect(nav.homeGames == ["b", "c"])
        #expect(nav.focusedItemID == "b")
        press(&nav, .nextSection, .right, .nextSection)
        #expect(nav.tabIndex == 2)
        #expect(nav.railIndex == 1)
        #expect(nav.focusedItemID == "c")
        press(&nav, .previousSection)
        #expect(nav.tabIndex == 1 && nav.railIndex == 0)
    }

    @Test func genresArrivingKeepFocusAndTab() {
        var nav = navigator(tabs: [HomeTab(genre: nil, games: ["a", "b", "c"])])
        press(&nav, .right)
        nav.update(tabs: Self.tabs, library: ["a", "b", "c"], antiCheat: [], steamInstalled: true)
        #expect(nav.tabIndex == 0)
        #expect(nav.focusedItemID == "b")

        press(&nav, .nextSection, .right)
        #expect(nav.focusedItemID == "c")
        nav.update(tabs: [HomeTab(genre: nil, games: ["a", "b", "c", "z"]),
                          HomeTab(genre: Self.indie, games: ["a", "c", "z"]),
                          HomeTab(genre: Self.action, games: ["z", "b", "c"])],
                   library: ["a", "b", "c", "z"], antiCheat: [], steamInstalled: true)
        #expect(nav.tabIndex == 2)
        #expect(nav.tabs[nav.tabIndex].genre == Self.action)
        #expect(nav.railIndex == 2)
        #expect(nav.focusedItemID == "c")
    }

    @Test func vanishedTabFallsBackToAllWithSameGame() {
        var nav = navigator()
        press(&nav, .nextSection, .right)
        #expect(nav.focusedItemID == "c")
        nav.update(tabs: [Self.tabs[0], Self.tabs[2]], library: ["a", "b", "c"], antiCheat: [], steamInstalled: true)
        #expect(nav.tabIndex == 0)
        #expect(nav.railIndex == 2)
        #expect(nav.focusedItemID == "c")
    }

    @Test func updateClampsWhenFocusedGameVanishes() {
        var nav = navigator()
        press(&nav, .right)
        nav.update(tabs: [HomeTab(genre: nil, games: ["a", "c"])], library: ["a", "c"], antiCheat: [], steamInstalled: true)
        #expect(nav.railIndex == 1)  // clamped in place, not back to the start
        #expect(nav.focusedItemID == "c")
        press(&nav, .options)
        #expect(nav.page?.itemID == "c")
        nav.update(tabs: [HomeTab(genre: nil, games: ["a"])], library: ["a"], antiCheat: [], steamInstalled: true)
        #expect(nav.railIndex == 0)
        #expect(nav.page == nil)
    }

    @Test func confirmPlaysAndOptionsOpensPage() {
        var nav = navigator()
        #expect(nav.handle(.confirm) == .play("a"))
        press(&nav, .options)
        #expect(nav.page == OpenPage(itemID: "a", tab: .play, focus: .playButton, filter: .all))
        press(&nav, .back)
        #expect(nav.page == nil)
        press(&nav, .right)
        #expect(nav.handle(.back) == nil)
        #expect(nav.screen == .home)
        #expect(nav.railIndex == 1)
    }

    @Test func emptyHomeWithoutSteamInstalls() {
        var fresh = ConsoleNavigator()
        press(&fresh, .left, .right, .nextSection, .options)
        #expect(fresh.focusedItemID == nil)
        #expect(fresh.page == nil)

        var nav = navigator(steamInstalled: false, tabs: [HomeTab(genre: nil, games: [])], library: [])
        #expect(nav.focusedItemID == nil)
        #expect(nav.handle(.confirm) == .installSteam)
        nav.update(tabs: [HomeTab(genre: nil, games: [])], library: [], antiCheat: [], steamInstalled: true)
        #expect(nav.handle(.confirm) == nil)
        press(&nav, .right, .options)
        #expect(nav.page == nil)
    }

    @Test func confirmOnAntiCheatGameAsksFirst() {
        var nav = navigator(antiCheat: ["a"])
        #expect(nav.handle(.confirm) == nil)
        #expect(nav.dialog?.kind == .antiCheat(itemID: "a"))
        #expect(nav.dialog?.options == [.playAnyway, .cancel])
        #expect(nav.handle(.confirm) == .forcePlay("a"))
        #expect(nav.dialog == nil)
    }

    @Test func antiCheatCancel() {
        var nav = navigator(antiCheat: ["a"])
        press(&nav, .confirm, .down)
        #expect(nav.handle(.confirm) == nil)
        #expect(nav.dialog == nil)
    }

    @Test func tabsIgnoredWhilePageOrDialogOpen() {
        var nav = navigator()
        press(&nav, .options, .nextSection)
        #expect(nav.tabIndex == 0)
        press(&nav, .back, .menu, .nextSection)
        #expect(nav.tabIndex == 0)
    }

    // MARK: - Menu and library

    @Test func menuIsHomeLibraryQuit() {
        var nav = navigator()
        press(&nav, .menu)
        #expect(nav.dialog?.kind == .menu)
        #expect(nav.dialog?.options == [.home, .library, .quit])
        #expect(nav.dialog?.focused == 1)  // from Home it offers the Library
        press(&nav, .up, .down)
        #expect(nav.dialog?.focused == 1)  // vertical moves do nothing
        press(&nav, .right, .right)
        #expect(nav.dialog?.focused == 2)
        #expect(nav.handle(.confirm) == .quit)

        var missing = navigator(steamInstalled: false)
        press(&missing, .menu)
        #expect(missing.dialog?.options == [.home, .library, .quit])
    }

    @Test func menuOffersDirectX12UntilD3DMetalIsThere() {
        var nav = navigator()
        nav.offersDirectX12 = true
        press(&nav, .menu)
        #expect(nav.dialog?.options == [.home, .library, .directX12, .quit])
        press(&nav, .right)
        #expect(nav.handle(.confirm) == .setUpD3DMetal)
        #expect(nav.dialog == nil)
    }

    @Test func menuOffersTheUpdateBeforeQuitAndAsksFirst() {
        var nav = navigator()
        nav.updateVersion = "0.2.0"
        press(&nav, .menu)
        #expect(nav.dialog?.options == [.home, .library, .update, .quit])
        press(&nav, .right)
        #expect(nav.handle(.confirm) == nil)
        #expect(nav.dialog?.kind == .confirmUpdate(version: "0.2.0"))
        #expect(nav.dialog?.options == [.update, .cancel])
        #expect(nav.handle(.confirm) == .installUpdate)
        #expect(nav.dialog == nil)
    }

    @Test func cancellingTheUpdateKeepsItInTheMenu() {
        var nav = navigator()
        nav.updateVersion = "0.2.0"
        nav.present(.confirmUpdate(version: "0.2.0"))
        press(&nav, .down)
        #expect(nav.handle(.confirm) == nil)
        press(&nav, .menu)
        #expect(nav.dialog?.options.contains(.update) == true)
    }

    @Test func menuHomeClosesPageAndLeavesLibrary() {
        var nav = navigator()
        openLibrary(&nav)
        press(&nav, .right, .menu)
        #expect(nav.dialog?.focused == 0)  // away from Home it offers Home
        #expect(nav.handle(.confirm) == nil)
        #expect(nav.screen == .home && nav.focusedItemID == "a")

        var page = pageNavigator()
        press(&page, .menu)
        #expect(page.dialog?.focused == 0)
        press(&page, .confirm)
        #expect(page.page == nil && page.screen == .home)
    }

    @Test func storeTileSitsAboveTheGrid() {
        var nav = navigator()
        openLibrary(&nav)
        press(&nav, .right, .up)
        #expect(nav.libraryStoreFocused && nav.focusedItemID == nil)
        #expect(nav.handle(.confirm) == .openSteam)
        press(&nav, .left, .right, .up)
        #expect(nav.libraryStoreFocused)
        press(&nav, .down)
        #expect(!nav.libraryStoreFocused && nav.focusedItemID == "a")
        press(&nav, .up, .back)
        #expect(nav.screen == .home)
    }

    @Test func storeOptionsOpenAndCloseSteam() {
        var nav = navigator()
        openLibrary(&nav)
        press(&nav, .up, .options)
        #expect(nav.dialog?.kind == .storeOptions(.windows) && nav.dialog?.options == [.openSteam, .closeSteam])
        #expect(press(&nav, .down, .confirm) == .closeSteam)
        #expect(nav.dialog == nil && nav.libraryStoreFocused)
        press(&nav, .options, .back)
        #expect(nav.dialog == nil && nav.libraryStoreFocused)
    }

    @Test func storeWithoutSteamInstallsIt() {
        var nav = navigator(steamInstalled: false, tabs: [HomeTab(genre: nil, games: [])], library: [])
        openLibrary(&nav)
        #expect(nav.libraryStoreFocused)  // empty Library: focus is on Steam
        press(&nav, .options)
        #expect(nav.dialog == nil)  // nothing to open or close yet
        #expect(nav.handle(.confirm) == .installSteam)
    }

    @Test func storeFocusSurvivesUpdates() {
        var nav = navigator()
        openLibrary(&nav)
        nav.update(tabs: Self.tabs, library: [], antiCheat: [], steamInstalled: true)
        #expect(nav.libraryStoreFocused && nav.focusedItemID == nil)

        var open = navigator()
        openLibrary(&open)
        press(&open, .up, .options)
        open.update(tabs: Self.tabs, library: ["a", "b", "c"], antiCheat: [], steamInstalled: false)
        #expect(open.dialog == nil)  // Steam's menu closes when Steam goes
    }

    // MARK: - Direction

    @Test func lastDirectionFollowsMoves() {
        var nav = navigator()
        #expect(nav.lastDirection == 0)
        press(&nav, .right)
        #expect(nav.lastDirection == 1)
        press(&nav, .left)
        #expect(nav.lastDirection == -1)
        press(&nav, .left)  // already first: nothing moved
        #expect(nav.lastDirection == -1)
        press(&nav, .nextSection)
        #expect(nav.lastDirection == 1)
        press(&nav, .previousSection)
        #expect(nav.lastDirection == -1)
        nav.focusRail(2)
        #expect(nav.lastDirection == 1)
        press(&nav, .options)  // a page opens
        #expect(nav.lastDirection == 0)
        press(&nav, .nextSection)  // page tab Gestionar
        #expect(nav.lastDirection == 1)
        nav.selectPageTab(.play)
        #expect(nav.lastDirection == -1)
    }

    @Test func lastDirectionInLibrary() {
        var nav = navigator()
        openLibrary(&nav)
        #expect(nav.lastDirection == 0)
        press(&nav, .down)  // nothing below in a 3-column grid of 3
        #expect(nav.lastDirection == 0)
        press(&nav, .right)
        #expect(nav.lastDirection == 1)
        press(&nav, .up)  // to Steam
        #expect(nav.lastDirection == -1)
        press(&nav, .down)
        #expect(nav.lastDirection == 1)
    }

    @Test func focusAfterPlayLeavesStore() {
        var nav = navigator()
        openLibrary(&nav)
        press(&nav, .right, .up)
        #expect(nav.libraryStoreFocused)
        nav.focus(itemID: "b")  // the game just played closes
        #expect(!nav.libraryStoreFocused && nav.focusedItemID == "b")
    }

    @Test func clickFocusesStore() {
        var nav = navigator()
        nav.focusStore()
        #expect(!nav.libraryStoreFocused)  // only on the Library
        openLibrary(&nav)
        nav.focusStore()
        #expect(nav.libraryStoreFocused)
        nav.focusLibrary(1)
        #expect(!nav.libraryStoreFocused && nav.focusedItemID == "b")
    }

    @Test func libraryOptionOpensLibraryAndBackReturns() {
        var nav = navigator()
        press(&nav, .right, .right)
        openLibrary(&nav)
        #expect(nav.dialog == nil)
        #expect(nav.screen == .library)
        #expect(nav.libraryIndex == 2)
        #expect(nav.focusedItemID == "c")
        press(&nav, .left)
        #expect(nav.focusedItemID == "b")
        #expect(nav.handle(.back) == nil)
        #expect(nav.screen == .home)
        #expect(nav.railIndex == 2)
        #expect(nav.focusedItemID == "c")

        var other = navigator(library: ["b", "c", "d"])
        openLibrary(&other)
        #expect(other.libraryIndex == 0)
        #expect(other.focusedItemID == "b")
    }

    @Test func libraryActions() {
        var nav = navigator()
        openLibrary(&nav)
        press(&nav, .right)
        #expect(nav.handle(.confirm) == .play("b"))
        press(&nav, .options)
        #expect(nav.page == OpenPage(itemID: "b", tab: .play, focus: .playButton, filter: .all))
        press(&nav, .back)
        #expect(nav.page == nil)
        #expect(nav.screen == .library && nav.focusedItemID == "b")
        press(&nav, .nextSection, .previousSection)
        #expect(nav.screen == .library && nav.tabIndex == 0 && nav.focusedItemID == "b")
        press(&nav, .menu)
        #expect(nav.dialog?.kind == .menu)
        press(&nav, .back)
        #expect(nav.dialog == nil && nav.screen == .library)
    }

    @Test func libraryPlayAsksAboutAntiCheat() {
        var nav = navigator(antiCheat: ["b"])
        openLibrary(&nav)
        press(&nav, .right)
        #expect(nav.handle(.confirm) == nil)
        #expect(nav.dialog?.kind == .antiCheat(itemID: "b"))
    }

    @Test func libraryGridMoves() {
        var nav = navigator(library: ["g0", "g1", "g2", "g3", "g4", "g5", "g6"])
        openLibrary(&nav)
        press(&nav, .right)
        #expect(nav.libraryIndex == 1)
        #expect(nav.focusedItemID == "g1")
        press(&nav, .down)
        #expect(nav.libraryIndex == 4)
        press(&nav, .down)
        #expect(nav.libraryIndex == 6)  // last row is shorter: land on its last item
        press(&nav, .up, .right, .right)
        #expect(nav.libraryIndex == 5)  // end of the row: doesn't wrap to the next one
        press(&nav, .up)
        #expect(nav.libraryIndex == 2)
        press(&nav, .left, .left, .left)
        #expect(nav.libraryIndex == 0)
        press(&nav, .up)
        #expect(nav.libraryStoreFocused)  // above the first row is Steam
    }

    @Test func emptyLibraryIsSafe() {
        var nav = navigator(library: [])
        openLibrary(&nav)
        press(&nav, .right, .down, .up, .left)
        #expect(nav.libraryStoreFocused)
        #expect(nav.focusedItemID == nil)
        #expect(nav.page == nil)
        #expect(nav.handle(.confirm) == .openSteam)
    }

    @Test func updateKeepsLibraryFocusOnSameItem() {
        var nav = navigator()
        openLibrary(&nav)
        press(&nav, .right)
        nav.update(tabs: Self.tabs, library: ["z", "a", "b"], antiCheat: [], steamInstalled: true)
        #expect(nav.libraryIndex == 2)
        #expect(nav.focusedItemID == "b")
        nav.update(tabs: Self.tabs, library: ["z", "a"], antiCheat: [], steamInstalled: true)
        #expect(nav.libraryIndex == 1)
    }

    // MARK: - Focus after playing

    @Test func focusAfterPlayFromLibraryStaysInLibrary() {
        var nav = navigator()
        openLibrary(&nav)
        press(&nav, .right, .right)
        #expect(nav.handle(.confirm) == .play("c"))
        nav.update(tabs: [HomeTab(genre: nil, games: ["c", "a", "b"])], library: ["a", "b", "c"],
                   antiCheat: [], steamInstalled: true)
        press(&nav, .left, .options)
        nav.focus(itemID: "c")
        #expect(nav.page == nil)
        #expect(nav.screen == .library)
        #expect(nav.libraryIndex == 2)
        #expect(nav.focusedItemID == "c")
    }

    @Test func focusAfterPlayFromOtherTabFallsBackToAll() {
        var nav = navigator()
        press(&nav, .nextSection, .right)
        nav.focus(itemID: "c")
        #expect(nav.tabIndex == 1 && nav.railIndex == 1)
        press(&nav, .options)
        nav.focus(itemID: "a")
        #expect(nav.page == nil)
        #expect(nav.screen == .home)
        #expect(nav.tabIndex == 0)
        #expect(nav.railIndex == 0)
        #expect(nav.focusedItemID == "a")
        nav.focus(itemID: "missing")
        #expect(nav.tabIndex == 0 && nav.railIndex == 0)
    }

    /// Played from its own page: the page comes back as it was left.
    @Test func focusOnOpenPageGameKeepsPage() {
        var nav = pageNavigator(unlocked: [true, false, true])
        press(&nav, .nextSection, .left, .right, .confirm)  // Logros, "Conseguidos", its first achievement
        let before = nav.page
        #expect(before?.tab == .achievements && before?.filter == .unlocked && before?.focus == .achievement(0))
        nav.focus(itemID: "a")
        #expect(nav.page == before)
        #expect(nav.focusedItemID == "a")
    }

    @Test func focusOnOtherGameClosesPage() {
        var nav = pageNavigator(unlocked: [true])
        nav.focus(itemID: "b")
        #expect(nav.page == nil)
        #expect(nav.railIndex == 1 && nav.focusedItemID == "b")
    }

    // MARK: - Clicks

    @Test func clicksFocusAndSelectTab() {
        var nav = navigator()
        nav.selectTab(2)
        #expect(nav.tabIndex == 2 && nav.railIndex == 0)
        nav.focusRail(1)
        #expect(nav.railIndex == 1 && nav.focusedItemID == "c")
        nav.focusRail(5)
        nav.selectTab(9)
        #expect(nav.tabIndex == 2 && nav.railIndex == 1)
        nav.focusLibrary(0)
        #expect(nav.focusedItemID == "c")

        press(&nav, .options)
        nav.selectTab(0)
        nav.focusRail(0)
        #expect(nav.tabIndex == 2 && nav.railIndex == 1)
        press(&nav, .back, .menu)
        nav.selectTab(0)
        nav.focusRail(0)
        #expect(nav.tabIndex == 2 && nav.railIndex == 1)

        press(&nav, .confirm)  // the menu opens on Biblioteca
        #expect(nav.screen == .library)
        nav.focusLibrary(0)
        #expect(nav.focusedItemID == "a")
        nav.focusLibrary(7)
        nav.focusRail(0)
        nav.selectTab(0)
        #expect(nav.libraryIndex == 0 && nav.tabIndex == 2)
        press(&nav, .options)
        nav.focusLibrary(1)
        #expect(nav.focusedItemID == "a")
    }

    // MARK: - Page

    /// "a"'s page, opened from Home, with achievements if given.
    func pageNavigator(antiCheat: Set<String> = [], unlocked: [Bool]? = nil) -> ConsoleNavigator {
        var nav = navigator(antiCheat: antiCheat)
        press(&nav, .options)
        if let unlocked { nav.setPageAchievements(itemID: "a", unlocked: unlocked) }
        return nav
    }

    @Test func menuOpensFromPageAndBackReturnsToPage() {
        var nav = pageNavigator(unlocked: [true, false])
        press(&nav, .nextSection, .right)
        let before = nav.page
        press(&nav, .menu)
        #expect(nav.dialog?.kind == .menu)
        #expect(nav.page == before)
        press(&nav, .back)
        #expect(nav.dialog == nil)
        #expect(nav.page == before)
    }

    @Test func libraryFromPageMenuClosesPage() {
        var nav = pageNavigator()
        press(&nav, .menu, .right)
        #expect(nav.handle(.confirm) == nil)
        #expect(nav.page == nil)
        #expect(nav.screen == .library)
        #expect(nav.focusedItemID == "a")
    }

    @Test func pageOpensOnPlayButtonInPlayTab() {
        var nav = navigator()
        press(&nav, .right, .options)
        #expect(nav.page == OpenPage(itemID: "b", tab: .play, focus: .playButton, filter: .all))
        #expect(nav.pageTabs == [.play, .manage])

        // Reopening forgets the last page's tab, focus and achievements.
        nav.setPageAchievements(itemID: "b", unlocked: [true, false])
        press(&nav, .nextSection, .left, .right, .confirm)
        #expect(nav.page?.filter == .unlocked)
        press(&nav, .back, .options)
        #expect(nav.page == OpenPage(itemID: "b", tab: .play, focus: .playButton, filter: .all))
        #expect(nav.pageTabs == [.play, .manage])
        #expect(navigator().pageTabs == [])
    }

    @Test func playTabLeftDoesNothing() {
        var nav = pageNavigator(unlocked: [true])
        press(&nav, .left, .up, .down, .right)
        #expect(nav.page?.tab == .play)
        #expect(nav.page?.focus == .playButton)
    }

    @Test func achievementsTabNeedsAchievements() {
        var nav = pageNavigator()
        #expect(nav.pageTabs == [.play, .manage])
        press(&nav, .nextSection)
        #expect(nav.page?.tab == .manage)

        press(&nav, .previousSection)
        nav.setPageAchievements(itemID: "a", unlocked: [true, false, true])
        #expect(nav.pageTabs == [.play, .achievements, .manage])
        press(&nav, .nextSection)
        #expect(nav.page?.tab == .achievements)

        nav.setPageAchievements(itemID: "a", unlocked: nil)
        #expect(nav.pageTabs == [.play, .manage])
        nav.setPageAchievements(itemID: "a", unlocked: [])
        #expect(nav.pageTabs == [.play, .manage])
    }

    @Test func tabSwitchKeepsPlayButtonOrGoesToFirstLeft() {
        var nav = pageNavigator(unlocked: [true, false, true])
        press(&nav, .nextSection)
        #expect(nav.page?.tab == .achievements)
        #expect(nav.page?.focus == .playButton)
        press(&nav, .nextSection, .left, .down)
        #expect(nav.page?.tab == .manage)
        #expect(nav.page?.focus == .option(.files))

        press(&nav, .previousSection)
        #expect(nav.page?.tab == .achievements)
        #expect(nav.page?.focus == .filter(.all))

        var toPlay = nav
        press(&toPlay, .previousSection)
        #expect(toPlay.page?.tab == .play)
        #expect(toPlay.page?.focus == .playButton)  // nothing to focus on the left
        press(&toPlay, .previousSection)
        #expect(toPlay.page?.tab == .play)  // doesn't wrap

        press(&nav, .nextSection)
        #expect(nav.page?.tab == .manage)
        #expect(nav.page?.focus == .option(.favorite))
        press(&nav, .nextSection)
        #expect(nav.page?.tab == .manage)  // doesn't wrap
        #expect(nav.page?.focus == .option(.favorite))
    }

    @Test func achievementGridMoves() {
        var nav = pageNavigator(unlocked: [true, true, false, false, false])
        press(&nav, .nextSection, .left)
        #expect(nav.page?.focus == .filter(.all))
        press(&nav, .down)
        #expect(nav.page?.focus == .achievement(0))
        #expect(nav.handle(.confirm) == nil)
        #expect(nav.page?.focus == .achievement(0))
        press(&nav, .right)
        #expect(nav.page?.focus == .achievement(1))
        press(&nav, .right)
        #expect(nav.page?.focus == .playButton)
        press(&nav, .left)
        #expect(nav.page?.focus == .achievement(1))

        press(&nav, .down)
        #expect(nav.page?.focus == .achievement(3))
        press(&nav, .down)
        #expect(nav.page?.focus == .achievement(3))  // there is no 5th
        press(&nav, .left, .left)
        #expect(nav.page?.focus == .achievement(2))  // first column: ← stops
        press(&nav, .down, .right)
        #expect(nav.page?.focus == .playButton)  // the odd last one has no right neighbour
        press(&nav, .left)
        #expect(nav.page?.focus == .achievement(4))

        press(&nav, .up, .up)
        #expect(nav.page?.focus == .achievement(0))
        press(&nav, .up)
        #expect(nav.page?.focus == .filter(.all))
        press(&nav, .up)
        #expect(nav.page?.focus == .filter(.all))
    }

    @Test func filterRowMovesAndApplies() {
        var nav = pageNavigator(unlocked: [false, true, false])
        press(&nav, .nextSection, .left, .left)
        #expect(nav.page?.focus == .filter(.all))
        press(&nav, .right)
        #expect(nav.page?.focus == .filter(.unlocked))
        #expect(nav.page?.filter == .all)  // moving doesn't apply
        press(&nav, .right)
        #expect(nav.page?.focus == .filter(.locked))
        press(&nav, .right)
        #expect(nav.page?.focus == .playButton)
        press(&nav, .left, .left)
        #expect(nav.page?.focus == .filter(.unlocked))

        #expect(nav.handle(.confirm) == nil)
        #expect(nav.page?.filter == .unlocked)
        #expect(nav.page?.focus == .achievement(0))
        press(&nav, .down)
        #expect(nav.page?.focus == .achievement(0))  // one unlocked: nothing below
        press(&nav, .up, .down)
        #expect(nav.page?.focus == .achievement(0))

        // The filter stays while the page is open.
        press(&nav, .nextSection, .previousSection)
        #expect(nav.page?.focus == .filter(.unlocked))

        var none = pageNavigator(unlocked: [false, false])
        press(&none, .nextSection, .left, .right, .confirm)
        #expect(none.page?.filter == .unlocked)
        #expect(none.page?.focus == .filter(.unlocked))
        press(&none, .down)
        #expect(none.page?.focus == .filter(.unlocked))
    }

    @Test func manageOptionsAndCommands() {
        var nav = pageNavigator()
        press(&nav, .nextSection, .left, .up)
        #expect(nav.page?.focus == .option(.favorite))
        #expect(nav.handle(.confirm) == .toggleFavorite("a"))
        press(&nav, .down)
        #expect(nav.page?.focus == .option(.files))
        #expect(nav.handle(.confirm) == .revealFiles("a"))
        press(&nav, .down, .down)
        #expect(nav.page?.focus == .option(.uninstall))
        #expect(nav.handle(.confirm) == .uninstall("a"))
        press(&nav, .right)
        #expect(nav.page?.focus == .playButton)
        press(&nav, .up, .down, .right)
        #expect(nav.page?.focus == .playButton)
        press(&nav, .left)
        #expect(nav.page?.focus == .option(.uninstall))
    }

    @Test func playButtonConfirmPlays() {
        var nav = pageNavigator()
        #expect(nav.handle(.confirm) == .play("a"))

        var guarded = pageNavigator(antiCheat: ["a"])
        #expect(guarded.handle(.confirm) == nil)
        #expect(guarded.dialog?.kind == .antiCheat(itemID: "a"))
        #expect(guarded.handle(.confirm) == .forcePlay("a"))

        // B closes the page from anywhere, back to the same game.
        var library = navigator()
        openLibrary(&library)
        press(&library, .right, .options)
        library.setPageAchievements(itemID: "b", unlocked: [true, true])
        press(&library, .nextSection, .left, .down, .right)
        #expect(library.page?.focus == .achievement(1))
        #expect(library.handle(.back) == nil)
        #expect(library.page == nil)
        #expect(library.screen == .library)
        #expect(library.focusedItemID == "b")
    }

    @Test func achievementFocusClampsWhenListShrinks() {
        var nav = pageNavigator(unlocked: [true, true, true, true, true])
        press(&nav, .nextSection, .left, .down, .down, .down)
        #expect(nav.page?.focus == .achievement(4))
        nav.setPageAchievements(itemID: "a", unlocked: [true, false])
        #expect(nav.page?.focus == .achievement(1))

        // The remembered left focus clamps too.
        press(&nav, .right)
        #expect(nav.page?.focus == .playButton)
        nav.setPageAchievements(itemID: "a", unlocked: [true])
        press(&nav, .left)
        #expect(nav.page?.focus == .achievement(0))

        // An emptied filtered list leaves the focus on its filter.
        press(&nav, .up, .right, .confirm)
        #expect(nav.page?.focus == .achievement(0))
        nav.setPageAchievements(itemID: "a", unlocked: [false, false])
        #expect(nav.page?.focus == .filter(.unlocked))
    }

    @Test func achievementsTabVanishesWhileOpen() {
        var nav = pageNavigator(unlocked: [true])
        press(&nav, .nextSection, .left, .down)
        #expect(nav.page?.focus == .achievement(0))
        nav.setPageAchievements(itemID: "a", unlocked: nil)
        #expect(nav.page?.tab == .play)
        #expect(nav.page?.focus == .playButton)

        var manage = pageNavigator(unlocked: [true])
        press(&manage, .nextSection, .nextSection, .left)
        manage.setPageAchievements(itemID: "a", unlocked: nil)
        #expect(manage.page?.tab == .manage)
        #expect(manage.page?.focus == .option(.favorite))
    }

    @Test func staleAchievementsForOtherGameIgnored() {
        var nav = pageNavigator()
        nav.setPageAchievements(itemID: "b", unlocked: [true])
        #expect(nav.pageTabs == [.play, .manage])

        var known = pageNavigator(unlocked: [true])
        known.setPageAchievements(itemID: "b", unlocked: nil)
        #expect(known.pageTabs == [.play, .achievements, .manage])

        var closed = navigator()
        closed.setPageAchievements(itemID: "a", unlocked: [true])
        press(&closed, .options)
        #expect(closed.pageTabs == [.play, .manage])
    }

    @Test func clickFocusesPageControlsAndTabs() {
        var nav = navigator()
        nav.focusPage(.option(.uninstall))
        nav.selectPageTab(.manage)
        #expect(nav.page == nil)

        press(&nav, .options)
        nav.focusPage(.option(.uninstall))
        #expect(nav.page?.focus == .playButton)  // not on this tab
        nav.selectPageTab(.achievements)
        #expect(nav.page?.tab == .play)  // no achievements
        nav.selectPageTab(.manage)
        #expect(nav.page?.tab == .manage)
        #expect(nav.page?.focus == .playButton)
        nav.focusPage(.option(.uninstall))
        #expect(nav.page?.focus == .option(.uninstall))
        nav.focusPage(.filter(.all))
        #expect(nav.page?.focus == .option(.uninstall))
        nav.focusPage(.playButton)
        press(&nav, .left)
        #expect(nav.page?.focus == .option(.uninstall))

        nav.setPageAchievements(itemID: "a", unlocked: [true, false, true])
        nav.selectPageTab(.achievements)
        #expect(nav.page?.tab == .achievements)
        #expect(nav.page?.focus == .filter(.all))
        nav.focusPage(.achievement(2))
        #expect(nav.page?.focus == .achievement(2))
        nav.focusPage(.achievement(3))
        #expect(nav.page?.focus == .achievement(2))
        nav.focusPage(.filter(.locked))
        #expect(nav.page?.focus == .filter(.locked))
        #expect(nav.page?.filter == .all)

        nav.present(.menu)
        nav.focusPage(.playButton)
        nav.selectPageTab(.play)
        #expect(nav.page?.tab == .achievements)
        #expect(nav.page?.focus == .filter(.locked))
    }

    // MARK: - Dialogs

    @Test func clickFocusesDialogOption() {
        var nav = navigator()
        nav.focusDialog(1)
        #expect(nav.dialog == nil)
        press(&nav, .menu)
        nav.focusDialog(2)
        #expect(nav.dialog?.focused == 2)
        nav.focusDialog(3)
        #expect(nav.dialog?.focused == 2)
        #expect(press(&nav, .confirm) == .quit)
    }

    @Test func dialogFocusClampsAndBackCloses() {
        var nav = navigator()
        press(&nav, .menu, .left, .left, .left)
        #expect(nav.dialog?.focused == 0)
        press(&nav, .right, .right, .right, .right, .right)
        #expect(nav.dialog?.focused == 2)
        press(&nav, .back)
        #expect(nav.dialog == nil)
    }

    @Test func openingDialogBackDismisses() {
        var nav = navigator()
        nav.present(.opening(itemID: "a"))
        #expect(nav.dialog?.options == [.back])
        #expect(nav.handle(.back) == .dismissOpening)
        #expect(nav.dialog == nil)
        nav.present(.opening(itemID: "a"))
        #expect(nav.handle(.confirm) == .dismissOpening)
    }

    @Test func confirmWhileOpeningIsIgnored() {
        var nav = navigator()
        #expect(nav.handle(.confirm) == .play("a"))
        nav.present(.opening(itemID: "a"))
        for action in [ConsoleAction.options, .menu, .left, .right, .up, .down, .nextSection] {
            #expect(nav.handle(action) == nil)
        }
        #expect(nav.dialog?.kind == .opening(itemID: "a"))
    }

    @Test func openFailedDialog() {
        var nav = navigator()
        nav.present(.openFailed(itemID: "a"))
        #expect(nav.dialog?.options == [.openSteam, .back])
        #expect(nav.handle(.confirm) == .openSteam)
        nav.present(.openFailed(itemID: "a"))
        #expect(press(&nav, .down, .confirm) == nil)
        #expect(nav.dialog == nil)
    }

    @Test func foreignSteamDialog() {
        var nav = navigator()
        nav.present(.foreignSteam(itemID: "a"))
        #expect(nav.dialog?.options == [.restartSteam, .playAnyway])
        #expect(nav.handle(.confirm) == .restartSteamAndPlay("a"))
        nav.present(.foreignSteam(itemID: "a"))
        #expect(press(&nav, .down, .confirm) == .forcePlay("a"))
    }

    @Test func closeSteamWhileDownloadingDialog() {
        var nav = navigator()
        nav.present(.closeSteamWhileDownloading)
        #expect(nav.dialog?.options == [.closeAnyway, .cancel])
        #expect(nav.handle(.confirm) == .closeSteam)
    }

    // MARK: - Mac Steam

    @Test func macTileSitsRightOfSteam() {
        var nav = navigator(macSteamInstalled: true)
        openLibrary(&nav)
        nav.focusStore()
        #expect(nav.libraryStore == .windows)
        _ = nav.handle(.right)
        #expect(nav.libraryStore == .mac)
        #expect(nav.lastDirection == 1)
        #expect(nav.handle(.confirm) == .openMacSteam)
        _ = nav.handle(.left)
        #expect(nav.libraryStore == .windows)
        #expect(nav.lastDirection == -1)
        _ = nav.handle(.right); _ = nav.handle(.down)
        #expect(nav.libraryStore == nil)
        #expect(nav.libraryIndex == 0)
    }

    @Test func noMacTileWithoutMacSteam() {
        var nav = navigator()
        openLibrary(&nav); nav.focusStore()
        _ = nav.handle(.right)
        // Right of Steam is the installer cover, not Steam (Mac).
        #expect(nav.libraryStore == nil)
        #expect(nav.libraryAddFocused)
    }

    @Test func macStoreOptionsOpenAndCloseMacSteam() {
        var nav = navigator(macSteamInstalled: true)
        openLibrary(&nav); nav.focusStore(); _ = nav.handle(.right)
        _ = nav.handle(.options)
        #expect(nav.dialog?.kind == .storeOptions(.mac))
        #expect(nav.handle(.confirm) == .openMacSteam)
        _ = nav.handle(.options); _ = nav.handle(.down)
        #expect(nav.handle(.confirm) == .closeMacSteam)
    }

    @Test func macStoreGoneMovesFocusAndClosesMenu() {
        var nav = navigator(macSteamInstalled: true)
        openLibrary(&nav); nav.focusStore(); _ = nav.handle(.right); _ = nav.handle(.options)
        nav.update(tabs: Self.tabs, library: ["a", "b", "c"], antiCheat: [], steamInstalled: true, macSteamInstalled: false)
        #expect(nav.libraryStore == .windows)
        #expect(nav.dialog == nil)
    }

    @Test func failedMacGameOffersMacSteam() {
        var nav = navigator(macGames: ["a"])
        nav.present(.openFailed(itemID: "a"))
        #expect(nav.handle(.confirm) == .openMacSteam)
        nav.present(.openFailed(itemID: "b"))
        #expect(nav.handle(.confirm) == .openSteam)
    }

    @Test func switchCopyOptionOnlyForGamesInBothSteams() {
        var nav = navigator(withOtherCopy: ["a"])
        _ = nav.handle(.options)                    // page of "a"
        #expect(nav.page?.options == [.favorite, .files, .switchCopy, .uninstall])
        nav.selectPageTab(.manage)
        nav.focusPage(.option(.files)); _ = nav.handle(.down)
        #expect(nav.page?.focus == .option(.switchCopy))
        #expect(nav.handle(.confirm) == .switchCopy("a"))
        _ = nav.handle(.back); _ = nav.handle(.right); _ = nav.handle(.options)   // page of "b"
        #expect(nav.page?.options == [.favorite, .files, .uninstall])
        nav.selectPageTab(.manage)
        nav.focusPage(.option(.files)); _ = nav.handle(.down)
        #expect(nav.page?.focus == .option(.uninstall))
        #expect(!(nav.page?.canFocus(.option(.switchCopy)) ?? true))
    }

    @Test func followKeepsThePageOnTheGame() {
        var nav = navigator(withOtherCopy: ["a"])
        _ = nav.handle(.options); nav.selectPageTab(.manage)
        nav.follow(itemID: "a", to: "a2")
        nav.update(tabs: [HomeTab(genre: nil, games: ["a2", "b", "c"])], library: ["a2", "b", "c"], antiCheat: [],
                   steamInstalled: true, withOtherCopy: ["a2"])
        #expect(nav.page?.itemID == "a2")
        #expect(nav.page?.tab == .manage)
        #expect(nav.page?.options.contains(.switchCopy) == true)
    }

    // MARK: - Mac apps

    @Test func macAppPageOffersHideInsteadOfUninstall() {
        var nav = navigator(macGames: ["a"], macApps: ["a"])
        _ = nav.handle(.options)
        #expect(nav.page?.options == [.favorite, .files, .hide])
        nav.selectPageTab(.manage)
        nav.focusPage(.option(.files)); _ = nav.handle(.down)
        #expect(nav.page?.focus == .option(.hide))
        _ = nav.handle(.down)
        #expect(nav.page?.focus == .option(.hide))
        #expect(nav.handle(.confirm) == .toggleHidden("a"))
    }

    @Test func steamPagesKeepTheirOptions() {
        var nav = navigator(macApps: ["b"])
        _ = nav.handle(.options)
        #expect(nav.page?.options == [.favorite, .files, .uninstall])
    }

    /// Hiding takes the game out of Home but its page, where it can be shown again, stays.
    @Test func aHiddenGamesPageStaysOpen() {
        var nav = navigator(macApps: ["a"])
        _ = nav.handle(.options)
        nav.update(tabs: [HomeTab(genre: nil, games: ["b", "c"])], library: ["b", "c", "a"], antiCheat: [],
                   steamInstalled: true, macApps: ["a"])
        #expect(nav.page?.itemID == "a")
        #expect(nav.page?.options == [.favorite, .files, .hide])
    }

    @Test func failedMacAppOnlyOffersBack() {
        var nav = navigator(macGames: ["a"], macApps: ["a"])
        nav.present(.openFailed(itemID: "a"))
        #expect(nav.dialog?.options == [.back])
        #expect(nav.handle(.confirm) == nil)
        #expect(nav.dialog == nil)
    }
}
