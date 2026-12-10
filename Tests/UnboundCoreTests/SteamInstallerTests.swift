import Foundation
import Testing
@testable import UnboundCore

@Suite struct SteamInstallerTests {
    let paths = AppPaths.temp()

    /// A DXVK folder with one DLL per architecture, standing in for the real runtime.
    func dxvkRoot() throws -> URL {
        let root = try Fixtures.tempDir()
        for arch in ["x64", "x32"] {
            try FileManager.default.createDirectory(at: root.appending(path: arch), withIntermediateDirectories: true)
            try Data("dll".utf8).write(to: root.appending(path: "\(arch)/d3d11.dll"))
        }
        return root
    }

    func installer(_ runner: FakeProcessRunner) throws -> SteamInstaller {
        let setup = try Fixtures.tempDir().appending(path: "SteamSetup.exe")
        try Data("MZ".utf8).write(to: setup)
        let dxvk = try dxvkRoot()
        return SteamInstaller(paths: paths, downloader: FakeDownloader(), runner: runner, setupURL: setup) { progress in
            progress(1)
            return (WineInstallation.fake, dxvk)
        }
    }

    @Test func installCreatesBottleNamedSteamAndRunsSetupSilently() async throws {
        let runner = FakeProcessRunner()
        // Steam's installer creates steam.exe; the fake does the same when it sees `/S`.
        runner.onRun = { spec in
            guard spec.arguments.last == "/S", let prefix = spec.environment["WINEPREFIX"] else { return }
            let exe = URL(filePath: prefix).appending(path: SteamWindowsInstall.relativeRoot).appending(path: "steam.exe")
            try FileManager.default.createDirectory(at: exe.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Data("MZ".utf8).write(to: exe)
        }
        let steps = StepRecorder()
        let result = try await installer(runner).install(progress: { steps.add($0) })
        #expect(steps.kinds == ["preparing", "creatingBottle", "downloadingSteam", "installingSteam"])
        #expect(runner.specs[0].arguments == ["wineboot", "--init"])
        #expect(runner.specs[1].arguments.first?.hasSuffix("SteamSetup.exe") == true)
        #expect(runner.specs[1].arguments.dropFirst() == ["/S"])
        #expect(result.bottle.name == "Steam")
        #expect(result.bottle.dxvkInstalled)
        let saved = try await BottleManager(paths: paths, wine: .fake, runner: runner).bottle(id: result.bottle.id)
        #expect(saved.dxvkInstalled)
        #expect(FileManager.default.fileExists(atPath: paths.bottle(result.bottle.id).appending(path: "drive_c/windows/system32/d3d11.dll").path))
    }

    @Test func installFailureLeavesNoBottle() async throws {
        let runner = FakeProcessRunner(results: [.init(exitCode: 0, output: ""), .init(exitCode: 2, output: "setup failed")])
        await #expect(throws: SteamInstallError.setupFailed(exitCode: 2)) {
            _ = try await installer(runner).install(progress: { _ in })
        }
        #expect(try await BottleManager(paths: paths, wine: .fake, runner: runner).list().isEmpty)
    }

    @Test func setupThatLeavesNoSteamIsAFailure() async throws {
        let runner = FakeProcessRunner()
        await #expect(throws: SteamInstallError.steamMissing) {
            _ = try await installer(runner).install(progress: { _ in })
        }
        #expect(try await BottleManager(paths: paths, wine: .fake, runner: runner).list().isEmpty)
    }
}

final class StepRecorder: @unchecked Sendable {
    private let lock = NSLock()
    private var steps: [SteamInstallStep] = []

    func add(_ s: SteamInstallStep) { lock.withLock { steps.append(s) } }

    /// Step names in order, with consecutive repeats (progress updates) collapsed.
    var kinds: [String] {
        lock.withLock {
            steps.map { step -> String in
                switch step {
                case .preparing: "preparing"
                case .creatingBottle: "creatingBottle"
                case .downloadingSteam: "downloadingSteam"
                case .installingSteam: "installingSteam"
                }
            }.reduce(into: [String]()) { if $0.last != $1 { $0.append($1) } }
        }
    }
}
