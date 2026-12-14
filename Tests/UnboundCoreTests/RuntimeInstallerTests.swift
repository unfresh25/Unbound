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

    // MARK: - Updating

    /// Installs a made-up runtime and returns its descriptor.
    func installed(_ id: String, version: String, kind: RuntimeKind = .wine, with inst: RuntimeInstaller) async throws -> RuntimeDescriptor {
        let (url, sha) = try Fixtures.makeTarball(rootSubpath: "wine", files: ["bin/wine"])
        let d = RuntimeDescriptor(id: id, kind: kind, version: version, url: url, sha256: sha, rootSubpath: "wine")
        _ = try await inst.install(d) { _ in }
        return d
    }

    /// After an Unbound update pins a newer Wine, games keep opening with the one already there.
    @Test func findsTheNewestEarlierVersion() async throws {
        let paths = AppPaths.temp()
        let inst = RuntimeInstaller(paths: paths, downloader: FakeDownloader(), runner: SystemProcessRunner())
        let pinned = RuntimeDescriptor(id: "wine-11", kind: .wine, version: "11", url: URL(filePath: "/none"), sha256: "x", rootSubpath: "wine")
        #expect(await inst.earlierRoot(than: pinned) == nil)
        _ = try await installed("wine-9", version: "9", with: inst)
        _ = try await installed("wine-10", version: "10", with: inst)
        _ = try await installed("dxvk-99", version: "99", kind: .dxvk, with: inst)
        #expect(await inst.earlierRoot(than: pinned) == paths.runtime("wine-10").appending(path: "wine"))
    }

    @Test func removesEarlierVersionsNothingIsUsing() async throws {
        let paths = AppPaths.temp()
        let inst = RuntimeInstaller(paths: paths, downloader: FakeDownloader(), runner: SystemProcessRunner())
        for v in ["9", "10"] { _ = try await installed("wine-\(v)", version: v, with: inst) }
        _ = try await installed("dxvk-1", version: "1", kind: .dxvk, with: inst)
        let pinned = try await installed("wine-11", version: "11", with: inst)
        for id in ["wine-9+d3dmetal", "wine-11+d3dmetal"] {
            try FileManager.default.createDirectory(at: paths.runtime(id), withIntermediateDirectories: true)
        }
        let busy = paths.runtime("wine-10")
        await inst.removeEarlierVersions(than: pinned) { $0 == busy }
        let left = try FileManager.default.contentsOfDirectory(atPath: paths.runtimes.path).sorted()
        #expect(left == ["dxvk-1", "wine-10", "wine-11", "wine-11+d3dmetal"])
    }

    /// While the pinned version isn't there, the earlier one is all there is.
    @Test func keepsEarlierVersionsUntilThePinnedOneIsInstalled() async throws {
        let paths = AppPaths.temp()
        let inst = RuntimeInstaller(paths: paths, downloader: FakeDownloader(), runner: SystemProcessRunner())
        _ = try await installed("wine-10", version: "10", with: inst)
        let pinned = RuntimeDescriptor(id: "wine-11", kind: .wine, version: "11", url: URL(filePath: "/none"), sha256: "x", rootSubpath: "wine")
        await inst.removeEarlierVersions(than: pinned) { _ in false }
        #expect(FileManager.default.fileExists(atPath: paths.runtime("wine-10").path))
    }

    @Test func pinnedRuntimes() {
        #expect(Runtimes.wine.id == "wine-cx-26.3.0-3")
        #expect(Runtimes.wine.url.absoluteString == "https://github.com/unfresh25/Unbound/releases/download/wine-cx-26.3.0-3/wine-cx-26.3.0-3-macos-x64.tar.xz")
        #expect(Runtimes.wine.sha256 == "80941e98ceac83c3e40e88642515b741cd7bcfeb343e5f0f8d7c72814fbfbf0d")
        #expect(Runtimes.wine.rootSubpath == "wine")
        #expect(Runtimes.dxvk.sha256 == "acd1520ad105d8ef124a09c8e11a259a5dc8bdc565ad18e0e52693f9807b2477")
        #expect(Runtimes.dxvk.rootSubpath == "dxvk-macOS-async-v1.10.3-20230507-repack")
    }
}
