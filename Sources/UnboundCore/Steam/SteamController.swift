import Foundation

public enum SteamControllerError: Error, Equatable {
    case registry(exitCode: Int32)
}

/// What Unbound asks of Windows Steam. Every launch goes through `Launcher`, so Steam and the
/// games it starts inherit Unbound's environment (msync, MoltenVK, no crash debugger).
public struct SteamController: Sendable {
    static let runKey = #"HKCU\Software\Microsoft\Windows\CurrentVersion\Run"#

    public let install: SteamWindowsInstall
    private let launcher: Launcher
    private let bottles: BottleManager
    private let runner: any ProcessRunner

    public init(install: SteamWindowsInstall, launcher: Launcher, bottles: BottleManager, runner: any ProcessRunner) {
        self.install = install
        self.launcher = launcher
        self.bottles = bottles
        self.runner = runner
    }

    /// Starts the game through Steam. If Steam is already open, the request reaches it.
    public func play(appID: Int) async throws {
        try? await removeAutostart()  // a stale Run entry must not stop the player from playing
        _ = try launcher.launch(install.steamExe, arguments: ["-silent", "-applaunch", "\(appID)"], in: install.bottle)
    }

    /// Shows Steam's own window (store, downloads, sign-in).
    public func open() async throws {
        _ = try launcher.launch(install.steamExe, arguments: [], in: install.bottle)
    }

    public func uninstall(appID: Int) async throws {
        _ = try launcher.launch(install.steamExe, arguments: ["steam://uninstall/\(appID)"], in: install.bottle)
    }

    /// Steam adds itself to Windows startup, and `wineboot` would then start it without Unbound's environment.
    public func removeAutostart() async throws {
        let spec = launcher.builtinSpec(["reg", "delete", Self.runKey, "/v", "Steam", "/f"], in: install.bottle)
        let result = try await runner.run(spec)
        guard result.exitCode == 0 || result.exitCode == 1 else {  // 1: the value wasn't there
            throw SteamControllerError.registry(exitCode: result.exitCode)
        }
    }

    /// Ends Steam and everything else running in its bottle.
    public func close() async throws {
        try await bottles.killAll(in: install.bottle)
    }
}
