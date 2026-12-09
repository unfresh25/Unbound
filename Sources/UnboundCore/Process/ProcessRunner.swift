import Foundation

/// A process to launch. Arguments are passed straight to the executable, never through a shell.
public struct ProcessSpec: Sendable, Equatable {
    public var executable: URL
    public var arguments: [String]
    public var environment: [String: String]
    public var workingDirectory: URL?
    public var logFile: URL?

    public init(executable: URL, arguments: [String] = [], environment: [String: String] = [:],
                workingDirectory: URL? = nil, logFile: URL? = nil) {
        self.executable = executable
        self.arguments = arguments
        self.environment = environment
        self.workingDirectory = workingDirectory
        self.logFile = logFile
    }
}

public struct ProcessResult: Sendable, Equatable {
    public let exitCode: Int32
    public let output: String

    public init(exitCode: Int32, output: String) {
        self.exitCode = exitCode
        self.output = output
    }
}

public protocol RunningProcess: Sendable {
    var pid: Int32 { get }
    func waitUntilExit() async -> Int32
    func terminate()
}

public protocol ProcessRunner: Sendable {
    /// Runs to completion and returns stdout+stderr combined.
    func run(_ spec: ProcessSpec) async throws -> ProcessResult
    /// Starts without waiting; output goes to `spec.logFile` when set.
    func start(_ spec: ProcessSpec) throws -> any RunningProcess
}
