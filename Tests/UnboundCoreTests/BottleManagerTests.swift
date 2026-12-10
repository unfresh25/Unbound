import Foundation
import Testing
@testable import UnboundCore

@Suite struct BottleManagerTests {
    @Test func createRunsWinebootAndPersists() async throws {
        let runner = FakeProcessRunner(results: [.init(exitCode: 0, output: "")])
        let paths = AppPaths.temp()
        let m = BottleManager(paths: paths, wine: .fake, runner: runner)
        let b = try await m.create(name: "Steam")
        #expect(runner.specs[0].executable == WineInstallation.fake.wine)
        #expect(runner.specs[0].arguments == ["wineboot", "--init"])
        #expect(runner.specs[0].environment["WINEPREFIX"] == paths.bottle(b.id).path)
        #expect(runner.specs[0].environment["WINEDLLOVERRIDES"] == "winedbg.exe=d")  // Mono/Gecko install from the runtime
        #expect(try await m.list() == [b])
        #expect(try await m.bottle(id: b.id) == b)
        #expect(b.name == "Steam" && b.backend == .automatic && b.dxvkInstalled == false)
    }

    @Test func createFailsAndCleansUpWhenWinebootFails() async throws {
        let runner = FakeProcessRunner(results: [.init(exitCode: 1, output: "boom")])
        let paths = AppPaths.temp()
        let m = BottleManager(paths: paths, wine: .fake, runner: runner)
        await #expect(throws: BottleError.initFailed(exitCode: 1, output: "boom")) { try await m.create(name: "X") }
        #expect(try await m.list().isEmpty)
        let dirs = (try? FileManager.default.contentsOfDirectory(atPath: paths.bottles.path)) ?? []
        #expect(dirs.isEmpty)
    }

    @Test func saveUpdatesMetadata() async throws {
        let m = BottleManager(paths: .temp(), wine: .fake, runner: FakeProcessRunner())
        var b = try await m.create(name: "A")
        b.backend = .dxvk
        b.dxvkInstalled = true
        try await m.save(b)
        #expect(try await m.bottle(id: b.id) == b)
    }

    @Test func listSkipsFoldersWithoutMetadataAndSortsByDate() async throws {
        let paths = AppPaths.temp()
        let m = BottleManager(paths: paths, wine: .fake, runner: FakeProcessRunner())
        let a = try await m.create(name: "A")
        let b = try await m.create(name: "B")
        try FileManager.default.createDirectory(at: paths.bottle("junk"), withIntermediateDirectories: true)
        #expect(try await m.list().map(\.id) == [a.id, b.id])
    }

    @Test func deleteKillsWineserverBeforeRemoving() async throws {
        let runner = FakeProcessRunner()
        let paths = AppPaths.temp()
        let m = BottleManager(paths: paths, wine: .fake, runner: runner)
        let b = try await m.create(name: "Steam")
        try await m.delete(id: b.id)
        let last = try #require(runner.specs.last)
        #expect(last.executable == WineInstallation.fake.wineserver)
        #expect(last.arguments == ["-k"])
        #expect(last.environment["WINEPREFIX"] == paths.bottle(b.id).path)
        #expect(!FileManager.default.fileExists(atPath: paths.bottle(b.id).path))
    }

    @Test func deleteUnknownThrowsNotFound() async throws {
        let m = BottleManager(paths: .temp(), wine: .fake, runner: FakeProcessRunner())
        await #expect(throws: BottleError.notFound("nope")) { try await m.delete(id: "nope") }
    }
}
