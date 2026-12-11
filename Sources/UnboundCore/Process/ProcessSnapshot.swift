import Darwin
import Foundation

/// A running process as `sysctl(KERN_PROCARGS2)` reports it.
public struct ProcessSnapshot: Sendable, Equatable {
    public var pid: Int32
    public var arguments: [String]
    public var environment: [String: String]

    public init(pid: Int32, arguments: [String], environment: [String: String]) {
        self.pid = pid
        self.arguments = arguments
        self.environment = environment
    }

    /// Splits a `KERN_PROCARGS2` buffer into arguments and environment.
    ///
    /// Wine rewrites its `argv` area with the Windows command line, so the leading `argc` can't be
    /// trusted. Instead, every string up to the first `NAME=value` one is an argument, and the rest
    /// (until an empty string) is the environment. Empty strings before the environment are the
    /// zeroed tail of a rewritten argv, not its end.
    static func parse(procargs buffer: [UInt8]) -> (arguments: [String], environment: [String: String]) {
        var i = MemoryLayout<Int32>.size
        func readString() -> String {
            let start = i
            while i < buffer.count, buffer[i] != 0 { i += 1 }
            defer { i += 1 }
            return String(decoding: buffer[start..<min(i, buffer.count)], as: UTF8.self)
        }
        guard buffer.count > i else { return ([], [:]) }
        _ = readString()                                  // executable path
        while i < buffer.count, buffer[i] == 0 { i += 1 } // padding

        var arguments: [String] = []
        var environment: [String: String] = [:]
        var inEnvironment = false
        while i < buffer.count {
            let s = readString()
            if s.isEmpty {
                if inEnvironment { break }
                continue
            }
            if !inEnvironment, isVariable(s) { inEnvironment = true }
            if inEnvironment {
                guard let eq = s.firstIndex(of: "=") else { continue }
                environment[String(s[..<eq])] = String(s[s.index(after: eq)...])
            } else {
                arguments.append(s)
            }
        }
        return (arguments, environment)
    }

    private static func isVariable(_ s: String) -> Bool {
        guard let eq = s.firstIndex(of: "="), eq != s.startIndex else { return false }
        return s[..<eq].allSatisfy { $0 == "_" || ($0.isASCII && ($0.isLetter || $0.isNumber)) }
            && !(s.first?.isNumber ?? true)
    }
}

public protocol ProcessLister: Sendable {
    func snapshot() -> [ProcessSnapshot]
}

/// Lists the current user's processes with their arguments and environment.
public struct SystemProcessLister: ProcessLister {
    public init() {}

    public func snapshot() -> [ProcessSnapshot] {
        pids().compactMap { pid in
            guard let buffer = procargs(pid) else { return nil }
            let parsed = ProcessSnapshot.parse(procargs: buffer)
            return ProcessSnapshot(pid: pid, arguments: parsed.arguments, environment: parsed.environment)
        }
    }

    /// When a process started, by the kernel's clock; nil when there is no such process.
    public static func startTime(of pid: Int32) -> Date? {
        var mib: [Int32] = [CTL_KERN, KERN_PROC, KERN_PROC_PID, pid]
        var info = kinfo_proc()
        var size = MemoryLayout<kinfo_proc>.stride
        guard pid > 0, sysctl(&mib, 4, &info, &size, nil, 0) == 0, size > 0 else { return nil }
        let start = info.kp_proc.p_starttime
        return Date(timeIntervalSince1970: Double(start.tv_sec) + Double(start.tv_usec) / 1_000_000)
    }

    private func pids() -> [Int32] {
        var mib: [Int32] = [CTL_KERN, KERN_PROC, KERN_PROC_UID, Int32(bitPattern: getuid())]
        var size = 0
        guard sysctl(&mib, 4, nil, &size, nil, 0) == 0, size > 0 else { return [] }
        let stride = MemoryLayout<kinfo_proc>.stride
        var procs = [kinfo_proc](repeating: kinfo_proc(), count: size / stride + 16)
        size = procs.count * stride
        guard sysctl(&mib, 4, &procs, &size, nil, 0) == 0 else { return [] }
        return procs.prefix(size / stride).map(\.kp_proc.p_pid).filter { $0 > 0 }
    }

    private func procargs(_ pid: Int32) -> [UInt8]? {
        var mib: [Int32] = [CTL_KERN, KERN_PROCARGS2, pid]
        var size = 0
        guard sysctl(&mib, 3, nil, &size, nil, 0) == 0, size > 0 else { return nil }
        var buffer = [UInt8](repeating: 0, count: size)
        guard sysctl(&mib, 3, &buffer, &size, nil, 0) == 0 else { return nil }
        return Array(buffer.prefix(size))
    }
}
