import Foundation
import Testing
@testable import UnboundCore

@Suite struct GameFinderTests {
    func put(_ driveC: URL, _ relative: String, bytes: Int = 10, text: String? = nil) throws {
        let url = driveC.appending(path: relative)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try (text.map { Data($0.utf8) } ?? Data(repeating: 0, count: bytes)).write(to: url)
    }

    func info(id: String, root: String, name: String, path: String, arguments: String? = nil) -> String {
        let args = arguments.map { #", "arguments": "\#($0)""# } ?? ""
        return """
        { "gameId": "\(id)", "rootGameId": "\(root)", "name": "\(name)",
          "playTasks": [
            { "type": "FileTask", "isPrimary": false, "path": "unins000.exe" },
            { "type": "FileTask", "isPrimary": true, "path": "\(path)"\(args) }
          ] }
        """
    }

    @Test func ignoresVerifiersAndEmptyExecutablesButKeepsTheGame() throws {
        let drive = try Fixtures.tempDir()
        try put(drive, "Games/X/_REDIST/tool.exe")
        try put(drive, "Games/X/QuickSFV.exe")
        try put(drive, "Games/X/createdump.exe")
        try put(drive, "Games/X/partial.exe", bytes: 0)
        try put(drive, "Games/X/Game.exe")
        #expect(GameFinder.find(in: drive, before: []) == .candidates([
            GameCandidate(exe: "Games/X/Game.exe", bytes: 10),
        ]))
    }

    @Test func gogInfoNamesTheGameAndItsExecutable() throws {
        let c = try Fixtures.tempDir()
        let before = GameFinder.executables(in: c)
        try put(c, "Games/Overcooked 2/Overcooked2.exe")
        try put(c, "Games/Overcooked 2/goggame-1.info",
                text: info(id: "1", root: "1", name: "Overcooked! 2", path: "Overcooked2.exe", arguments: "-popupwindow"))
        try put(c, "Games/Overcooked 2/goggame-2.info",
                text: info(id: "2", root: "1", name: "Overcooked! 2 - Surf 'n' Turf", path: "dlc.exe"))
        let found = GameFinder.find(in: c, before: before)
        #expect(found == .gog(GOGGame(name: "Overcooked! 2", exe: "Games/Overcooked 2/Overcooked2.exe",
                                      folder: "Games/Overcooked 2", arguments: ["-popupwindow"], gogID: "1")))
    }

    @Test func gogsSupportCopyOfTheInfoIsIgnored() throws {
        let c = try Fixtures.tempDir()
        // GOG also leaves the info, alone, in its support folder; it was found first on the real bottle.
        try put(c, "ProgramData/GOG.com/supportInstaller/7/goggame-7.info",
                text: info(id: "7", root: "7", name: "The Last Spell", path: "The Last Spell.exe"))
        try put(c, "Games/The Last Spell/The Last Spell.exe")
        try put(c, "Games/The Last Spell/goggame-7.info",
                text: info(id: "7", root: "7", name: "The Last Spell", path: "The Last Spell.exe"))
        guard case .gog(let game) = GameFinder.find(in: c, before: []) else {
            Issue.record("expected the GOG game")
            return
        }
        #expect(game.exe == "Games/The Last Spell/The Last Spell.exe")
        #expect(game.folder == "Games/The Last Spell")
    }

    @Test func aSubfolderPathInGogInfoKeepsTheGameFolder() throws {
        let c = try Fixtures.tempDir()
        try put(c, #"GOG Games/X/bin/x64/x.exe"#)
        try put(c, "GOG Games/X/goggame-9.info", text: info(id: "9", root: "9", name: "X", path: #"bin\\x64\\x.exe"#))
        guard case .gog(let game) = GameFinder.find(in: c, before: []) else {
            Issue.record("expected the GOG game")
            return
        }
        #expect(game.exe == "GOG Games/X/bin/x64/x.exe")
        #expect(game.folder == "GOG Games/X")
    }

    @Test func withoutGogInfoTheNewExecutablesAreCandidatesBiggestFirst() throws {
        let c = try Fixtures.tempDir()
        try put(c, "windows/notepad.exe")
        try put(c, "Program Files/Internet Explorer/iexplore.exe")
        let before = GameFinder.executables(in: c)
        try put(c, "windows/system32/new.exe")
        try put(c, "Program Files/Studio/Game/Launcher.exe", bytes: 20)
        try put(c, "Program Files/Studio/Game/Game.exe", bytes: 90)
        try put(c, "Program Files/Studio/Game/unins000.exe")
        try put(c, "Program Files/Studio/Game/Uninstall.exe")
        try put(c, "Program Files/Studio/Game/UnityCrashHandler64.exe")
        try put(c, "Program Files/Studio/Game/vcredist_x64.exe")
        try put(c, "Program Files/Studio/Game/VC_redist.x86.exe")
        try put(c, "Program Files/Studio/Game/__redist/dotNetFx40_Full_setup.exe")
        try put(c, "Program Files/Studio/Game/_CommonRedist/DirectX/DXSETUP.exe")
        try put(c, "Program Files/Studio/Game/DirectX/foo.exe")
        try put(c, "Program Files/Studio/Game/crashpad_handler.exe")
        try put(c, "Program Files/Studio/Game/ndp48-x86-x64.exe")
        #expect(GameFinder.find(in: c, before: before) == .candidates([
            GameCandidate(exe: "Program Files/Studio/Game/Game.exe", bytes: 90),
            GameCandidate(exe: "Program Files/Studio/Game/Launcher.exe", bytes: 20),
        ]))
    }

    @Test func installerLeftoversAndPrerequisitesAreNotCandidates() throws {
        let c = try Fixtures.tempDir()
        let before = GameFinder.executables(in: c)
        try put(c, "Games/Game/Game.exe", bytes: 90)
        try put(c, "Games/Game/Setup.exe")
        try put(c, "Games/Game/installer.exe")
        try put(c, "Games/Game/oalinst.exe")
        try put(c, "Games/Game/PhysX_9.21_SystemSoftware.exe")
        try put(c, "Games/Game/UE4PrereqSetup_x64.exe")
        try put(c, "Games/Game/UE5PrereqSetup_x64.exe")
        try put(c, "Games/Game/dxwebsetup.exe")
        try put(c, "Games/Game/xnafx40_redist.exe")
        try put(c, "Program Files (x86)/InstallShield Installation Information/{X}/setup.exe")
        try put(c, "ProgramData/Package Cache/{Y}/thing.exe")
        try put(c, "ProgramData/GOG.com/supportInstaller/7/tool.exe")
        try put(c, "users/crossover/Temp/is-ABC/helper.exe")
        #expect(GameFinder.find(in: c, before: before) == .candidates([
            GameCandidate(exe: "Games/Game/Game.exe", bytes: 90),
        ]))
    }

    @Test func nothingNewIsNoCandidates() throws {
        let c = try Fixtures.tempDir()
        try put(c, "Games/Old/old.exe")
        #expect(GameFinder.find(in: c, before: GameFinder.executables(in: c)) == .candidates([]))
    }

    @Test func aCandidateLivesInItsOwnFolder() {
        #expect(GameCandidate(exe: "Program Files/Studio/Game/Game.exe", bytes: 1).folder == "Program Files/Studio/Game")
    }
}
