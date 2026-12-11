import AppKit
import AVFoundation
import SwiftUI

/// Plays a game's store trailer once, muted, filling its frame. `onReady` fires when the first
/// frame can be shown; `onEnd(failed:)` fires once, when the video finishes (`false`) or can't be played
/// (`true`: an expired link, no network, nothing to show within a few seconds, or stuck waiting for data).
struct TrailerView: NSViewRepresentable {
    let url: URL
    let onReady: () -> Void
    let onEnd: (_ failed: Bool) -> Void

    func makeNSView(context: Context) -> TrailerPlayerView {
        let view = TrailerPlayerView()
        view.onReady = onReady
        view.onEnd = onEnd
        view.play(url)
        return view
    }

    func updateNSView(_ view: TrailerPlayerView, context: Context) {
        view.onReady = onReady
        view.onEnd = onEnd
        if view.url != url { view.play(url) }
    }

    static func dismantleNSView(_ view: TrailerPlayerView, coordinator: ()) {
        view.stop()
    }
}

/// Backed by an `AVPlayerLayer`. Never takes clicks, and lets the player go as soon as it stops
/// or Unbound goes to the background, so nothing decodes or downloads out of sight.
final class TrailerPlayerView: NSView {
    /// Long enough for HLS to start on a slow connection; past it, the trailer counts as failed.
    private static let readyTimeout: Duration = .seconds(10)
    /// Once it has shown a frame, how long it may sit frozen waiting for data (the network
    /// dropped) before the art comes back.
    private static let stallTimeout: Duration = .seconds(4)

    var onReady: () -> Void = {}
    var onEnd: (_ failed: Bool) -> Void = { _ in }
    private(set) var url: URL?

    private let player = AVPlayer()
    private let playerLayer = AVPlayerLayer()
    private var readyObservation: NSKeyValueObservation?
    private var statusObservation: NSKeyValueObservation?
    private var playbackObservation: NSKeyValueObservation?
    private var observers: [NSObjectProtocol] = []
    private var workspaceObservers: [NSObjectProtocol] = []
    private var timeout: Task<Void, Never>?
    private var stallTimeout: Task<Void, Never>?
    private var isReady = false
    private var ended = false

    init() {
        super.init(frame: .zero)
        player.isMuted = true
        player.actionAtItemEnd = .pause
        // An idle screen shouldn't keep the display awake.
        player.preventsDisplaySleepDuringVideoPlayback = false
        playerLayer.player = player
        playerLayer.videoGravity = .resizeAspectFill
        playerLayer.masksToBounds = true
        wantsLayer = true
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func makeBackingLayer() -> CALayer { playerLayer }

    // The art behind it is decoration; every click goes to the views on top.
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    func play(_ url: URL) {
        stop()
        self.url = url
        isReady = false
        ended = false
        let item = AVPlayerItem(url: url)

        // KVO can report off the main thread; hop back before touching the view.
        readyObservation = playerLayer.observe(\.isReadyForDisplay, options: [.new]) { @Sendable [weak self] layer, _ in
            guard layer.isReadyForDisplay else { return }
            Task { @MainActor in self?.becameReady() }
        }
        statusObservation = item.observe(\.status, options: [.new]) { @Sendable [weak self] item, _ in
            guard item.status == .failed else { return }
            Task { @MainActor in self?.finish(failed: true) }
        }
        playbackObservation = player.observe(\.timeControlStatus, options: [.new]) { @Sendable [weak self] player, _ in
            let waiting = player.timeControlStatus == .waitingToPlayAtSpecifiedRate
            Task { @MainActor in self?.playbackChanged(waiting: waiting) }
        }
        let center = NotificationCenter.default
        for (name, failed) in [(AVPlayerItem.didPlayToEndTimeNotification, false), (AVPlayerItem.failedToPlayToEndTimeNotification, true)] {
            observers.append(center.addObserver(forName: name, object: item, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.finish(failed: failed) }
            })
        }
        observers.append(center.addObserver(forName: NSApplication.didResignActiveNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.stop() }
        })
        // The app can stay active while the display sleeps.
        workspaceObservers.append(NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.screensDidSleepNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.stop() }
        })
        timeout = Task { [weak self] in
            do { try await Task.sleep(for: Self.readyTimeout) } catch { return }
            guard let self, !self.isReady else { return }
            self.finish(failed: true)
        }

        player.replaceCurrentItem(with: item)
        player.play()
    }

    /// Pauses and drops the item, which frees the decoder and stops the download.
    func stop() {
        timeout?.cancel()
        timeout = nil
        stallTimeout?.cancel()
        stallTimeout = nil
        readyObservation = nil
        statusObservation = nil
        playbackObservation = nil
        observers.forEach(NotificationCenter.default.removeObserver)
        observers = []
        workspaceObservers.forEach(NSWorkspace.shared.notificationCenter.removeObserver)
        workspaceObservers = []
        player.pause()
        player.replaceCurrentItem(with: nil)
    }

    isolated deinit {
        stop()
    }

    private func becameReady() {
        guard !isReady, !ended, player.currentItem != nil else { return }
        isReady = true
        timeout?.cancel()
        timeout = nil
        onReady()
        playbackChanged(waiting: player.timeControlStatus == .waitingToPlayAtSpecifiedRate)
    }

    /// Before the first frame the ready timeout covers waiting; after it, a stall that lasts
    /// counts as a failure, and playing again cancels the count.
    private func playbackChanged(waiting: Bool) {
        guard isReady, !ended, player.currentItem != nil else { return }
        guard waiting else {
            stallTimeout?.cancel()
            stallTimeout = nil
            return
        }
        guard stallTimeout == nil else { return }
        stallTimeout = Task { [weak self] in
            do { try await Task.sleep(for: Self.stallTimeout) } catch { return }
            self?.finish(failed: true)
        }
    }

    /// The end and every failure land here, once.
    private func finish(failed: Bool) {
        guard !ended else { return }
        ended = true
        stop()
        onEnd(failed)
    }
}
