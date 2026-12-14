import Foundation

public struct Launcher: Sendable {
    private let paths: AppPaths
    private let wine: WineInstallation
    private let runner: any ProcessRunner
    private let now: @Sendable () -> Date

    public init(paths: AppPaths, wine: WineInstallation, runner: any ProcessRunner,
                now: @escaping @Sendable () -> Date = Date.init) {
        self.paths = paths
        self.wine = wine
        self.runner = runner
        self.now = now
    }

    public func spec(for exe: URL, arguments: [String], in bottle: Bottle) -> ProcessSpec {
        let backend = bottle.backend.resolved(dxvkInstalled: bottle.dxvkInstalled, d3dMetalAvailable: wine.d3dMetalRoot != nil)
        let env = WineEnvironment.make(wine: wine, prefix: paths.bottle(bottle.id), backend: backend,
                                       base: ProcessInfo.processInfo.environment)
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(identifier: "UTC")
        formatter.dateFormat = "yyyyMMdd-HHmmss"
        let logName = "\(formatter.string(from: now()))-\(exe.deletingPathExtension().lastPathComponent).log"
        return ProcessSpec(executable: wine.serving(backend).wine,
                           arguments: [exe.path] + arguments,
                           environment: env,
                           workingDirectory: exe.deletingLastPathComponent(),
                           logFile: paths.logs.appending(path: bottle.id).appending(path: logName))
    }

    /// A Wine builtin command such as `reg` or `wineboot`, with the bottle's environment and no log.
    public func builtinSpec(_ arguments: [String], in bottle: Bottle) -> ProcessSpec {
        let backend = bottle.backend.resolved(dxvkInstalled: bottle.dxvkInstalled, d3dMetalAvailable: wine.d3dMetalRoot != nil)
        let env = WineEnvironment.make(wine: wine, prefix: paths.bottle(bottle.id), backend: backend,
                                       base: ProcessInfo.processInfo.environment)
        return ProcessSpec(executable: wine.serving(backend).wine, arguments: arguments, environment: env)
    }

    public func launch(_ exe: URL, arguments: [String], in bottle: Bottle) throws -> any RunningProcess {
        let s = spec(for: exe, arguments: arguments, in: bottle)
        if let log = s.logFile {
            try FileManager.default.createDirectory(at: log.deletingLastPathComponent(), withIntermediateDirectories: true)
        }
        return try runner.start(s)
    }
}
