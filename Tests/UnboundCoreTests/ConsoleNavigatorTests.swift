import Testing
@testable import UnboundCore

@Suite struct ConsoleNavigatorTests {
    func navigator(antiCheat: Set<String> = [], steamInstalled: Bool = true, grid: [String] = ["a", "b", "c"]) -> ConsoleNavigator {
        var nav = ConsoleNavigator()
        nav.update(rail: [.game("a"), .game("b"), .game("c"), .steam], grid: grid, antiCheat: antiCheat, steamInstalled: steamInstalled)
        return nav
    }

    @discardableResult
    func press(_ nav: inout ConsoleNavigator, _ actions: ConsoleAction...) -> ConsoleCommand? {
        var last: ConsoleCommand?
        for a in actions { last = nav.handle(a) }
        return last
    }

    @Test func startsOnFirstGame() {
        let nav = navigator()
        #expect(nav.section == .home)
        #expect(nav.homeFocus == .rail(0))
        #expect(nav.focusedItemID == "a")
    }

    @Test func railMovesAndClamps() {
        var nav = navigator()
        press(&nav, .right, .right, .right, .right, .right)
        #expect(nav.homeFocus == .rail(3))
        #expect(nav.focusedItemID == nil)
        press(&nav, .left, .left, .left, .left, .left)
        #expect(nav.homeFocus == .rail(0))
    }

    @Test func confirmOnGamePlays() {
        var nav = navigator()
        #expect(nav.handle(.confirm) == .play("a"))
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

    @Test func confirmOnSteamCard() {
        var nav = navigator()
        press(&nav, .right, .right, .right)
        #expect(nav.handle(.confirm) == .openSteam)
        var missing = navigator(steamInstalled: false)
        missing.update(rail: [.steam], grid: [], antiCheat: [], steamInstalled: false)
        #expect(missing.handle(.confirm) == .installSteam)
    }

    @Test func downGoesToButtonsUpReturns() {
        var nav = navigator()
        press(&nav, .down)
        #expect(nav.homeFocus == .play)
        #expect(nav.focusedItemID == "a")
        press(&nav, .right)
        #expect(nav.homeFocus == .more)
        press(&nav, .up)
        #expect(nav.homeFocus == .rail(0))
    }

    @Test func buttonsRememberWhichGame() {
        var nav = navigator()
        press(&nav, .right, .down)
        #expect(nav.handle(.confirm) == .play("b"))
        press(&nav, .up)
        #expect(nav.homeFocus == .rail(1))
    }

    @Test func downFromSteamCardDoesNothing() {
        var nav = navigator()
        press(&nav, .right, .right, .right, .down)
        #expect(nav.homeFocus == .rail(3))
    }

    @Test func optionsOpensPageAndBackReturnsToSameGame() {
        var nav = navigator()
        press(&nav, .right, .options)
        #expect(nav.page == OpenPage(itemID: "b", focus: .play))
        #expect(nav.focusedItemID == "b")
        press(&nav, .back)
        #expect(nav.page == nil)
        #expect(nav.homeFocus == .rail(1))
    }

    @Test func optionsOnSteamCardDoesNothing() {
        var nav = navigator()
        press(&nav, .right, .right, .right, .options)
        #expect(nav.page == nil)
    }

    @Test func confirmOnMoreOpensPage() {
        var nav = navigator()
        press(&nav, .down, .right, .confirm)
        #expect(nav.page?.itemID == "a")
    }

    @Test func pageNavigation() {
        var nav = navigator()
        press(&nav, .right, .options, .left)
        #expect(nav.page?.focus == .option(0))
        press(&nav, .down, .down, .down)
        #expect(nav.page?.focus == .option(2))
        press(&nav, .right)
        #expect(nav.page?.focus == .play)
        press(&nav, .left, .down)
        #expect(nav.page?.focus == .option(1))
        #expect(nav.handle(.confirm) == .revealFiles("b"))
        press(&nav, .up)
        #expect(nav.handle(.confirm) == .toggleFavorite("b"))
        press(&nav, .down, .down)
        #expect(nav.handle(.confirm) == .uninstall("b"))
        press(&nav, .right)
        #expect(nav.handle(.confirm) == .play("b"))
    }

    @Test func pagePlayAsksAboutAntiCheatToo() {
        var nav = navigator(antiCheat: ["a"])
        press(&nav, .options)
        #expect(nav.handle(.confirm) == nil)
        #expect(nav.dialog?.kind == .antiCheat(itemID: "a"))
    }

    @Test func sectionsDontWrap() {
        var nav = navigator()
        press(&nav, .previousSection)
        #expect(nav.section == .home)
        press(&nav, .nextSection, .nextSection, .nextSection)
        #expect(nav.section == .add)
        press(&nav, .previousSection)
        #expect(nav.section == .games)
    }

    @Test func selectJumpsToSectionButNotOverPageOrDialog() {
        var nav = navigator()
        nav.select(.add)
        #expect(nav.section == .add)
        nav.select(.home)
        press(&nav, .options)
        nav.select(.games)
        #expect(nav.section == .home)
        press(&nav, .back, .menu)
        nav.select(.games)
        #expect(nav.section == .home)
    }

    @Test func clickFocusesRailAndButtons() {
        var nav = navigator()
        nav.focusHome(.rail(2))
        #expect(nav.homeFocus == .rail(2))
        #expect(nav.focusedItemID == "c")
        nav.focusHome(.more)
        #expect(nav.homeFocus == .more)
        #expect(nav.focusedItemID == "c")
        nav.focusHome(.rail(3))
        nav.focusHome(.play)
        #expect(nav.homeFocus == .rail(3))
        nav.focusHome(.rail(9))
        #expect(nav.homeFocus == .rail(3))
        press(&nav, .menu)
        nav.focusHome(.rail(0))
        #expect(nav.homeFocus == .rail(3))
    }

    @Test func clickFocusesPageControls() {
        var nav = navigator()
        nav.focusPage(.option(2))
        #expect(nav.page == nil)
        press(&nav, .options)
        nav.focusPage(.option(2))
        #expect(nav.page?.focus == .option(2))
        nav.focusPage(.option(7))
        #expect(nav.page?.focus == .option(2))
        nav.focusPage(.play)
        #expect(nav.page?.focus == .play)
    }

    @Test func clickFocusesGridCell() {
        var nav = navigator()
        nav.select(.games)
        nav.focusGrid(2)
        #expect(nav.focusedItemID == "c")
        nav.focusGrid(5)
        #expect(nav.focusedItemID == "c")
        press(&nav, .options)
        nav.focusGrid(0)
        #expect(nav.focusedItemID == "c")
    }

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

    @Test func sectionsIgnoredWhilePageOrDialogOpen() {
        var nav = navigator()
        press(&nav, .options, .nextSection)
        #expect(nav.section == .home)
        press(&nav, .back, .menu, .nextSection)
        #expect(nav.section == .home)
    }

    @Test func gridMovesByColumns() {
        var nav = navigator(grid: ["g0", "g1", "g2", "g3", "g4", "g5", "g6"])
        nav.setGridColumns(3)
        press(&nav, .nextSection, .right)
        #expect(nav.gridIndex == 1)
        #expect(nav.focusedItemID == "g1")
        press(&nav, .down)
        #expect(nav.gridIndex == 4)
        press(&nav, .down)
        #expect(nav.gridIndex == 6)
        press(&nav, .up, .right, .right)
        #expect(nav.gridIndex == 5)  // end of the row: doesn't wrap to the next one
        #expect(nav.handle(.confirm) == .play("g5"))
        press(&nav, .options)
        #expect(nav.page?.itemID == "g5")
        press(&nav, .back)
        #expect(nav.section == .games && nav.gridIndex == 5)
    }

    @Test func emptyGridIsSafe() {
        var nav = navigator(grid: [])
        press(&nav, .nextSection, .right, .down)
        #expect(nav.handle(.confirm) == nil)
        #expect(nav.focusedItemID == nil)
    }

    @Test func addSectionConfirm() {
        var nav = navigator()
        press(&nav, .nextSection, .nextSection)
        #expect(nav.handle(.confirm) == .openSteam)
        nav.update(rail: [.steam], grid: [], antiCheat: [], steamInstalled: false)
        #expect(nav.handle(.confirm) == .installSteam)
    }

    @Test func menuDialog() {
        var nav = navigator()
        press(&nav, .menu)
        #expect(nav.dialog?.kind == .menu)
        #expect(nav.dialog?.options == [.openSteam, .closeSteam, .quit])
        #expect(press(&nav, .down, .down, .confirm) == .quit)
        press(&nav, .menu, .back)
        #expect(nav.dialog == nil)
        press(&nav, .menu)
        #expect(nav.handle(.confirm) == .openSteam)
        press(&nav, .menu, .down)
        #expect(nav.handle(.confirm) == .closeSteam)
    }

    @Test func dialogFocusClamps() {
        var nav = navigator()
        press(&nav, .menu, .up, .down, .down, .down, .down)
        #expect(nav.dialog?.focused == 2)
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

    @Test func updateKeepsFocusOnSameItem() {
        var nav = navigator()
        press(&nav, .right)
        nav.update(rail: [.game("z"), .game("a"), .game("b"), .steam], grid: ["z", "a", "b"], antiCheat: [], steamInstalled: true)
        #expect(nav.homeFocus == .rail(2))
        #expect(nav.focusedItemID == "b")
    }

    @Test func updateKeepsGridFocusOnSameItem() {
        var nav = navigator()
        nav.setGridColumns(3)
        press(&nav, .nextSection, .right)
        nav.update(rail: [.steam], grid: ["z", "a", "b"], antiCheat: [], steamInstalled: true)
        #expect(nav.gridIndex == 2)
    }

    @Test func updateClampsWhenFocusedItemDisappears() {
        var nav = navigator()
        press(&nav, .right, .right, .options)
        #expect(nav.page?.itemID == "c")
        nav.update(rail: [.game("a"), .steam], grid: ["a"], antiCheat: [], steamInstalled: true)
        #expect(nav.homeFocus == .rail(1))
        #expect(nav.page == nil)
    }

    @Test func updateKeepsButtonsFocusWhileGameRemains() {
        var nav = navigator()
        press(&nav, .right, .down)
        nav.update(rail: [.game("b"), .game("a"), .steam], grid: ["a", "b"], antiCheat: [], steamInstalled: true)
        #expect(nav.homeFocus == .play)
        #expect(nav.focusedItemID == "b")
    }

    @Test func focusGameMovesFocusToIt() {
        var nav = navigator()
        nav.focus(itemID: "c")
        #expect(nav.section == .home && nav.homeFocus == .rail(2))
    }

    @Test func emptyLibraryFocusesSteamCard() {
        var nav = ConsoleNavigator()
        nav.update(rail: [.steam], grid: [], antiCheat: [], steamInstalled: true)
        #expect(nav.homeFocus == .rail(0))
        #expect(nav.focusedItemID == nil)
        press(&nav, .down, .options)
        #expect(nav.homeFocus == .rail(0))
        #expect(nav.page == nil)
    }
}

extension ConsoleNavigatorTests {
    /// A game appearing ahead of a focused "Abrir Steam" card must not steal focus (review #5).
    @Test func updateKeepsFocusOnSteamCard() {
        var nav = navigator()
        press(&nav, .right, .right, .right)
        #expect(nav.homeFocus == .rail(3))
        nav.update(rail: [.game("a"), .game("b"), .game("new"), .game("c"), .steam],
                   grid: ["a", "b", "new", "c"], antiCheat: [], steamInstalled: true)
        #expect(nav.homeFocus == .rail(4))
        #expect(nav.focusedItemID == nil)
    }
}
