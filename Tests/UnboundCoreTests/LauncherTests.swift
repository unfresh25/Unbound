import Foundation
import Testing
@testable import UnboundCore

@Suite struct LauncherTests {
    let paths = AppPaths.temp()
    let fixedNow = Date(timeIntervalSince1970: 1_796_828_645) // 2026-12-09 15:04:05 UTC

    func launcher(_ runner: FakeProcessRunner = FakeProcessRunner()) -> Launcher {
        let now = fixedNow
        return Launcher(paths: paths, wine: .fake, runner: runner, now: { now })
    }

    func bottle(backend: GraphicsBackend = .automatic, dxvk: Bool = false) -> Bottle {
        Bottle(id: "b1", name: "Test", createdAt: fixedNow, backend: backend, dxvkInstalled: dxvk)
    }

    @Test func specKeepsPathsWithSpacesAsSingleArguments() {
        let exe = URL(filePath: "/Users/x/Juegos Ñ/Mi Juego.exe")
        let s = launcher().spec(for: exe, arguments: ["-applaunch", "5037200"], in: bottle())
        #expect(s.executable == WineInstallation.fake.wine)
        #expect(s.arguments == ["/Users/x/Juegos Ñ/Mi Juego.exe", "-applaunch", "5037200"])
        #expect(s.workingDirectory?.path == "/Users/x/Juegos Ñ")
        #expect(s.environment["WINEPREFIX"] == paths.bottle("b1").path)
    }

    @Test func specUsesResolvedBackend() {
        let exe = URL(filePath: "/g/a.exe")
        let withDxvk = launcher().spec(for: exe, arguments: [], in: bottle(dxvk: true))
        #expect(withDxvk.environment["WINEDLLOVERRIDES"] == "winedbg.exe=d;d3d9,d3d10core,d3d11,dxgi=n,b;d3d12,d3d12core=")
        let without = launcher().spec(for: exe, arguments: [], in: bottle(dxvk: false))
        #expect(without.environment["WINEDLLOVERRIDES"] == "winedbg.exe=d;d3d9,d3d10core,d3d11,dxgi=b;d3d12,d3d12core=")
    }

    @Test func logFileNamedByDateAndExe() {
        let s = launcher().spec(for: URL(filePath: "/g/Mi Juego.exe"), arguments: [], in: bottle())
        #expect(s.logFile == paths.logs.appending(path: "b1/20261209-150405-Mi Juego.log"))
    }

    @Test func launchCreatesLogFolderAndStarts() throws {
        let runner = FakeProcessRunner()
        _ = try launcher(runner).launch(URL(filePath: "/g/a.exe"), arguments: [], in: bottle())
        #expect(runner.specs.count == 1)
        #expect(FileManager.default.fileExists(atPath: paths.logs.appending(path: "b1").path))
    }
}
