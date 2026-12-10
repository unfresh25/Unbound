import Foundation
import Testing
@testable import UnboundCore

@Suite struct WineEnvironmentTests {
    @Test func automaticPrefersDxvkWhenInstalled() {
        #expect(GraphicsBackend.automatic.resolved(dxvkInstalled: true, d3dMetalAvailable: false) == .dxvk)
        #expect(GraphicsBackend.automatic.resolved(dxvkInstalled: false, d3dMetalAvailable: false) == .wined3d)
        #expect(GraphicsBackend.dxvk.resolved(dxvkInstalled: false, d3dMetalAvailable: false) == .wined3d)
        #expect(GraphicsBackend.automatic.resolved(dxvkInstalled: true, d3dMetalAvailable: true) == .d3dMetal)
        #expect(GraphicsBackend.wined3d.resolved(dxvkInstalled: true, d3dMetalAvailable: true) == .wined3d)
    }

    @Test func installationPaths() {
        let w = WineInstallation(root: URL(filePath: "/R/wine"))
        #expect(w.wine == URL(filePath: "/R/wine/bin/wine"))
        #expect(w.wineserver == URL(filePath: "/R/wine/bin/wineserver"))
    }

    @Test func dxvkEnvironment() {
        let w = WineInstallation(root: URL(filePath: "/R/Wine Staging.app/wine"))
        let env = WineEnvironment.make(wine: w, prefix: URL(filePath: "/B/x"), backend: .dxvk, base: ["PATH": "/usr/bin"])
        #expect(env["WINEPREFIX"] == "/B/x")
        #expect(env["WINEDEBUG"] == "-all")
        #expect(env["WINEDLLOVERRIDES"] == "winedbg.exe=d;d3d9,d3d10core,d3d11,dxgi=n,b")
        #expect(env["DXVK_ASYNC"] == "1")
        #expect(env["WINEESYNC"] == "1")
        #expect(env["PATH"] == "/R/Wine Staging.app/wine/bin:/usr/bin")
        #expect(env["LANG"] == nil)  // Wine reads the Mac's language itself
    }

    @Test func wined3dEnvironment() {
        let env = WineEnvironment.make(wine: .fake, prefix: URL(filePath: "/B/x"), backend: .wined3d, base: ["LANG": "en_US.UTF-8"])
        #expect(env["WINEDLLOVERRIDES"] == "winedbg.exe=d;d3d9,d3d10core,d3d11,dxgi=b")
        #expect(env["DXVK_ASYNC"] == nil)
        #expect(env["LANG"] == "en_US.UTF-8")
    }

    /// A crashing program must not start Wine's debugger: a crash loop once spawned
    /// thousands of winedbg processes and froze the Mac.
    @Test func crashDebuggerIsAlwaysDisabled() {
        for backend in [GraphicsBackend.d3dMetal, .automatic] {
            let env = WineEnvironment.make(wine: .fake, prefix: URL(filePath: "/B/x"), backend: backend, base: [:])
            #expect(env["WINEDLLOVERRIDES"] == "winedbg.exe=d")
        }
    }

    /// Without an ICD manifest the Vulkan loader finds no driver and DXVK gets no adapter.
    @Test func vulkanLoaderFindsBundledMoltenVK() {
        let w = WineInstallation(root: URL(filePath: "/R/wine"))
        let env = WineEnvironment.make(wine: w, prefix: URL(filePath: "/B/x"), backend: .dxvk, base: [:])
        #expect(env["VK_DRIVER_FILES"] == "/R/wine/share/vulkan/icd.d/MoltenVK_icd.json")
        #expect(env["VK_ICD_FILENAMES"] == "/R/wine/share/vulkan/icd.d/MoltenVK_icd.json")
    }

    @Test func bundledLibrariesComeFirst() {
        let w = WineInstallation(root: URL(filePath: "/R/wine"))
        let env = WineEnvironment.make(wine: w, prefix: URL(filePath: "/B/x"), backend: .wined3d, base: [:])
        #expect(env["DYLD_FALLBACK_LIBRARY_PATH"] == "/R/wine/lib:/usr/lib")
    }
}
