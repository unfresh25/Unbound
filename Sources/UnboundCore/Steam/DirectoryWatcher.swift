import CoreServices
import Foundation

/// Watches folders (Steam's `steamapps`) and reports each burst of changes once.
public final class DirectoryWatcher: Sendable {
    private let directories: [URL]
    private let latency: TimeInterval

    public init(directories: [URL], latency: TimeInterval = 0.5) {
        self.directories = directories
        self.latency = latency
    }

    /// One element per batch of file-system events. The watch stops when the iterating task ends.
    public func changes() -> AsyncStream<Void> {
        let paths = directories.map(\.path) as CFArray
        let latency = latency
        return AsyncStream(bufferingPolicy: .bufferingNewest(1)) { continuation in
            let box = Unmanaged.passRetained(ContinuationBox(continuation))
            var context = FSEventStreamContext(
                version: 0, info: box.toOpaque(), retain: nil,
                release: { info in if let info { Unmanaged<ContinuationBox>.fromOpaque(info).release() } },
                copyDescription: nil)
            let callback: FSEventStreamCallback = { _, info, _, _, _, _ in
                guard let info else { return }
                Unmanaged<ContinuationBox>.fromOpaque(info).takeUnretainedValue().continuation.yield()
            }
            let flags = FSEventStreamCreateFlags(kFSEventStreamCreateFlagFileEvents | kFSEventStreamCreateFlagNoDefer)
            guard let stream = FSEventStreamCreate(nil, callback, &context, paths,
                                                   FSEventStreamEventId(kFSEventStreamEventIdSinceNow), latency, flags) else {
                box.release()
                continuation.finish()
                return
            }
            let queue = DispatchQueue(label: "io.github.unbound.directory-watcher")
            let handle = StreamHandle(stream: stream)
            FSEventStreamSetDispatchQueue(stream, queue)
            FSEventStreamStart(stream)
            continuation.onTermination = { _ in
                queue.async {
                    FSEventStreamStop(handle.stream)
                    FSEventStreamInvalidate(handle.stream)
                    FSEventStreamRelease(handle.stream)  // also releases the context box
                }
            }
        }
    }
}

private final class ContinuationBox: Sendable {
    let continuation: AsyncStream<Void>.Continuation
    init(_ continuation: AsyncStream<Void>.Continuation) { self.continuation = continuation }
}

/// The stream is only touched on its own dispatch queue after it starts.
private struct StreamHandle: @unchecked Sendable {
    let stream: FSEventStreamRef
}
