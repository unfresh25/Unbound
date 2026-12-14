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
        #expect(env["WINEDLLOVERRIDES"] == "winedbg.exe=d;d3d9,d3d10core,d3d11,dxgi=n,b;d3d12,d3d12core=")
        #expect(env["DXVK_ASYNC"] == "1")
        // CrossOver's Wine has msync (Mach semaphores), not esync; without it every wait goes through wineserver.
        #expect(env["WINEMSYNC"] == "1")
        #expect(env["WINEESYNC"] == nil)
        #expect(env["PATH"] == "/R/Wine Staging.app/wine/bin:/usr/bin")
        #expect(env["LANG"] == nil)  // Wine reads the Mac's language itself
    }

    /// Games' videos go through GStreamer, whose plugins come inside Wine. Without them a game
    /// that can't open its intro video may crash, as Monster Hunter Rise did.
    @Test func videoPluginsComeFromTheSameWineAsTheGame() {
        let w = WineInstallation(root: URL(filePath: "/R/wine"), d3dMetalRoot: URL(filePath: "/R/metal/wine"))
        let dxvk = WineEnvironment.make(wine: w, prefix: URL(filePath: "/B/x"), backend: .dxvk, base: [:])
        #expect(dxvk["GST_PLUGIN_SYSTEM_PATH_1_0"] == "/R/wine/lib/gstreamer/gstreamer-1.0")
        #expect(dxvk["GST_REGISTRY_1_0"] == "/B/x/gstreamer-registry.bin")
        #expect(dxvk["GST_REGISTRY_FORK"] == "no")
        let metal = WineEnvironment.make(wine: w, prefix: URL(filePath: "/B/x"), backend: .d3dMetal, base: [:])
        #expect(metal["GST_PLUGIN_SYSTEM_PATH_1_0"] == "/R/metal/wine/lib/gstreamer/gstreamer-1.0")
    }

    @Test func wined3dEnvironment() {
        let env = WineEnvironment.make(wine: .fake, prefix: URL(filePath: "/B/x"), backend: .wined3d, base: ["LANG": "en_US.UTF-8"])
        #expect(env["WINEDLLOVERRIDES"] == "winedbg.exe=d;d3d9,d3d10core,d3d11,dxgi=b;d3d12,d3d12core=")
        #expect(env["DXVK_ASYNC"] == nil)
        #expect(env["LANG"] == "en_US.UTF-8")
    }

    /// A crashing program must not start Wine's debugger: a crash loop once spawned
    /// thousands of winedbg processes and froze the Mac.
    @Test func crashDebuggerIsAlwaysDisabled() {
        for backend in [GraphicsBackend.d3dMetal, .automatic] {
            let env = WineEnvironment.make(wine: .fake, prefix: URL(filePath: "/B/x"), backend: backend, base: [:])
            #expect(env["WINEDLLOVERRIDES"]?.hasPrefix("winedbg.exe=d") == true)
        }
    }

    /// Without D3DMetal, DirectX 12 runs through vkd3d on MoltenVK, which can't build many games'
    /// pipelines (Just Volleyball closes at launch). Disabling it makes engines fall back to Vulkan.
    @Test func directX12IsOffWithoutD3DMetal() {
        let dxvk = WineEnvironment.make(wine: .fake, prefix: URL(filePath: "/B/x"), backend: .dxvk, base: [:])
        let wined3d = WineEnvironment.make(wine: .fake, prefix: URL(filePath: "/B/x"), backend: .wined3d, base: [:])
        #expect(dxvk["WINEDLLOVERRIDES"]?.contains("d3d12,d3d12core=") == true)
        #expect(wined3d["WINEDLLOVERRIDES"]?.contains("d3d12,d3d12core=") == true)
        let metal = WineEnvironment.make(wine: .fake, prefix: URL(filePath: "/B/x"), backend: .d3dMetal, base: [:])
        #expect(metal["WINEDLLOVERRIDES"]?.contains("d3d12,d3d12core=") == false)
    }

    @Test func bundledLibrariesComeFirst() {
        let w = WineInstallation(root: URL(filePath: "/R/wine"))
        let env = WineEnvironment.make(wine: w, prefix: URL(filePath: "/B/x"), backend: .wined3d, base: [:])
        #expect(env["DYLD_FALLBACK_LIBRARY_PATH"] == "/R/wine/lib:/usr/lib")
    }
}
