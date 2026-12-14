import Foundation

public enum WineEnvironment {
    static let crashDebuggerOff = "winedbg.exe=d"

    /// Environment for running Wine in `prefix`. `backend` must already be resolved.
    public static func make(wine: WineInstallation, prefix: URL, backend: GraphicsBackend,
                            base: [String: String]) -> [String: String] {
        let root = wine.serving(backend).root
        var env = base
        env["WINEPREFIX"] = prefix.path
        env["WINEDEBUG"] = "-all"
        // CrossOver's Wine implements msync (Mach semaphores), not esync.
        env["WINEMSYNC"] = "1"
        let bin = root.appending(path: "bin").path
        env["PATH"] = [bin, base["PATH"]].compactMap { $0 }.joined(separator: ":")
        // LANG is left alone: without it Wine takes the language from the Mac's settings.
        // Wine dlopens FreeType, GnuTLS, SDL2 and MoltenVK by name; ours are bundled in <root>/lib.
        // SIP strips DYLD_* when a protected binary (/bin/sh, env, nohup…) is in the launch
        // chain, so Wine must be exec'd directly.
        env["DYLD_FALLBACK_LIBRARY_PATH"] = root.appending(path: "lib").path + ":/usr/lib"
        // Games' videos: GStreamer looks for its plugins only inside this Wine, never in a copy
        // installed on the Mac, and keeps its index in the bottle.
        env["GST_PLUGIN_SYSTEM_PATH_1_0"] = root.appending(path: "lib/gstreamer/gstreamer-1.0").path
        env["GST_REGISTRY_1_0"] = prefix.appending(path: "gstreamer-registry.bin").path
        env["GST_REGISTRY_FORK"] = "no"
        // Never start Wine's crash debugger: a crash loop once spawned thousands of
        // winedbg processes and froze the Mac. A crashing program just exits.
        var overrides = [crashDebuggerOff]
        switch backend {
        case .dxvk:
            overrides.append("d3d9,d3d10core,d3d11,dxgi=n,b")
            env["DXVK_ASYNC"] = "1"
        case .wined3d:
            overrides.append("d3d9,d3d10core,d3d11,dxgi=b")
        case .d3dMetal:
            // Apple's are Wine builtins. 32-bit games, which D3DMetal doesn't serve, go on to the bottle's DXVK.
            overrides.append("d3d9=n,b;d3d11,d3d12,dxgi=b,n")
            env["DXVK_ASYNC"] = "1"
            env["CX_ACTIVE_GRAPHICS_BACKEND"] = "d3dmetal"
            env["CX_APPLEGPTK_LIBD3DSHARED_PATH"] = root.appending(path: "lib/external/libd3dshared.dylib").path
            // Many DirectX 12 games need AVX, which Rosetta has but doesn't announce.
            env["ROSETTA_ADVERTISE_AVX"] = "1"
        case .automatic:
            break
        }
        // Without D3DMetal, DirectX 12 goes through vkd3d on MoltenVK, which can't build many
        // games' pipelines. With it disabled, engines such as Godot fall back to Vulkan.
        if backend == .dxvk || backend == .wined3d {
            overrides.append("d3d12,d3d12core=")
        }
        env["WINEDLLOVERRIDES"] = overrides.joined(separator: ";")
        return env
    }
}
