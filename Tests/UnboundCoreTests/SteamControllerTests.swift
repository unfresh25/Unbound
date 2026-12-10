import Foundation
import Testing
@testable import UnboundCore

@Suite struct SteamControllerTests {
    let fake: FakeSteamBottle
    let runner: FakeProcessRunner
    let controller: SteamController
    let install: SteamWindowsInstall

    init() throws {
        fake = try FakeSteamBottle()
        runner = FakeProcessRunner()
        install = try #require(SteamWindowsInstall.locate(in: [fake.bottle], paths: fake.paths))
        controller = SteamController(install: install,
                                     launcher: Launcher(paths: fake.paths, wine: .fake, runner: runner),
                                     bottles: BottleManager(paths: fake.paths, wine: .fake, runner: runner),
                                     runner: runner)
    }

    @Test func playRemovesAutostartThenLaunchesSilently() async throws {
        try await controller.play(appID: 5037200)
        #expect(runner.specs.count == 2)
        #expect(runner.specs[0].executable == WineInstallation.fake.wine)
        #expect(runner.specs[0].arguments == ["reg", "delete", #"HKCU\Software\Microsoft\Windows\CurrentVersion\Run"#, "/v", "Steam", "/f"])
        #expect(runner.specs[0].environment["WINEPREFIX"] == fake.prefix.path)
        #expect(runner.specs[1].arguments == [install.steamExe.path, "-silent", "-applaunch", "5037200"])
        #expect(runner.specs[1].environment["WINEMSYNC"] == "1")
    }

    @Test func autostartAlreadyGoneIsFine() async throws {
        let runner = FakeProcessRunner(results: [.init(exitCode: 1, output: "not found")])
        let c = SteamController(install: install, launcher: Launcher(paths: fake.paths, wine: .fake, runner: runner),
                                bottles: BottleManager(paths: fake.paths, wine: .fake, runner: runner), runner: runner)
        try await c.removeAutostart()
    }

    @Test func autostartFailureDoesNotBlockPlaying() async throws {
        let runner = FakeProcessRunner(results: [.init(exitCode: 5, output: "access denied")])
        let c = SteamController(install: install, launcher: Launcher(paths: fake.paths, wine: .fake, runner: runner),
                                bottles: BottleManager(paths: fake.paths, wine: .fake, runner: runner), runner: runner)
        await #expect(throws: SteamControllerError.registry(exitCode: 5)) { try await c.removeAutostart() }
        try await c.play(appID: 1)
        #expect(runner.specs.last?.arguments.suffix(2) == ["-applaunch", "1"])
    }

    @Test func openShowsSteamWindow() async throws {
        try await controller.open()
        #expect(runner.specs.last?.arguments == [install.steamExe.path])
    }

    @Test func uninstallUsesSteamURL() async throws {
        try await controller.uninstall(appID: 5037200)
        #expect(runner.specs.last?.arguments == [install.steamExe.path, "steam://uninstall/5037200"])
    }

    @Test func closeKillsWineserver() async throws {
        try await controller.close()
        #expect(runner.specs.last?.executable == WineInstallation.fake.wineserver)
        #expect(runner.specs.last?.arguments == ["-k"])
        #expect(runner.specs.last?.environment["WINEPREFIX"] == fake.prefix.path)
    }
}
