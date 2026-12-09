import Foundation

public struct SystemProcessRunner: ProcessRunner {
    public init() {}

    public func run(_ spec: ProcessSpec) async throws -> ProcessResult {
        let process = makeProcess(spec)
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = pipe
        return try await withCheckedThrowingContinuation { cont in
            DispatchQueue.global().async {
                do {
                    try process.run()
                    let data = pipe.fileHandleForReading.readDataToEndOfFile()
                    process.waitUntilExit()
                    cont.resume(returning: ProcessResult(exitCode: process.terminationStatus,
                                                         output: String(decoding: data, as: UTF8.self)))
                } catch {
                    cont.resume(throwing: error)
                }
            }
        }
    }

    public func start(_ spec: ProcessSpec) throws -> any RunningProcess {
        let process = makeProcess(spec)
        if let log = spec.logFile {
            FileManager.default.createFile(atPath: log.path, contents: nil)
            let handle = try FileHandle(forWritingTo: log)
            process.standardOutput = handle
            process.standardError = handle
        } else {
            process.standardOutput = FileHandle.nullDevice
            process.standardError = FileHandle.nullDevice
        }
        let running = SystemRunningProcess(process)
        try process.run()
        return running
    }

    private func makeProcess(_ spec: ProcessSpec) -> Process {
        let p = Process()
        p.executableURL = spec.executable
        p.arguments = spec.arguments
        if !spec.environment.isEmpty { p.environment = spec.environment }
        if let wd = spec.workingDirectory { p.currentDirectoryURL = wd }
        return p
    }
}

final class SystemRunningProcess: RunningProcess, @unchecked Sendable {
    private let process: Process
    private let lock = NSLock()
    private var exitCode: Int32?
    private var waiters: [CheckedContinuation<Int32, Never>] = []

    init(_ process: Process) {
        self.process = process
        process.terminationHandler = { [weak self] p in self?.finish(p.terminationStatus) }
    }

    var pid: Int32 { process.processIdentifier }

    func waitUntilExit() async -> Int32 {
        await withCheckedContinuation { cont in
            let code: Int32? = lock.withLock {
                if let exitCode { return exitCode }
                waiters.append(cont)
                return nil
            }
            if let code { cont.resume(returning: code) }
        }
    }

    func terminate() { process.terminate() }

    private func finish(_ code: Int32) {
        let pending = lock.withLock {
            exitCode = code
            defer { waiters = [] }
            return waiters
        }
        pending.forEach { $0.resume(returning: code) }
    }
}
