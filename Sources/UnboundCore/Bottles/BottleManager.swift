import Foundation

public enum BottleError: Error, Equatable {
    case initFailed(exitCode: Int32, output: String)
    case notFound(String)
}

public actor BottleManager {
    private static let metadataName = "bottle.json"

    private let paths: AppPaths
    private let wine: WineInstallation
    private let runner: any ProcessRunner

    public init(paths: AppPaths, wine: WineInstallation, runner: any ProcessRunner) {
        self.paths = paths
        self.wine = wine
        self.runner = runner
    }

    public func create(name: String) async throws -> Bottle {
        let id = UUID().uuidString.lowercased()
        let dir = paths.bottle(id)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        var env = WineEnvironment.make(wine: wine, prefix: dir, backend: .wined3d,
                                       base: ProcessInfo.processInfo.environment)
        env["WINEDLLOVERRIDES"] = WineEnvironment.crashDebuggerOff + ";mscoree,mshtml="  // skip Mono/Gecko prompts
        let result: ProcessResult
        do {
            result = try await runner.run(ProcessSpec(executable: wine.wine, arguments: ["wineboot", "--init"], environment: env))
        } catch {
            try? FileManager.default.removeItem(at: dir)
            throw error
        }
        guard result.exitCode == 0 else {
            try? FileManager.default.removeItem(at: dir)
            throw BottleError.initFailed(exitCode: result.exitCode, output: result.output)
        }
        let bottle = Bottle(id: id, name: name, createdAt: Date())
        try save(bottle)
        return bottle
    }

    public func list() throws -> [Bottle] {
        let fm = FileManager.default
        guard fm.fileExists(atPath: paths.bottles.path) else { return [] }
        return try fm.contentsOfDirectory(atPath: paths.bottles.path)
            .compactMap { try? load(id: $0) }
            .sorted { $0.createdAt < $1.createdAt }
    }

    public func bottle(id: String) throws -> Bottle {
        do { return try load(id: id) } catch { throw BottleError.notFound(id) }
    }

    public func save(_ b: Bottle) throws {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .deferredToDate
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(b).write(to: paths.bottle(b.id).appending(path: Self.metadataName), options: .atomic)
    }

    public func killAll(in b: Bottle) async throws {
        let env = WineEnvironment.make(wine: wine, prefix: paths.bottle(b.id),
                                       backend: b.backend.resolved(dxvkInstalled: b.dxvkInstalled, d3dMetalAvailable: false),
                                       base: ProcessInfo.processInfo.environment)
        _ = try await runner.run(ProcessSpec(executable: wine.wineserver, arguments: ["-k"], environment: env))
    }

    public func delete(id: String) async throws {
        let b = try bottle(id: id)
        try await killAll(in: b)
        try FileManager.default.removeItem(at: paths.bottle(id))
    }

    private func load(id: String) throws -> Bottle {
        let data = try Data(contentsOf: paths.bottle(id).appending(path: Self.metadataName))
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .deferredToDate
        return try decoder.decode(Bottle.self, from: data)
    }
}
