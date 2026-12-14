import Foundation
import Testing
@testable import UnboundCore

@Suite struct GameDetectorTests {
    let prefix = URL(filePath: "/Users/u/Library/Application Support/Unbound/Bottles/b1")
    let crossover = "/Users/u/Library/Application Support/CrossOver/Bottles/Steam"
    let gameExe = #"C:\Program Files (x86)\Steam\steamapps\common\just volleyball\volleyball.exe"#

    func process(_ args: [String], prefix: String?, msync: Bool = true) -> ProcessSnapshot {
        var env: [String: String] = [:]
        if let prefix { env["WINEPREFIX"] = prefix }
        if msync { env["WINEMSYNC"] = "1" }
        return ProcessSnapshot(pid: 1, arguments: args, environment: env)
    }

    @Test func detectsGameByInstallDir() {
        let snap = [process([gameExe], prefix: prefix.path)]
        #expect(GameDetector.isRunning(installDirName: "just volleyball", prefix: prefix, in: snap))
        #expect(!GameDetector.isRunning(installDirName: "dota 2 beta", prefix: prefix, in: snap))
    }

    @Test func matchesInstallDirCaseInsensitively() {
        // The real process path showed `…/Unbound/bottles/…` in lower case.
        let snap = [process([#"C:\Program Files (x86)\Steam\steamapps\Common\Just Volleyball\volleyball.exe"#],
                            prefix: prefix.path.replacingOccurrences(of: "Bottles", with: "bottles"))]
        #expect(GameDetector.isRunning(installDirName: "just volleyball", prefix: prefix, in: snap))
    }

    @Test func ignoresProcessesFromOtherPrefixes() {
        #expect(!GameDetector.isRunning(installDirName: "just volleyball", prefix: prefix, in: [process([gameExe], prefix: crossover)]))
        #expect(!GameDetector.isRunning(installDirName: "just volleyball", prefix: prefix, in: [process([gameExe], prefix: nil)]))
    }

    @Test func doesNotMatchPrefixOfAnotherDir() {
        #expect(!GameDetector.isRunning(installDirName: "just", prefix: prefix, in: [process([gameExe], prefix: prefix.path)]))
    }

    @Test func matchesGamesInOtherLibraries() {
        let exe = #"D:\SteamLibrary\steamapps\common\dota 2 beta\game\bin\win64\dota2.exe"#
        #expect(GameDetector.isRunning(installDirName: "dota 2 beta", prefix: prefix, in: [process([exe], prefix: prefix.path)]))
    }

    @Test func steamWithMsyncIsUnbound() {
        let steamExe = prefix.path + "/drive_c/Program Files (x86)/Steam/steam.exe"
        #expect(GameDetector.steamEnvironment(prefix: prefix, in: [process([steamExe], prefix: prefix.path)]) == .unbound)
        #expect(GameDetector.steamEnvironment(prefix: prefix, in: [process([steamExe], prefix: prefix.path, msync: false)]) == .foreign)
        #expect(GameDetector.steamEnvironment(prefix: prefix, in: [process([gameExe], prefix: prefix.path)]) == .notRunning)
        let windowsStyle = #"C:\Program Files (x86)\Steam\steam.exe"#
        #expect(GameDetector.steamEnvironment(prefix: prefix, in: [process([windowsStyle, "-silent"], prefix: prefix.path)]) == .unbound)
    }

    @Test func steamFromOtherPrefixIsIgnored() {
        let steamExe = crossover + "/drive_c/Program Files (x86)/Steam/steam.exe"
        #expect(GameDetector.steamEnvironment(prefix: prefix, in: [process([steamExe], prefix: crossover)]) == .notRunning)
    }

    @Test func webhelperIsNotSteam() {
        let helper = #"C:\Program Files (x86)\Steam\bin\cef\cef.win64\steamwebhelper.exe"#
        #expect(GameDetector.steamEnvironment(prefix: prefix, in: [process([helper], prefix: prefix.path)]) == .notRunning)
    }

    @Test func parsesWineRewrittenProcArgs() {
        // argc says 2, but Wine rewrote argv: the second "argument" is already the environment.
        var buffer: [UInt8] = withUnsafeBytes(of: Int32(2)) { Array($0) }
        for s in ["/path/to/wine", "", "", #"C:\x\game.exe -flag=1"#, "HOME=/Users/u", "WINEPREFIX=/p", "WINEMSYNC=1", ""] {
            buffer += Array(s.utf8) + [0]
        }
        let parsed = ProcessSnapshot.parse(procargs: buffer)
        #expect(parsed.arguments == [#"C:\x\game.exe -flag=1"#])
        #expect(parsed.environment == ["HOME": "/Users/u", "WINEPREFIX": "/p", "WINEMSYNC": "1"])
    }

    @Test func parsesWinePaddedArgvBeforeEnvironment() {
        // Seen with Just Volleyball: Wine writes the shorter Windows command line over the old argv
        // and leaves the rest zeroed, so empty strings sit between it and the environment.
        var buffer: [UInt8] = withUnsafeBytes(of: Int32(1)) { Array($0) }
        for s in ["/path/to/wine", "", #"C:\Steam\steamapps\common\just volleyball\volleyball.exe "#, "", "", "",
                  "WINEPREFIX=/p", "WINEMSYNC=1", ""] {
            buffer += Array(s.utf8) + [0]
        }
        let parsed = ProcessSnapshot.parse(procargs: buffer)
        #expect(parsed.arguments == [#"C:\Steam\steamapps\common\just volleyball\volleyball.exe "#])
        #expect(parsed.environment == ["WINEPREFIX": "/p", "WINEMSYNC": "1"])
    }

    @Test func parsesOrdinaryProcArgs() {
        var buffer: [UInt8] = withUnsafeBytes(of: Int32(2)) { Array($0) }
        for s in ["/bin/tool", "", "tool", "--name=x", "PATH=/usr/bin", ""] {
            buffer += Array(s.utf8) + [0]
        }
        let parsed = ProcessSnapshot.parse(procargs: buffer)
        #expect(parsed.arguments == ["tool", "--name=x"])
        #expect(parsed.environment == ["PATH": "/usr/bin"])
    }
}

/// Lists real processes. Run with `UNBOUND_INTEGRATION=1 swift test --filter RealProcessListerTests`.
@Suite(.enabled(if: ProcessInfo.processInfo.environment["UNBOUND_INTEGRATION"] == "1"))
struct RealProcessListerTests {
    @Test func seesItself() throws {
        let me = try #require(SystemProcessLister().snapshot().first { $0.pid == getpid() })
        #expect(me.environment["PATH"] == ProcessInfo.processInfo.environment["PATH"])
        #expect(!me.arguments.isEmpty)
    }

    // MARK: - Native Mac games

    static let hollowKnight = URL(filePath: "/Users/x/Library/Application Support/Steam/steamapps/common/Hollow Knight")

    @Test func detectsNativeGameInsideItsFolder() {
        let dir = Self.hollowKnight
        let game = ProcessSnapshot(pid: 1, arguments: [dir.path + "/hollow_knight.app/Contents/MacOS/Hollow Knight"], environment: [:])
        #expect(GameDetector.isRunningNatively(installDir: dir, in: [game]))
        #expect(!GameDetector.isRunningNatively(installDir: dir, in: []))
    }

    @Test func nativeDetectionIgnoresWineAndSimilarNames() {
        let dir = Self.hollowKnight
        let wine = ProcessSnapshot(pid: 2, arguments: [dir.path + "/game.exe"], environment: ["WINEPREFIX": "/b"])
        let sibling = ProcessSnapshot(pid: 3, arguments: [dir.path + " Silksong/Silksong.app/Contents/MacOS/Silksong"], environment: [:])
        let steam = ProcessSnapshot(pid: 4, arguments: ["/Users/x/Library/Application Support/Steam/Steam.AppBundle/Steam/Contents/MacOS/steam_osx"], environment: [:])
        #expect(!GameDetector.isRunningNatively(installDir: dir, in: [wine, sibling, steam]))
    }

    @Test func nativeDetectionIsCaseInsensitive() {
        let game = ProcessSnapshot(pid: 1, arguments: ["/users/x/library/application support/steam/steamapps/common/hollow knight/hk.app/Contents/MacOS/hk"], environment: [:])
        #expect(GameDetector.isRunningNatively(installDir: Self.hollowKnight, in: [game]))
    }

    @Test func nativeDetectionFollowsSymlinkedSteamFolders() throws {
        let real = try Fixtures.tempDir().appending(path: "External/Steam")
        let game = real.appending(path: "steamapps/common/Hollow Knight")
        try FileManager.default.createDirectory(at: game, withIntermediateDirectories: true)
        let link = try Fixtures.tempDir().appending(path: "Steam")
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: real)
        let viaLink = link.appending(path: "steamapps/common/Hollow Knight")
        let process = ProcessSnapshot(pid: 1, arguments: [game.path + "/hk.app/Contents/MacOS/hk"], environment: [:])
        #expect(GameDetector.isRunningNatively(installDir: viaLink, in: [process]))
        let linked = ProcessSnapshot(pid: 2, arguments: [viaLink.path + "/hk.app/Contents/MacOS/hk"], environment: [:])
        #expect(GameDetector.isRunningNatively(installDir: game, in: [linked]))
    }

    // MARK: - Mac apps

    static let league = URL(filePath: "/Applications/League of Legends.app")

    func native(_ arguments: String...) -> ProcessSnapshot {
        ProcessSnapshot(pid: 1, arguments: arguments, environment: [:])
    }

    @Test func anAppRunsWhileAnyOfItsProcessesDoes() {
        let client = "/Applications/League of Legends.app/Contents/LoL/LeagueClient.app/Contents/MacOS/LeagueClient"
        let match = "/Applications/League of Legends.app/Contents/LoL/Game/LeagueofLegends.app/Contents/MacOS/LeagueofLegends"
        #expect(GameDetector.isAppRunning(Self.league, in: [native(client)]))
        #expect(GameDetector.isAppRunning(Self.league, in: [native(match)]))
        #expect(!GameDetector.isAppRunning(Self.league, in: []))
    }

    /// LoL leaves its crash reporter running for hours after its client is gone.
    @Test func crashHandlersDoNotKeepAnAppRunning() {
        let base = "/Applications/League of Legends.app/Contents/LoL/LeagueClient.app/Contents"
        #expect(!GameDetector.isAppRunning(Self.league, in: [
            native(base + "/MacOS/LeagueCrashHandler"),
            native(base + "/Frameworks/Chromium.framework/Helpers/chrome_crashpad_handler"),
            native(base + "/MacOS/CrashReporter"),
        ]))
        let bandicoot = URL(filePath: "/Applications/Crash Bandicoot.app")
        #expect(GameDetector.isAppRunning(bandicoot, in: [native("/Applications/Crash Bandicoot.app/Contents/MacOS/Crash Bandicoot")]))
    }

    @Test func processesOutsideTheAppDoNotCount() {
        #expect(!GameDetector.isAppRunning(Self.league, in: [
            native("/Users/Shared/Riot Games/Riot Client.app/Contents/MacOS/RiotClientServices",
                   "--upgrade-install-path=/Applications/League of Legends.app"),
            native("/Applications/League of Legends.app.old/Contents/MacOS/x"),
        ]))
    }

    @Test func knowsWhichProcessStartedLast() throws {
        let child = Process()
        child.executableURL = URL(filePath: "/bin/sleep")
        child.arguments = ["30"]
        try child.run()
        defer { child.terminate() }
        let own = try #require(SystemProcessLister.startTime(of: getpid()))
        let later = try #require(SystemProcessLister.startTime(of: child.processIdentifier))
        #expect(own < later)
        #expect(later <= Date.now + 1)
        #expect(SystemProcessLister.startTime(of: -1) == nil)
    }
}

extension GameDetectorTests {
    // MARK: - Windows games Unbound installed

    @Test(arguments: [
        #"C:\Games\The Last Spell\The Last Spell.exe"#,
        #"Z:\Users\u\Library\Application Support\Unbound\Bottles\b1\drive_c\Games\The Last Spell\The Last Spell.exe"#,
        "/Users/u/Library/Application Support/Unbound/Bottles/b1/drive_c/Games/The Last Spell/The Last Spell.exe",
        #"c:\games\the last spell\bin\game.exe"#,
    ])
    func aWindowsGameRunsFromItsFolder(_ exe: String) {
        let snap = [process([exe], prefix: prefix.path)]
        #expect(GameDetector.isRunning(gameFolder: "Games/The Last Spell", prefix: prefix, in: snap))
    }

    @Test func aWindowsGameCountsOnlyInItsBottleAndFolder() {
        let exe = #"C:\Games\The Last Spell\The Last Spell.exe"#
        #expect(!GameDetector.isRunning(gameFolder: "Games/The Last Spell", prefix: prefix, in: [process([exe], prefix: crossover)]))
        #expect(!GameDetector.isRunning(gameFolder: "Games/The Last", prefix: prefix, in: [process([exe], prefix: prefix.path)]))
        #expect(!GameDetector.isRunning(gameFolder: "Games/The Last Spell", prefix: prefix,
                                        in: [process([#"C:\windows\system32\services.exe"#], prefix: prefix.path)]))
    }

    @Test func aWindowsGameStartedThroughWinesLoaderCounts() {
        let snap = [process(["/Users/u/Library/Application Support/Unbound/Runtimes/wine/bin/wine",
                             "/Users/u/Library/Application Support/Unbound/Bottles/b1/drive_c/Games/The Last Spell/The Last Spell.exe"],
                            prefix: prefix.path)]
        #expect(GameDetector.isRunning(gameFolder: "Games/The Last Spell", prefix: prefix, in: snap))
    }

    @Test func aWindowsGamesCrashReporterDoesNotCount() {
        let snap = [process([#"C:\Games\The Last Spell\UnityCrashHandler64.exe"#, "--attach"], prefix: prefix.path)]
        #expect(!GameDetector.isRunning(gameFolder: "Games/The Last Spell", prefix: prefix, in: snap))
    }

    /// Wine rewrites its arguments, so what tells which Wine a process runs on is its environment.
    @Test func knowsWhichWineIsInUse() {
        let folder = URL(filePath: "/U/Runtimes/wine-1")
        func running(_ lib: String) -> [ProcessSnapshot] {
            [ProcessSnapshot(pid: 1, arguments: [#"C:\windows\system32\services.exe"#],
                             environment: ["DYLD_FALLBACK_LIBRARY_PATH": "\(lib):/usr/lib"])]
        }
        #expect(GameDetector.isInUse(runtime: folder, in: running("/U/Runtimes/wine-1/wine/lib")))
        #expect(GameDetector.isInUse(runtime: folder, in: running("/U/Runtimes/wine-1+d3dmetal/wine/lib")))
        #expect(!GameDetector.isInUse(runtime: folder, in: running("/U/Runtimes/wine-10/wine/lib")))
        #expect(!GameDetector.isInUse(runtime: folder, in: []))
    }
}
