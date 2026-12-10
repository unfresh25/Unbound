import Foundation
import Testing
@testable import UnboundCore

@Suite struct RuntimeInstallerTests {
    func descriptor(_ url: URL, _ sha: String, id: String = "w1") -> RuntimeDescriptor {
        RuntimeDescriptor(id: id, kind: .wine, version: "1", url: url, sha256: sha, rootSubpath: "pkg/wine")
    }

    @Test func installsAndMarksRuntime() async throws {
        let (url, sha) = try Fixtures.makeTarball(rootSubpath: "pkg/wine", files: ["bin/wine"])
        let d = descriptor(url, sha)
        let inst = RuntimeInstaller(paths: .temp(), downloader: FakeDownloader(), runner: SystemProcessRunner())
        let root = try await inst.install(d) { _ in }
        #expect(FileManager.default.fileExists(atPath: root.appending(path: "bin/wine").path))
        #expect(await inst.installedRoot(d) == root)
    }

    @Test func rejectsChecksumMismatch() async throws {
        let (url, _) = try Fixtures.makeTarball(rootSubpath: "pkg/wine", files: ["bin/wine"])
        let paths = AppPaths.temp()
        let inst = RuntimeInstaller(paths: paths, downloader: FakeDownloader(), runner: SystemProcessRunner())
        await #expect(throws: RuntimeError.self) { try await inst.install(descriptor(url, "00")) { _ in } }
        do {
            _ = try await inst.install(descriptor(url, "00")) { _ in }
        } catch let e as RuntimeError {
            guard case .checksumMismatch(expected: "00", actual: _) = e else { Issue.record("wrong error \(e)"); return }
        }
        #expect(!FileManager.default.fileExists(atPath: paths.runtime("w1").path))
    }

    @Test func installIsAtomicWhenExtractionFails() async throws {
        let paths = AppPaths.temp()
        let inst = RuntimeInstaller(paths: paths, downloader: FakeDownloader(), runner: SystemProcessRunner())
        let (bad, badSha) = try Fixtures.makeGarbage()
        let d = descriptor(bad, badSha)
        do {
            _ = try await inst.install(d) { _ in }
            Issue.record("expected failure")
        } catch let e as RuntimeError {
            guard case .extractionFailed = e else { Issue.record("wrong error \(e)"); return }
        }
        #expect(await inst.installedRoot(d) == nil)
        let leftovers = (try? FileManager.default.contentsOfDirectory(atPath: paths.runtimes.path)) ?? []
        #expect(leftovers.isEmpty)

        let (good, goodSha) = try Fixtures.makeTarball(rootSubpath: "pkg/wine", files: ["bin/wine"])
        let root = try await inst.install(descriptor(good, goodSha)) { _ in }
        #expect(FileManager.default.fileExists(atPath: root.appending(path: "bin/wine").path))
    }

    @Test func missingRootIsRejected() async throws {
        let (url, sha) = try Fixtures.makeTarball(rootSubpath: "other/thing", files: ["x"])
        let paths = AppPaths.temp()
        let inst = RuntimeInstaller(paths: paths, downloader: FakeDownloader(), runner: SystemProcessRunner())
        await #expect(throws: RuntimeError.missingRoot("pkg/wine")) { try await inst.install(descriptor(url, sha)) { _ in } }
        #expect(!FileManager.default.fileExists(atPath: paths.runtime("w1").path))
    }

    @Test func secondInstallDoesNotDownload() async throws {
        let (url, sha) = try Fixtures.makeTarball(rootSubpath: "pkg/wine", files: ["bin/wine"])
        let dl = FakeDownloader()
        let inst = RuntimeInstaller(paths: .temp(), downloader: dl, runner: SystemProcessRunner())
        _ = try await inst.install(descriptor(url, sha)) { _ in }
        _ = try await inst.install(descriptor(url, sha)) { _ in }
        #expect(dl.calls == 1)
    }

    @Test func installRemovesQuarantine() async throws {
        let (url, sha) = try Fixtures.makeTarball(rootSubpath: "pkg/wine", files: ["bin/wine"], quarantine: true)
        let inst = RuntimeInstaller(paths: .temp(), downloader: FakeDownloader(), runner: SystemProcessRunner())
        let root = try await inst.install(descriptor(url, sha)) { _ in }
        let status = try Fixtures.run("/usr/bin/xattr", ["-p", "com.apple.quarantine", root.appending(path: "bin/wine").path])
        #expect(status != 0)
    }

    @Test func pinnedRuntimes() {
        #expect(Runtimes.wine.id == "wine-cx-26.3.0-2")
        #expect(Runtimes.wine.url.absoluteString == "https://github.com/unfresh25/Unbound/releases/download/wine-cx-26.3.0-2/wine-cx-26.3.0-2-macos-x64.tar.xz")
        #expect(Runtimes.wine.sha256 == "900fdf5f2a8afc2991fa012b96acaef8a563f434d3974d9a3b378b83bf5cd750")
        #expect(Runtimes.wine.rootSubpath == "wine")
        #expect(Runtimes.dxvk.sha256 == "acd1520ad105d8ef124a09c8e11a259a5dc8bdc565ad18e0e52693f9807b2477")
        #expect(Runtimes.dxvk.rootSubpath == "dxvk-macOS-async-v1.10.3-20230507-repack")
    }
}
