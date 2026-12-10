import Foundation

public enum WineEnvironment {
    static let crashDebuggerOff = "winedbg.exe=d"

    /// Environment for running Wine in `prefix`. `backend` must already be resolved.
    public static func make(wine: WineInstallation, prefix: URL, backend: GraphicsBackend,
                            base: [String: String]) -> [String: String] {
        var env = base
        env["WINEPREFIX"] = prefix.path
        env["WINEDEBUG"] = "-all"
        env["WINEESYNC"] = "1"
        let bin = wine.root.appending(path: "bin").path
        env["PATH"] = [bin, base["PATH"]].compactMap { $0 }.joined(separator: ":")
        // LANG is left alone: without it Wine takes the language from the Mac's settings.
        // Wine dlopens FreeType, GnuTLS, SDL2 and MoltenVK by name; ours are bundled in <root>/lib.
        // SIP strips DYLD_* when a protected binary (/bin/sh, env, nohup…) is in the launch
        // chain, so Wine must be exec'd directly.
        env["DYLD_FALLBACK_LIBRARY_PATH"] = wine.root.appending(path: "lib").path + ":/usr/lib"
        // The Vulkan loader needs an ICD manifest to find MoltenVK; without it DXVK has no adapter.
        let icd = wine.root.appending(path: "share/vulkan/icd.d/MoltenVK_icd.json").path
        env["VK_DRIVER_FILES"] = icd
        env["VK_ICD_FILENAMES"] = icd  // older loaders
        // Never start Wine's crash debugger: a crash loop once spawned thousands of
        // winedbg processes and froze the Mac. A crashing program just exits.
        var overrides = [crashDebuggerOff]
        switch backend {
        case .dxvk:
            overrides.append("d3d9,d3d10core,d3d11,dxgi=n,b")
            env["DXVK_ASYNC"] = "1"
        case .wined3d:
            overrides.append("d3d9,d3d10core,d3d11,dxgi=b")
        case .d3dMetal, .automatic:
            break
        }
        env["WINEDLLOVERRIDES"] = overrides.joined(separator: ";")
        return env
    }
}
