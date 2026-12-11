import Foundation
import Testing
@testable import UnboundCore

@Suite struct WindowsGameNavigationTests {
    let helper = ConsoleNavigatorTests()

    func navigator(macSteam: Bool = false, library: [String] = ["a", "b", "w"],
                   windowsGames: Set<String> = ["w"]) -> ConsoleNavigator {
        var nav = ConsoleNavigator()
        nav.update(tabs: [HomeTab(genre: nil, games: library)], library: library, antiCheat: [], steamInstalled: true,
                   macSteamInstalled: macSteam, windowsGames: windowsGames)
        nav.setLibraryColumns(3)
        return nav
    }

    func inLibrary(_ nav: inout ConsoleNavigator) {
        helper.openLibrary(&nav)
    }

    static let installers = [
        InstallerFile(url: URL(filePath: "/d/setup_a.exe"), name: "A", bytes: 1, modified: .now),
        InstallerFile(url: URL(filePath: "/d/setup_b.exe"), name: "B", bytes: 2, modified: .now),
    ]

    // MARK: - The add tile

    @Test func theAddTileSitsRightOfSteam() {
        var nav = navigator()
        inLibrary(&nav)
        helper.press(&nav, .up)
        #expect(nav.libraryStore == .windows)
        helper.press(&nav, .right)
        #expect(nav.libraryAddFocused)
        #expect(nav.libraryStore == nil)
        #expect(nav.libraryStoreFocused)
        #expect(nav.focusedItemID == nil)
        #expect(nav.lastDirection == 1)
        helper.press(&nav, .right)
        #expect(nav.libraryAddFocused)
        helper.press(&nav, .left)
        #expect(nav.libraryStore == .windows && !nav.libraryAddFocused)
    }

    @Test func theAddTileSitsRightOfMacSteamWhenItIsThere() {
        var nav = navigator(macSteam: true)
        inLibrary(&nav)
        helper.press(&nav, .up, .right)
        #expect(nav.libraryStore == .mac)
        helper.press(&nav, .right)
        #expect(nav.libraryAddFocused)
        helper.press(&nav, .left)
        #expect(nav.libraryStore == .mac)
    }

    @Test func downFromTheAddTileGoesToTheFirstGame() {
        var nav = navigator()
        inLibrary(&nav)
        helper.press(&nav, .up, .right, .down)
        #expect(!nav.libraryStoreFocused)
        #expect(nav.focusedItemID == "a")
    }

    @Test func confirmingTheAddTileAsksForInstallers() {
        var nav = navigator()
        inLibrary(&nav)
        #expect(helper.press(&nav, .up, .right, .confirm) == .addGame)
        #expect(helper.press(&nav, .options) == nil)
        #expect(nav.dialog == nil)
    }

    @Test func clickingTheAddTileFocusesIt() {
        var nav = navigator()
        inLibrary(&nav)
        nav.focusAddTile()
        #expect(nav.libraryAddFocused)
        nav.focusLibrary(1)
        #expect(!nav.libraryAddFocused && nav.focusedItemID == "b")
        nav.focusAddTile()
        nav.focusStore(.windows)
        #expect(!nav.libraryAddFocused && nav.libraryStore == .windows)
    }

    @Test func reopeningTheLibraryLeavesTheAddTile() {
        var nav = navigator()
        inLibrary(&nav)
        helper.press(&nav, .up, .right, .back)
        inLibrary(&nav)
        #expect(!nav.libraryAddFocused)
    }

    // MARK: - The installers panel

    @Test func theInstallersPanelListsThemThenAnotherFileAndCancel() {
        var nav = navigator()
        nav.present(.addGame(Self.installers))
        #expect(nav.dialog?.options == [.installer(0), .installer(1), .chooseFile, .cancel])
        #expect(helper.press(&nav, .down, .confirm) == .install(URL(filePath: "/d/setup_b.exe")))
        #expect(nav.dialog == nil)
    }

    @Test func anotherFileOpensThePicker() {
        var nav = navigator()
        nav.present(.addGame([]))
        #expect(nav.dialog?.options == [.chooseFile, .cancel])
        #expect(helper.press(&nav, .confirm) == .chooseInstallerFile)
    }

    // MARK: - Page

    @Test func uninstallingAWindowsGameAsksFirst() {
        var nav = navigator()
        inLibrary(&nav)
        helper.press(&nav, .right, .right, .options, .nextSection, .left)
        #expect(nav.page?.options == [.favorite, .files, .uninstall])
        helper.press(&nav, .down, .down)
        #expect(nav.page?.focus == .option(.uninstall))
        #expect(helper.press(&nav, .confirm) == nil)
        #expect(nav.dialog?.kind == .confirmUninstall(itemID: "w"))
        #expect(nav.dialog?.options == [.uninstall, .cancel])
        #expect(nav.dialog?.focused == 1)
        #expect(helper.press(&nav, .confirm) == nil)
        #expect(nav.dialog == nil)
        helper.press(&nav, .confirm)
        #expect(helper.press(&nav, .up, .confirm) == .uninstall("w"))
    }

    @Test func aSteamGameStillUninstallsThroughSteam() {
        var nav = navigator()
        inLibrary(&nav)
        helper.press(&nav, .options, .nextSection, .left, .down, .down)
        #expect(helper.press(&nav, .confirm) == .uninstall("a"))
    }

    @Test func aWindowsGameThatDidNotOpenOnlyGoesBack() {
        var nav = navigator()
        nav.present(.openFailed(itemID: "w"))
        #expect(nav.dialog?.options == [.back])
    }
}

@Suite struct GameInstallScreenTests {
    static let choice = PendingGameChoice(bottleID: "b", name: "X", candidates: [
        GameCandidate(exe: "Games/X/a.exe", bytes: 9), GameCandidate(exe: "Games/X/b.exe", bytes: 1),
    ])

    @Test func whileWorkingOnlyCancelDoesAnything() {
        var screen = GameInstallScreen.working(name: "X", step: .creatingBottle)
        #expect(screen.handle(.back) == nil)
        #expect(screen.handle(.down) == nil)
        #expect(screen.handle(.confirm) == .cancel)
    }

    @Test func choosingMovesThroughTheProgramsAndCancel() {
        var screen = GameInstallScreen.choosing(Self.choice, focused: 0)
        #expect(screen.handle(.up) == nil)
        #expect(screen == .choosing(Self.choice, focused: 0))
        _ = screen.handle(.down)
        #expect(screen.handle(.confirm) == .choose(Self.choice.candidates[1]))
        _ = screen.handle(.down)
        _ = screen.handle(.down)
        #expect(screen == .choosing(Self.choice, focused: 2))
        #expect(screen.handle(.confirm) == .cancel)
        #expect(screen.handle(.back) == .cancel)
    }

    @Test func aClickFocusesAProgram() {
        var screen = GameInstallScreen.choosing(Self.choice, focused: 0)
        screen.focus(2)
        #expect(screen == .choosing(Self.choice, focused: 2))
        screen.focus(7)
        #expect(screen == .choosing(Self.choice, focused: 2))
    }

    @Test func aFailureCloses() {
        var screen = GameInstallScreen.failed(name: "X", reason: .noGameFound)
        #expect(screen.handle(.down) == nil)
        #expect(screen.handle(.back) == .close)
        #expect(screen.handle(.confirm) == .close)
    }
}
