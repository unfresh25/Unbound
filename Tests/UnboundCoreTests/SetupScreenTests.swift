import Foundation
import Testing
@testable import UnboundCore

@Suite struct D3DMetalGuideTests {
    let disk = URL(filePath: "/D/Evaluation.dmg")
    let volume = URL(filePath: "/Volumes/Evaluation")

    @Test func leadsFromApplesPageToTheCopy() {
        var guide = D3DMetalGuide()
        #expect(guide.options == [.openPage, .alreadyDownloaded, .skip])
        #expect(!guide.isLooking)  // Downloads isn't read until the owner asks for this
        #expect(guide.handle(.confirm) == .openPage)
        #expect(guide.step == .waitingForDownload)
        #expect(guide.isLooking)
        #expect(guide.found(.diskImage(disk)) == .openDisk(disk))
        #expect(guide.step == .waitingForDisk(disk))
        #expect(guide.found(.diskImage(disk)) == nil)  // only opened once on its own
        #expect(guide.found(.volume(volume)) == .copy(volume))
        #expect(guide.step == .copying)
        #expect(!guide.isLooking)
        #expect(guide.handle(.confirm) == nil)
        guide.finished(success: true)
        #expect(guide.step == .installed)
        #expect(guide.handle(.confirm) == .close)
    }

    @Test func aDiskAlreadyDownloadedSkipsThePage() {
        var guide = D3DMetalGuide()
        _ = guide.handle(.right)
        #expect(guide.handle(.confirm) == nil)
        #expect(guide.step == .waitingForDownload)
        #expect(guide.found(.volume(volume)) == .copy(volume))  // already open
    }

    /// Closing the licence leaves the disk shut: it opens again only when asked.
    @Test func theDiskCanBeOpenedAgain() {
        var guide = D3DMetalGuide(step: .waitingForDisk(disk))
        #expect(guide.options == [.openDisk, .skip])
        #expect(guide.handle(.confirm) == .openDisk(disk))
        #expect(guide.step == .waitingForDisk(disk))
    }

    @Test func canBeLeftAtAnyPointExceptWhileCopying() {
        for step in [D3DMetalGuide.Step.intro, .waitingForDownload, .waitingForDisk(disk), .failed, .installed] {
            var guide = D3DMetalGuide(step: step)
            #expect(guide.handle(.back) == .close)
        }
        var copying = D3DMetalGuide(step: .copying)
        #expect(copying.handle(.back) == nil)
    }

    @Test func aFailedCopyCanBeTriedAgain() {
        var guide = D3DMetalGuide(step: .copying)
        guide.finished(success: false)
        #expect(guide.options == [.retry, .skip])
        #expect(guide.handle(.confirm) == nil)
        #expect(guide.step == .waitingForDownload)
    }

    @Test func focusStaysOnTheOptions() {
        var guide = D3DMetalGuide()
        _ = guide.handle(.left)
        #expect(guide.focused == 0)
        for _ in 0..<5 { _ = guide.handle(.right) }
        #expect(guide.focused == 2)
        guide.focus(7)
        #expect(guide.focused == 2)
        guide.focus(1)
        #expect(guide.focused == 1)
        #expect(guide.handle(.confirm) == nil)
        #expect(guide.focused == 0)  // a new step starts on its first option
    }
}

@Suite struct D3DMetalDiskTests {
    let folder = AppPaths.temp().root

    func make(_ path: String) throws -> URL {
        let url = folder.appending(path: path)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("x".utf8).write(to: url)
        return url
    }

    @Test func findsApplesNewestDiskImage() throws {
        let old = try make("Evaluation_environment_for_Windows_games_3.0.dmg")
        try FileManager.default.setAttributes([.modificationDate: Date.now.addingTimeInterval(-1000)], ofItemAtPath: old.path)
        let new = try make("Evaluation environment for Windows games 4.0 beta 4.dmg")
        _ = try make("Game_Porting_Toolkit_3.0.dmg")  // holds no D3DMetal of its own
        _ = try make("Evaluation_environment_for_Windows_games_5.0.dmg.crdownload")
        _ = try make("other.dmg")
        #expect(D3DMetalDisk.image(inDownloads: folder)?.lastPathComponent == new.lastPathComponent)
    }

    @Test func findsTheOpenDisk() throws {
        _ = try make("Volumes/Backup/file")
        #expect(D3DMetalDisk.volume(in: folder.appending(path: "Volumes")) == nil)
        for file in ["external/libd3dshared.dylib", "external/D3DMetal.framework/D3DMetal", "wine/x86_64-unix/d3d12.so",
                     "wine/x86_64-windows/d3d12.dll", "wine/x86_64-windows/d3d11.dll", "wine/x86_64-windows/dxgi.dll"] {
            _ = try make("Volumes/Evaluation 4.0/redist/lib/\(file)")
        }
        #expect(D3DMetalDisk.volume(in: folder.appending(path: "Volumes"))?.lastPathComponent == "Evaluation 4.0")
    }
}

@Suite struct SetupScreenTests {
    @Test func goesThroughEveryStep() {
        var setup = SetupScreen(rosettaInstalled: true)
        #expect(setup.step == .welcome)
        #expect(setup.options == [.start, .skip])
        #expect(setup.handle(.confirm) == .installRuntimes)
        #expect(setup.step == .runtimes(0))
        setup.progress(0.4)
        #expect(setup.step == .runtimes(0.4))
        #expect(setup.handle(.confirm) == nil)
        #expect(setup.runtimesFinished(success: true, d3dMetalInstalled: false) == .showD3DMetal)
        #expect(setup.step == .d3dMetal)
        setup.d3dMetalFinished(steamInstalled: false)
        #expect(setup.step == .steam)
        #expect(setup.options == [.installSteam, .skip])
        #expect(setup.handle(.confirm) == .installSteam)
        #expect(setup.step == .steam)  // Steam's own screen covers this one until it ends
        setup.steamFinished()
        #expect(setup.step == .done)
        #expect(setup.handle(.confirm) == .finish)
    }

    @Test func installsRosettaFirstWhenItIsMissing() {
        var setup = SetupScreen(rosettaInstalled: false)
        #expect(setup.handle(.confirm) == .installRosetta)
        #expect(setup.step == .rosetta)
        #expect(setup.options.isEmpty)
        #expect(setup.rosettaFinished(success: true) == .installRuntimes)
        #expect(setup.step == .runtimes(0))
    }

    @Test func aFailureOffersToTryAgainOrLeave() {
        var rosetta = SetupScreen(rosettaInstalled: false)
        _ = rosetta.handle(.confirm)
        #expect(rosetta.rosettaFinished(success: false) == nil)
        #expect(rosetta.step == .failed(.rosetta))
        #expect(rosetta.options == [.retry, .skip])
        #expect(rosetta.handle(.confirm) == .installRosetta)

        var runtimes = SetupScreen(rosettaInstalled: true)
        _ = runtimes.handle(.confirm)
        #expect(runtimes.runtimesFinished(success: false, d3dMetalInstalled: false) == nil)
        #expect(runtimes.step == .failed(.runtimes))
        #expect(runtimes.handle(.confirm) == .installRuntimes)
        _ = runtimes.runtimesFinished(success: false, d3dMetalInstalled: false)
        #expect(runtimes.handle(.back) == .finish)
    }

    @Test func skipsWhatIsAlreadyThere() {
        var setup = SetupScreen(rosettaInstalled: true)
        _ = setup.handle(.confirm)
        #expect(setup.runtimesFinished(success: true, d3dMetalInstalled: true) == nil)
        #expect(setup.step == .steam)
        var withSteam = SetupScreen(rosettaInstalled: true)
        _ = withSteam.handle(.confirm)
        _ = withSteam.runtimesFinished(success: true, d3dMetalInstalled: false)
        withSteam.d3dMetalFinished(steamInstalled: true)
        #expect(withSteam.step == .done)
    }

    @Test func skippingTheWelcomeLeavesAndSkippingSteamGoesOn() {
        var setup = SetupScreen(rosettaInstalled: true)
        _ = setup.handle(.right)
        #expect(setup.handle(.confirm) == .finish)

        var steam = SetupScreen(rosettaInstalled: true)
        _ = steam.handle(.confirm)
        _ = steam.runtimesFinished(success: true, d3dMetalInstalled: true)
        #expect(steam.handle(.back) == nil)
        #expect(steam.step == .done)
    }

    /// Only for someone starting from nothing, and only until it's finished or skipped.
    @Test func showsOnlyTheFirstTime() throws {
        let paths = AppPaths.temp()
        #expect(SetupScreen.isNeeded(paths: paths, hasSteam: false, hasGames: false))
        #expect(!SetupScreen.isNeeded(paths: paths, hasSteam: true, hasGames: false))
        #expect(!SetupScreen.isNeeded(paths: paths, hasSteam: false, hasGames: true))
        try SetupScreen.markDone(paths: paths)
        #expect(!SetupScreen.isNeeded(paths: paths, hasSteam: false, hasGames: false))
    }
}

@Suite struct RosettaTests {
    @Test func installsWithApplesTool() async throws {
        let runner = FakeProcessRunner()
        try await Rosetta.install(runner: runner)
        #expect(runner.specs.map(\.executable.path) == ["/usr/sbin/softwareupdate"])
        #expect(runner.specs.first?.arguments == ["--install-rosetta", "--agree-to-license"])
    }

    @Test func aFailedInstallThrows() async {
        let runner = FakeProcessRunner(results: [ProcessResult(exitCode: 1, output: "")])
        await #expect(throws: RosettaError.installFailed(exitCode: 1)) { try await Rosetta.install(runner: runner) }
    }
}
