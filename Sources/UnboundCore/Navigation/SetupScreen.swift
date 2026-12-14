import Foundation

/// The first-launch setup: welcome (and Rosetta if it's missing), Wine and DXVK, D3DMetal, Steam.
/// D3DMetal and Steam can be skipped, and so can all of it.
public struct SetupScreen: Sendable, Equatable {
    public enum Part: Sendable, Equatable {
        case rosetta, runtimes
    }

    public enum Step: Sendable, Equatable {
        case welcome
        case rosetta
        case runtimes(Double)
        case failed(Part)
        /// `D3DMetalGuide` takes over until it closes.
        case d3dMetal
        case steam
        case done
    }

    public enum Option: Sendable, Equatable {
        case start, retry, installSteam, skip, enter
    }

    public enum Command: Sendable, Equatable {
        case installRosetta, installRuntimes, showD3DMetal, installSteam
        /// Leave the setup for good.
        case finish
    }

    public private(set) var step: Step = .welcome
    public private(set) var focused = 0
    public let rosettaInstalled: Bool

    public init(rosettaInstalled: Bool) {
        self.rosettaInstalled = rosettaInstalled
    }

    public var options: [Option] {
        switch step {
        case .welcome: [.start, .skip]
        case .rosetta, .runtimes, .d3dMetal: []
        case .failed: [.retry, .skip]
        case .steam: [.installSteam, .skip]
        case .done: [.enter]
        }
    }

    public mutating func handle(_ action: ConsoleAction) -> Command? {
        guard !options.isEmpty else { return nil }
        switch action {
        case .left, .up: focused = max(focused - 1, 0)
        case .right, .down: focused = min(focused + 1, options.count - 1)
        case .confirm: return choose(options[focused])
        // Back never throws the setup away from its first screen; the owner picks "Ahora no".
        case .back where step != .welcome: return choose(step == .done ? .enter : .skip)
        default: break
        }
        return nil
    }

    public mutating func focus(_ index: Int) {
        if options.indices.contains(index) { focused = index }
    }

    // MARK: - What the app reports

    public mutating func rosettaFinished(success: Bool) -> Command? {
        guard step == .rosetta else { return nil }
        go(to: success ? .runtimes(0) : .failed(.rosetta))
        return success ? .installRuntimes : nil
    }

    public mutating func progress(_ value: Double) {
        if case .runtimes = step { step = .runtimes(value) }
    }

    public mutating func runtimesFinished(success: Bool, d3dMetalInstalled: Bool) -> Command? {
        guard case .runtimes = step else { return nil }
        guard success else {
            go(to: .failed(.runtimes))
            return nil
        }
        go(to: d3dMetalInstalled ? .steam : .d3dMetal)
        return d3dMetalInstalled ? nil : .showD3DMetal
    }

    public mutating func d3dMetalFinished(steamInstalled: Bool) {
        guard step == .d3dMetal else { return }
        go(to: steamInstalled ? .done : .steam)
    }

    public mutating func steamFinished() {
        guard step == .steam else { return }
        go(to: .done)
    }

    // MARK: - Only the first time

    /// Someone with Steam or a game in Unbound already knows the place.
    public static func isNeeded(paths: AppPaths, hasSteam: Bool, hasGames: Bool) -> Bool {
        !hasSteam && !hasGames && !FileManager.default.fileExists(atPath: paths.setupDone.path)
    }

    public static func markDone(paths: AppPaths) throws {
        try FileManager.default.createDirectory(at: paths.root, withIntermediateDirectories: true)
        try Data().write(to: paths.setupDone)
    }

    // MARK: - Private

    private mutating func choose(_ option: Option) -> Command? {
        switch (option, step) {
        case (.start, _):
            go(to: rosettaInstalled ? .runtimes(0) : .rosetta)
            return rosettaInstalled ? .installRuntimes : .installRosetta
        case (.retry, .failed(.rosetta)):
            go(to: .rosetta)
            return .installRosetta
        case (.retry, _):
            go(to: .runtimes(0))
            return .installRuntimes
        case (.installSteam, _):
            return .installSteam
        case (.skip, .steam):
            go(to: .done)
            return nil
        case (.skip, _), (.enter, _):
            return .finish
        }
    }

    private mutating func go(to step: Step) {
        self.step = step
        focused = 0
    }
}
