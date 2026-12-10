import Foundation
import Testing
@testable import UnboundCore

@Suite struct DirectoryWatcherTests {
    @Test func emitsOnceForABurstOfWrites() async throws {
        let dir = try Fixtures.tempDir()
        let watcher = DirectoryWatcher(directories: [dir], latency: 0.5)
        let counter = Counter()
        let listening = Task {
            for await _ in watcher.changes() { counter.increment() }
        }
        try await Task.sleep(for: .milliseconds(300))  // let FSEvents start before writing
        for n in 0..<5 {
            try Data("x".utf8).write(to: dir.appending(path: "appmanifest_\(n).acf"))
        }
        try await Task.sleep(for: .seconds(3))
        listening.cancel()
        #expect(counter.value >= 1)
        #expect(counter.value <= 2)
    }

    @Test func stopsWhenTheListenerIsCancelled() async throws {
        let dir = try Fixtures.tempDir()
        let watcher = DirectoryWatcher(directories: [dir], latency: 0.2)
        let listening = Task { for await _ in watcher.changes() {} }
        try await Task.sleep(for: .milliseconds(200))
        listening.cancel()
        _ = await listening.value  // finishes instead of hanging
    }
}

final class Counter: @unchecked Sendable {
    private let lock = NSLock()
    private var _value = 0
    var value: Int { lock.withLock { _value } }
    func increment() { lock.withLock { _value += 1 } }
}

extension DirectoryWatcherTests {
    /// Writes the caller doesn't care about (a game's logs, download chunks) never wake it (review #3).
    @Test func ignoresChangesItIsNotInterestedIn() async throws {
        let dir = try Fixtures.tempDir()
        try FileManager.default.createDirectory(at: dir.appending(path: "common"), withIntermediateDirectories: true)
        let watcher = DirectoryWatcher(directories: [dir], latency: 0.2, relevant: { $0.hasSuffix(".acf") })
        let counter = Counter()
        let listening = Task { for await _ in watcher.changes() { counter.increment() } }
        try await Task.sleep(for: .milliseconds(300))
        try Data("x".utf8).write(to: dir.appending(path: "common/log.txt"))
        try await Task.sleep(for: .seconds(1.5))
        #expect(counter.value == 0)
        try Data("x".utf8).write(to: dir.appending(path: "appmanifest_1.acf"))
        try await Task.sleep(for: .seconds(1.5))
        listening.cancel()
        #expect(counter.value >= 1)
    }
}
