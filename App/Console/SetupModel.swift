import AppKit
import Foundation
import Observation
import OSLog
import UnboundCore

/// Does the work behind the first-launch setup and the D3DMetal guide. The guide also opens on its
/// own from the menu; then there's no setup behind it.
@Observable
final class SetupModel {
    private(set) var screen: SetupScreen?
    private(set) var guide: D3DMetalGuide?

    var isShowing: Bool { screen != nil || guide != nil }

    @ObservationIgnored weak var console: ConsoleModel?
    @ObservationIgnored private let paths: AppPaths
    @ObservationIgnored private let runner: any ProcessRunner
    @ObservationIgnored private var search: Task<Void, Never>?
    @ObservationIgnored private let log = Logger(subsystem: "io.github.unbound", category: "setup")

    init(paths: AppPaths, runner: any ProcessRunner) {
        self.paths = paths
        self.runner = runner
    }

    // MARK: - Showing

    func startIfNeeded(hasSteam: Bool, hasGames: Bool) {
        guard screen == nil, SetupScreen.isNeeded(paths: paths, hasSteam: hasSteam, hasGames: hasGames) else { return }
        screen = SetupScreen(rosettaInstalled: Rosetta.isInstalled)
    }

    /// From the menu, on its own.
    func showGuide() {
        guard guide == nil else { return }
        guide = D3DMetalGuide()
    }

    // MARK: - Input

    func handle(_ action: ConsoleAction) {
        if guide != nil {
            perform(guide?.handle(action))
        } else {
            perform(screen?.handle(action))
        }
    }

    /// A click on the option at `index`.
    func choose(_ index: Int) {
        if guide != nil { guide?.focus(index) } else { screen?.focus(index) }
        handle(.confirm)
    }

    /// Steam got installed from the setup's own step.
    func steamInstalled() {
        screen?.steamFinished()
    }

    // MARK: - Setup

    private func perform(_ command: SetupScreen.Command?) {
        switch command {
        case .installRosetta:
            Task {
                var success = true
                do {
                    try await Rosetta.install(runner: runner)
                } catch {
                    log.error("Rosetta install failed: \(String(describing: error), privacy: .public)")
                    success = false
                }
                perform(screen?.rosettaFinished(success: success))
            }
        case .installRuntimes:
            Task {
                let success = await console?.installRuntimes { value in
                    Task { @MainActor in self.screen?.progress(value) }
                } ?? false
                perform(screen?.runtimesFinished(success: success, d3dMetalInstalled: D3DMetal(paths: paths).isInstalled))
            }
        case .showD3DMetal:
            guide = D3DMetalGuide()
        case .installSteam:
            Task { await console?.installSteam() }
        case .finish:
            do {
                try SetupScreen.markDone(paths: paths)
            } catch {
                log.error("setup mark failed: \(String(describing: error), privacy: .public)")
            }
            screen = nil
        case nil:
            break
        }
    }

    // MARK: - D3DMetal

    private func perform(_ command: D3DMetalGuide.Command?) {
        switch command {
        case .openPage:
            NSWorkspace.shared.open(D3DMetalDisk.page)
        case .openDisk(let image):
            NSWorkspace.shared.open(image)
        case .copy(let volume):
            Task { await copy(from: volume) }
        case .close:
            guide = nil
            screen?.d3dMetalFinished(steamInstalled: console?.steam != nil)
        case nil:
            break
        }
        lookForDisk()
    }

    /// Looks every 2 s while the guide waits for the download or for its disk.
    private func lookForDisk() {
        guard guide?.isLooking == true else {
            search?.cancel()
            search = nil
            return
        }
        guard search == nil else { return }
        search = Task {
            while !Task.isCancelled, guide?.isLooking == true {
                if let found = await Self.findDisk(), !Task.isCancelled {
                    perform(guide?.found(found))
                }
                do { try await Task.sleep(for: .seconds(2)) } catch { return }
            }
        }
    }

    @concurrent
    private nonisolated static func findDisk() async -> D3DMetalGuide.Found? {
        if let volume = D3DMetalDisk.volume() { return .volume(volume) }
        return D3DMetalDisk.image(inDownloads: InstallerScanner.downloads).map { .diskImage($0) }
    }

    private func copy(from volume: URL) async {
        do {
            try await Self.install(D3DMetal(paths: paths), from: volume)
            await console?.d3dMetalAdded()
            guide?.finished(success: true)
            await Self.eject(volume)
        } catch {
            log.error("D3DMetal copy failed: \(String(describing: error), privacy: .public)")
            guide?.finished(success: false)
        }
        NSApp.activate()  // the browser or the Finder was in front
    }

    @concurrent
    private nonisolated static func install(_ d3dMetal: D3DMetal, from volume: URL) async throws {
        try d3dMetal.install(from: volume)
    }

    /// A disk that won't go (something still reads it) just stays open.
    @concurrent
    private nonisolated static func eject(_ volume: URL) async {
        try? NSWorkspace.shared.unmountAndEjectDevice(at: volume)
    }
}
