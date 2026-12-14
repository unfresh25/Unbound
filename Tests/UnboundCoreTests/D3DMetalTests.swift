import Foundation
import Testing
@testable import UnboundCore

@Suite struct D3DMetalTests {
    let paths = AppPaths.temp()
    var d3dMetal: D3DMetal { D3DMetal(paths: paths) }

    func put(_ url: URL, _ text: String = "x") throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(text.utf8).write(to: url)
    }

    func read(_ url: URL) throws -> String { String(decoding: try Data(contentsOf: url), as: UTF8.self) }

    /// Apple's `lib` folder as it comes in the disk image.
    @discardableResult
    func appleLibrary(at lib: URL, text: String = "apple") throws -> URL {
        try put(lib.appending(path: "external/libd3dshared.dylib"), text)
        try put(lib.appending(path: "external/D3DMetal.framework/Versions/A/D3DMetal"), text)
        for dll in ["d3d11.dll", "d3d12.dll", "dxgi.dll"] { try put(lib.appending(path: "wine/x86_64-windows/\(dll)"), text) }
        let unix = lib.appending(path: "wine/x86_64-unix")
        try FileManager.default.createDirectory(at: unix, withIntermediateDirectories: true)
        for so in ["d3d11.so", "d3d12.so", "dxgi.so"] {
            try FileManager.default.createSymbolicLink(atPath: unix.appending(path: so).path,
                                                       withDestinationPath: "../../external/libd3dshared.dylib")
        }
        return lib
    }

    func installedWine() throws -> WineInstallation {
        let root = paths.runtime("wine-1").appending(path: "wine")
        try put(root.appending(path: "bin/wine"), "wine")
        for dll in ["d3d11.dll", "d3d12.dll", "dxgi.dll", "kernel32.dll"] {
            try put(root.appending(path: "lib/wine/x86_64-windows/\(dll)"), "wine")
            try put(root.appending(path: "lib/wine/i386-windows/\(dll)"), "wine")
        }
        try put(root.appending(path: "lib/wine/x86_64-unix/ntdll.so"), "wine")
        return WineInstallation(root: root)
    }

    @Test func findsApplesFolderInsideTheDiskImage() throws {
        let volume = try Fixtures.tempDir()
        #expect(D3DMetal.library(in: volume) == nil)
        let lib = try appleLibrary(at: volume.appending(path: "redist/lib"))
        #expect(D3DMetal.library(in: volume)?.standardizedFileURL == lib.standardizedFileURL)
        #expect(D3DMetal.library(in: lib)?.standardizedFileURL == lib.standardizedFileURL)
    }

    @Test func anIncompleteFolderIsNotIt() throws {
        let volume = try Fixtures.tempDir()
        let lib = try appleLibrary(at: volume.appending(path: "redist/lib"))
        try FileManager.default.removeItem(at: lib.appending(path: "wine/x86_64-windows/d3d12.dll"))
        #expect(D3DMetal.library(in: volume) == nil)
    }

    @Test func withoutItWineStaysAsItWas() throws {
        let wine = try installedWine()
        #expect(!d3dMetal.isInstalled)
        #expect(try d3dMetal.prepare(wine) == wine)
        #expect(throws: D3DMetalError.notFound) { try d3dMetal.install(from: paths.root) }
    }

    @Test func itGoesInACopyOfWineAndTheOriginalIsUntouched() throws {
        let wine = try installedWine()
        try d3dMetal.install(from: appleLibrary(at: try Fixtures.tempDir().appending(path: "redist/lib")))
        #expect(d3dMetal.isInstalled)
        let root = try #require(try d3dMetal.prepare(wine).d3dMetalRoot)
        let windows = root.appending(path: "lib/wine/x86_64-windows")
        #expect(try read(windows.appending(path: "d3d12.dll")) == "apple")
        #expect(try read(windows.appending(path: "dxgi.dll")) == "apple")
        #expect(try read(windows.appending(path: "kernel32.dll")) == "wine")
        // The link still reaches Apple's library from its new place.
        #expect(try read(root.appending(path: "lib/wine/x86_64-unix/d3d12.so")) == "apple")
        #expect(try read(root.appending(path: "bin/wine")) == "wine")
        #expect(try read(wine.root.appending(path: "lib/wine/x86_64-windows/d3d12.dll")) == "wine")
    }

    /// D3DMetal is 64-bit only: 32-bit games must fall back to the bottle's DXVK, not to Wine's slower d3d11.
    @Test func thirtyTwoBitGamesStillReachDXVK() throws {
        let wine = try installedWine()
        try d3dMetal.install(from: appleLibrary(at: try Fixtures.tempDir().appending(path: "redist/lib")))
        let root = try #require(try d3dMetal.prepare(wine).d3dMetalRoot)
        let fm = FileManager.default
        #expect(!fm.fileExists(atPath: root.appending(path: "lib/wine/i386-windows/d3d11.dll").path))
        #expect(fm.fileExists(atPath: root.appending(path: "lib/wine/i386-windows/dxgi.dll").path))
        #expect(fm.fileExists(atPath: wine.root.appending(path: "lib/wine/i386-windows/d3d11.dll").path))
    }

    @Test func aNewerVersionReplacesTheCopy() throws {
        let wine = try installedWine()
        try d3dMetal.install(from: appleLibrary(at: try Fixtures.tempDir().appending(path: "lib"), text: "v3"))
        _ = try d3dMetal.prepare(wine)
        try d3dMetal.install(from: appleLibrary(at: try Fixtures.tempDir().appending(path: "lib"), text: "v4"))
        let root = try #require(try d3dMetal.prepare(wine).d3dMetalRoot)
        #expect(try read(root.appending(path: "lib/wine/x86_64-windows/d3d12.dll")) == "v4")
    }

    @Test func removingItGoesBackToPlainWine() throws {
        let wine = try installedWine()
        try d3dMetal.install(from: appleLibrary(at: try Fixtures.tempDir().appending(path: "lib")))
        let root = try #require(try d3dMetal.prepare(wine).d3dMetalRoot)
        try d3dMetal.remove()
        #expect(!d3dMetal.isInstalled)
        #expect(try d3dMetal.prepare(wine) == wine)
        #expect(!FileManager.default.fileExists(atPath: root.path))
        #expect(FileManager.default.fileExists(atPath: wine.wine.path))
    }

    @Test func gamesLaunchWithTheCopyAndItsEnvironment() throws {
        let metal = WineInstallation(root: URL(filePath: "/R/wine"), d3dMetalRoot: URL(filePath: "/M/wine"))
        let launcher = Launcher(paths: paths, wine: metal, runner: FakeProcessRunner())
        var bottle = Bottle(id: "b", name: "B", createdAt: .distantPast)
        bottle.dxvkInstalled = true
        let spec = launcher.spec(for: URL(filePath: "/g/game.exe"), arguments: [], in: bottle)
        #expect(spec.executable == URL(filePath: "/M/wine/bin/wine"))
        #expect(spec.environment["CX_ACTIVE_GRAPHICS_BACKEND"] == "d3dmetal")
        #expect(spec.environment["CX_APPLEGPTK_LIBD3DSHARED_PATH"] == "/M/wine/lib/external/libd3dshared.dylib")
        #expect(spec.environment["DYLD_FALLBACK_LIBRARY_PATH"] == "/M/wine/lib:/usr/lib")
        #expect(spec.environment["ROSETTA_ADVERTISE_AVX"] == "1")
        #expect(spec.environment["WINEDLLOVERRIDES"] == "winedbg.exe=d;d3d9=n,b;d3d11,d3d12,dxgi=b,n")

        bottle.backend = .dxvk
        let dxvk = launcher.spec(for: URL(filePath: "/g/game.exe"), arguments: [], in: bottle)
        #expect(dxvk.executable == URL(filePath: "/R/wine/bin/wine"))
        #expect(dxvk.environment["CX_ACTIVE_GRAPHICS_BACKEND"] == nil)
        #expect(dxvk.environment["CX_APPLEGPTK_LIBD3DSHARED_PATH"] == nil)
    }

    @Test func aBottleThatAsksForItFallsBackWhenItIsGone() {
        #expect(GraphicsBackend.d3dMetal.resolved(dxvkInstalled: true, d3dMetalAvailable: false) == .dxvk)
        #expect(GraphicsBackend.d3dMetal.resolved(dxvkInstalled: false, d3dMetalAvailable: false) == .wined3d)
        #expect(GraphicsBackend.d3dMetal.resolved(dxvkInstalled: true, d3dMetalAvailable: true) == .d3dMetal)
    }

    /// Steam's games inherit its environment, so one opened before D3DMetal was added has to restart.
    @Test func steamOpenedWithTheOtherGraphicsCountsAsForeign() {
        let prefix = URL(filePath: "/B/steam")
        func steam(_ extra: [String: String]) -> [ProcessSnapshot] {
            [ProcessSnapshot(pid: 1, arguments: [#"C:\Program Files (x86)\Steam\steam.exe"#],
                             environment: ["WINEPREFIX": "/B/steam", "WINEMSYNC": "1"].merging(extra) { $1 })]
        }
        let metal = ["CX_ACTIVE_GRAPHICS_BACKEND": "d3dmetal"]
        #expect(GameDetector.steamEnvironment(prefix: prefix, d3dMetal: true, in: steam(metal)) == .unbound)
        #expect(GameDetector.steamEnvironment(prefix: prefix, d3dMetal: true, in: steam([:])) == .foreign)
        #expect(GameDetector.steamEnvironment(prefix: prefix, d3dMetal: false, in: steam(metal)) == .foreign)
        #expect(GameDetector.steamEnvironment(prefix: prefix, d3dMetal: false, in: steam([:])) == .unbound)
    }
}
