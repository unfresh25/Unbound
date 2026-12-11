import Foundation
import Testing
@testable import UnboundCore

@Suite struct MacAppScannerTests {
    let applications: URL
    let personal: URL
    var scanner: MacAppScanner { MacAppScanner(folders: [applications, personal]) }

    init() throws {
        let home = try Fixtures.tempDir()
        applications = home.appending(path: "Applications")
        personal = home.appending(path: "Personal")
        try FileManager.default.createDirectory(at: applications, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: personal, withIntermediateDirectories: true)
    }

    @discardableResult
    func addApp(_ path: String, id: String?, category: String? = "public.app-category.games", in folder: URL? = nil) throws -> URL {
        let app = (folder ?? applications).appending(path: path)
        let contents = app.appending(path: "Contents")
        try FileManager.default.createDirectory(at: contents, withIntermediateDirectories: true)
        var info: [String: String] = [:]
        info["CFBundleIdentifier"] = id
        info["LSApplicationCategoryType"] = category
        let data = try PropertyListSerialization.data(fromPropertyList: info, format: .xml, options: 0)
        try data.write(to: contents.appending(path: "Info.plist"))
        return app
    }

    @Test func findsAppsMarkedAsGames() throws {
        try addApp("League of Legends.app", id: "com.riotgames.leagueoflegends")
        try addApp("Baldur.app", id: "com.larian.bg3", category: "public.app-category.role-playing-games")
        try addApp("Notes.app", id: "com.example.notes", category: "public.app-category.productivity")
        try addApp("Plain.app", id: "com.example.plain", category: nil)
        #expect(Set(scanner.games().map(\.bundleID)) == ["com.riotgames.leagueoflegends", "com.larian.bg3"])
    }

    @Test func nameDropsTheExtension() throws {
        let url = try addApp("League of Legends.app", id: "com.riotgames.leagueoflegends")
        let game = try #require(scanner.games().first)
        #expect(game.name == "League of Legends")
        #expect(game.url.path == url.path)
    }

    @Test func looksOneFolderDeep() throws {
        try addApp("Games/Foo.app", id: "com.example.foo")
        try addApp("A/B/Deep.app", id: "com.example.deep")
        #expect(scanner.games().map(\.bundleID) == ["com.example.foo"])
    }

    @Test func skipsLaunchersAndAppsWithoutIdentifier() throws {
        try addApp("Epic.app", id: "com.epicgames.eglv2")
        try addApp("Riot.app", id: "com.riotgames.RiotGames.RiotClient")
        try addApp("Steam.app", id: "com.valvesoftware.steam")
        try addApp("CrossOver/Game.app", id: "com.codeweavers.CrossOverHelper.abc")
        try addApp("Unbound.app", id: "io.github.unbound.Unbound")
        try addApp("Shortcut.app", id: nil)
        #expect(scanner.games().isEmpty)
    }

    @Test func firstFolderWinsForTheSameApp() throws {
        let first = try addApp("Foo.app", id: "com.example.foo")
        try addApp("Foo.app", id: "com.example.foo", in: personal)
        #expect(scanner.games().map(\.url.path) == [first.path])
    }

    @Test func missingFolderIsEmpty() {
        #expect(MacAppScanner(folders: [URL(filePath: "/nowhere/Applications")]).games().isEmpty)
    }

    @Test(arguments: [
        "/Applications/LoL.app", "/Applications/LoL.app/Contents/Info.plist", "/Applications/Games",
        "/Applications/Games/Foo.app", "/Applications/Games/Foo.app/Contents/Info.plist",
    ])
    func appsComingAndGoingMatter(_ path: String) {
        #expect(MacAppScanner(folders: [URL(filePath: "/Applications")]).isAppChange(path))
    }

    /// LoL writes its logs inside its own app, all the time.
    @Test(arguments: [
        "/Applications/LoL.app/Contents/LoL/Logs/x.log", "/Applications/LoL.app/Contents/LoL/Game/Inner.app/Contents/Info.plist",
        "/elsewhere/Foo.app", "/ApplicationsOld/Foo.app", "/Applications/A/B/Foo.app", "/Applications/Games/readme.txt",
    ])
    func onlyAppsComingAndGoingMatter(_ path: String) {
        #expect(!MacAppScanner(folders: [URL(filePath: "/Applications")]).isAppChange(path))
    }
}
