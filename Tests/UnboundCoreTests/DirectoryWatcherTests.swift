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
