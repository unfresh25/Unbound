import Foundation
@testable import UnboundCore

/// Records every spec and returns programmed results in order (exit 0 when exhausted).
final class FakeProcessRunner: ProcessRunner, @unchecked Sendable {
    private let lock = NSLock()
    private var _specs: [ProcessSpec] = []
    private var results: [ProcessResult]

    /// Called for every `run` before its result is returned, to simulate side effects on disk.
    var onRun: (@Sendable (ProcessSpec) throws -> Void)?

    init(results: [ProcessResult] = []) { self.results = results }

    var specs: [ProcessSpec] { lock.withLock { _specs } }

    func run(_ spec: ProcessSpec) async throws -> ProcessResult {
        try onRun?(spec)
        return lock.withLock {
            _specs.append(spec)
            return results.isEmpty ? ProcessResult(exitCode: 0, output: "") : results.removeFirst()
        }
    }

    func start(_ spec: ProcessSpec) throws -> any RunningProcess {
        lock.withLock { _specs.append(spec) }
        return FakeRunningProcess()
    }
}

struct FakeRunningProcess: RunningProcess {
    let pid: Int32 = 4242
    func waitUntilExit() async -> Int32 { 0 }
    func terminate() {}
}
