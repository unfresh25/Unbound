import Foundation
import Testing
@testable import UnboundCore

@Suite struct GameInstallerTests {
    let paths = AppPaths.temp()

    func dxvkRoot() throws -> URL {
        let root = try Fixtures.tempDir()
        for arch in ["x64", "x32"] {
            try FileManager.default.createDirectory(at: root.appending(path: arch), withIntermediateDirectories: true)
            try Data("dll".utf8).write(to: root.appending(path: "\(arch)/d3d11.dll"))
        }
        return root
    }

    func installer(_ runner: FakeProcessRunner, free: Int64? = 1 << 40) throws -> GameInstaller {
        let dxvk = try dxvkRoot()
        return GameInstaller(paths: paths, runner: runner, freeSpace: { _ in free },
                             now: { Date(timeIntervalSince1970: 5) }) { progress in
            progress(1)
            return (WineInstallation.fake, dxvk)
        }
    }

    func installerFile(_ name: String, kind: String = "inno", bytes: Int = 100) throws -> InstallerFile {
        let dir = try Fixtures.tempDir()
        let url = dir.appending(path: name)
        var data = Data(repeating: 0, count: bytes)
        if kind == "inno" { data.append(Data("Inno Setup Setup Data (5.6.2)".utf8)) }
        try data.write(to: url)
        return try #require(InstallerScanner.file(at: url))
    }

    /// What the fake installer leaves in the bottle, relative to drive_c.
    static func onInstaller(_ files: [String: String]) -> @Sendable (ProcessSpec) throws -> Void {
        { spec in
            guard spec.arguments.first != "wineboot", spec.arguments.first != "reg", spec.arguments != ["-k"],
                  let prefix = spec.environment["WINEPREFIX"] else { return }
            for (path, text) in files {
                let url = URL(filePath: prefix).appending(path: "drive_c").appending(path: path)
                try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
                try Data(text.utf8).write(to: url)
            }
        }
    }

    static let gogInfo = """
    { "gameId": "7", "rootGameId": "7", "name": "The Last Spell",
      "playTasks": [ { "type": "FileTask", "isPrimary": true, "path": "The Last Spell.exe" } ] }
    """

    func bottles(_ runner: FakeProcessRunner) async throws -> [Bottle] {
        try await BottleManager(paths: paths, wine: .fake, runner: runner).list()
    }

    @Test func innoSetupInstallsSilentlyIntoGamesAndReadsGogInfo() async throws {
        let runner = FakeProcessRunner()
        runner.onRun = Self.onInstaller([
            "Games/The Last Spell/The Last Spell.exe": "MZ",
            "Games/The Last Spell/goggame-7.info": Self.gogInfo,
        ])
        let file = try installerFile("setup_the_last_spell_1.3.32.10_(89863).exe")
        let steps = GameStepRecorder()
        let outcome = try await installer(runner).install(file, progress: { steps.add($0) })
        guard case .installed(let installed) = outcome else {
            Issue.record("expected an installed game, got \(outcome)")
            return
        }
        #expect(steps.kinds == ["preparing", "creatingBottle", "installing", "finding"])
        let setup = runner.specs[1]
        #expect(setup.arguments.first == file.url.path)
        #expect(Array(setup.arguments.dropFirst()) == ["/VERYSILENT", "/SUPPRESSMSGBOXES", "/NORESTART", "/SP-",
                                                       #"/DIR=C:\Games\The Last Spell"#])
        #expect(installed.game == WindowsGame(name: "The Last Spell", exe: "Games/The Last Spell/The Last Spell.exe",
                                              folder: "Games/The Last Spell", arguments: [], gogID: "7",
                                              installedAt: Date(timeIntervalSince1970: 5)))
        let list = try await bottles(runner)
        #expect(list.map(\.name) == ["The Last Spell"])
        #expect(list.first?.dxvkInstalled == true)
        #expect(WindowsGameStore(paths: paths).all() == [installed])
        #expect(WindowsGameStore(paths: paths).unfinished().isEmpty)
    }

    @Test func anMsiRunsThroughMsiexecWithItsWindow() async throws {
        let runner = FakeProcessRunner()
        runner.onRun = Self.onInstaller(["Program Files/Tool/Tool.exe": "MZ"])
        let file = try installerFile("Tool.msi", kind: "msi")
        let steps = GameStepRecorder()
        let outcome = try await installer(runner).install(file, progress: { steps.add($0) })
        #expect(steps.kinds == ["preparing", "creatingBottle", "waitingForInstaller", "finding"])
        #expect(Array(runner.specs[1].arguments.prefix(2)) == ["msiexec", "/i"])
        #expect(runner.specs[1].arguments.last == "Z:" + file.url.path.replacingOccurrences(of: "/", with: #"\"#))
        guard case .installed(let installed) = outcome else {
            Issue.record("expected an installed game")
            return
        }
        #expect(installed.game.name == "Tool")
        #expect(installed.game.exe == "Program Files/Tool/Tool.exe")
        #expect(installed.game.folder == "Program Files/Tool")
    }

    @Test func anyOtherInstallerShowsItsOwnWindow() async throws {
        let runner = FakeProcessRunner()
        runner.onRun = Self.onInstaller(["Games/Hades/Hades.exe": "MZ"])
        let file = try installerFile("HadesSetup.exe", kind: "other")
        _ = try await installer(runner).install(file, progress: { _ in })
        #expect(runner.specs[1].arguments == [file.url.path])
    }

    @Test func aFailingInstallerLeavesNoBottle() async throws {
        let runner = FakeProcessRunner(results: [.init(exitCode: 0, output: ""), .init(exitCode: 5, output: "")])
        let file = try installerFile("setup_x_1.0_(1).exe")
        await #expect(throws: GameInstallError.installerFailed(exitCode: 5)) {
            _ = try await installer(runner).install(file, progress: { _ in })
        }
        #expect(try await bottles(runner).isEmpty)
    }

    @Test(arguments: [Int32(3010), 1641])
    func aRebootRequestCountsAsSuccess(code: Int32) async throws {
        let runner = FakeProcessRunner(results: [.init(exitCode: 0, output: ""), .init(exitCode: code, output: "")])
        runner.onRun = Self.onInstaller(["Program Files/Tool/Tool.exe": "MZ"])
        let file = try installerFile("tool.msi", kind: "other")
        let outcome = try await installer(runner).install(file, progress: { _ in })
        guard case .installed = outcome else {
            Issue.record("expected an installed game, got \(outcome)")
            return
        }
    }

    @Test func anInstallWithNoGameLeavesNoBottle() async throws {
        let runner = FakeProcessRunner()
        let file = try installerFile("setup_x_1.0_(1).exe")
        await #expect(throws: GameInstallError.noGameFound) {
            _ = try await installer(runner).install(file, progress: { _ in })
        }
        #expect(try await bottles(runner).isEmpty)
    }

    @Test func interruptedExtractionDoesNotRegisterTheVerifier() async throws {
        let runner = FakeProcessRunner()
        runner.onRun = Self.onInstaller([
            "Games/X/_Redist/QuickSFV.EXE": "MZ",
            "Games/X/unins000.exe": "MZ",
            "Games/X/Content/XACT/Wave Bank.xwb": "",
        ])
        let file = try installerFile("setup_x_1.0_(1).exe")
        await #expect(throws: GameInstallError.noGameFound) {
            _ = try await installer(runner).install(file, progress: { _ in })
        }
        #expect(WindowsGameStore(paths: paths).all().isEmpty)
        #expect(try await bottles(runner).isEmpty)
    }

    @Test func severalCandidatesAreLeftToChoose() async throws {
        let runner = FakeProcessRunner()
        runner.onRun = Self.onInstaller(["Games/X/a.exe": "MZaaaa", "Games/X/b.exe": "MZ"])
        let file = try installerFile("setup_x_1.0_(1).exe")
        let gi = try installer(runner)
        let outcome = try await gi.install(file, progress: { _ in })
        guard case .choose(let choice) = outcome else {
            Issue.record("expected a choice")
            return
        }
        #expect(choice.name == "X")
        #expect(choice.candidates.map(\.exe) == ["Games/X/a.exe", "Games/X/b.exe"])
        #expect(WindowsGameStore(paths: paths).unfinished() == [choice.bottleID])
        let installed = try gi.finish(choice, exe: choice.candidates[1])
        #expect(installed.game.exe == "Games/X/b.exe")
        #expect(installed.game.folder == "Games/X")
        #expect(WindowsGameStore(paths: paths).all() == [installed])
        #expect(WindowsGameStore(paths: paths).unfinished().isEmpty)
    }

    @Test func abandoningAChoiceRemovesTheBottle() async throws {
        let runner = FakeProcessRunner()
        runner.onRun = Self.onInstaller(["Games/X/a.exe": "MZaaaa", "Games/X/b.exe": "MZ"])
        let gi = try installer(runner)
        guard case .choose(let choice) = try await gi.install(try installerFile("setup_x_1.0_(1).exe"), progress: { _ in }) else {
            Issue.record("expected a choice")
            return
        }
        await gi.abandon(bottleID: choice.bottleID)
        #expect(try await bottles(runner).isEmpty)
        #expect(runner.specs.last?.arguments == ["-k"])
    }

    @Test func tooLittleSpaceStopsBeforeMakingABottle() async throws {
        let runner = FakeProcessRunner()
        let file = try installerFile("setup_x_1.0_(1).exe", bytes: 1000)
        await #expect(throws: GameInstallError.notEnoughSpace(needed: file.bytes * 2)) {
            _ = try await installer(runner, free: 1500).install(file, progress: { _ in })
        }
        #expect(runner.specs.isEmpty)
        #expect(try await bottles(runner).isEmpty)
    }

    @Test func cancellingMidInstallLeavesNoBottle() async throws {
        let runner = FakeProcessRunner()
        let box = TaskBox()
        let files = Self.onInstaller(["Games/X/x.exe": "MZ"])
        runner.onRun = { spec in
            try files(spec)
            if spec.arguments.contains("/VERYSILENT") { box.cancel() }
        }
        let gi = try installer(runner)
        let file = try installerFile("setup_x_1.0_(1).exe")
        let task = Task { try await gi.install(file, progress: { _ in }) }
        box.set(task)
        await #expect(throws: CancellationError.self) { _ = try await task.value }
        #expect(try await bottles(runner).isEmpty)
    }

    @Test func unchangedSizeWarnsUntilCopyResumes() {
        let start = ContinuousClock.now
        var monitor = InstallProgressMonitor()
        #expect(monitor.step(bytes: 0, at: start) == .installing(copied: 0))
        #expect(monitor.step(bytes: 0, at: start + .seconds(180)) == .unchanged)
        #expect(monitor.step(bytes: 42, at: start + .seconds(181)) == .installing(copied: 42))
        #expect(monitor.step(bytes: 42, at: start + .seconds(360)) == .installing(copied: 42))
        #expect(monitor.step(bytes: 42, at: start + .seconds(361)) == .unchanged)
        #expect(monitor.step(bytes: 10, at: start + .seconds(362)) == .installing(copied: 10))
    }

    @Test func folderNamesDropCharactersWindowsRejects() {
        #expect(GameInstaller.folderName(for: #"Ys: Origin? <Deluxe>"#) == "Ys Origin Deluxe")
        #expect(GameInstaller.folderName(for: "///") == "Game")
    }
}

final class TaskBox: @unchecked Sendable {
    private let lock = NSLock()
    private var task: Task<GameInstallOutcome, any Error>?

    func set(_ t: Task<GameInstallOutcome, any Error>) { lock.withLock { task = t } }
    func cancel() { lock.withLock { task }?.cancel() }
}

final class GameStepRecorder: @unchecked Sendable {
    private let lock = NSLock()
    private var steps: [GameInstallStep] = []

    func add(_ s: GameInstallStep) { lock.withLock { steps.append(s) } }

    /// Step names in order, with consecutive repeats (progress updates) collapsed.
    var kinds: [String] {
        lock.withLock {
            steps.map { step -> String in
                switch step {
                case .preparing: "preparing"
                case .creatingBottle: "creatingBottle"
                case .installing: "installing"
                case .unchanged: "unchanged"
                case .waitingForInstaller: "waitingForInstaller"
                case .finding: "finding"
                }
            }
            .reduce(into: [String]()) { out, kind in if out.last != kind { out.append(kind) } }
        }
    }
}
