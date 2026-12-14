import Foundation

/// Walks the owner through adding Apple's D3DMetal: download it from Apple, open its disk (macOS
/// shows Apple's licence), and let Unbound copy it. Part of the first-launch setup, and on its own
/// from the menu.
public struct D3DMetalGuide: Sendable, Equatable {
    public enum Step: Sendable, Equatable {
        case intro
        case waitingForDownload
        /// The image was opened; its disk shows up once the owner accepts the licence.
        case waitingForDisk(URL)
        case copying
        case installed
        case failed
    }

    public enum Option: Sendable, Equatable {
        case openPage, alreadyDownloaded, openDisk, retry, skip, done
    }

    public enum Found: Sendable, Equatable {
        case diskImage(URL)
        case volume(URL)
    }

    public enum Command: Sendable, Equatable {
        case openPage
        /// Open the image with macOS, never mount it behind the owner's back: it carries a licence.
        case openDisk(URL)
        case copy(URL)
        case close
    }

    public private(set) var step: Step
    public private(set) var focused = 0

    public init(step: Step = .intro) {
        self.step = step
    }

    public var options: [Option] {
        switch step {
        case .intro: [.openPage, .alreadyDownloaded, .skip]
        case .waitingForDownload: [.openPage, .skip]
        case .waitingForDisk: [.openDisk, .skip]
        case .copying: []
        case .installed: [.done]
        case .failed: [.retry, .skip]
        }
    }

    /// Whether to look for the image and its disk now. Not before the owner starts: reading
    /// Downloads makes macOS ask for permission.
    public var isLooking: Bool {
        switch step {
        case .waitingForDownload, .waitingForDisk: true
        default: false
        }
    }

    public mutating func handle(_ action: ConsoleAction) -> Command? {
        guard !options.isEmpty else { return nil }
        switch action {
        case .left, .up: focused = max(focused - 1, 0)
        case .right, .down: focused = min(focused + 1, options.count - 1)
        case .back: return .close
        case .confirm: return choose(options[focused])
        default: break
        }
        return nil
    }

    public mutating func focus(_ index: Int) {
        if options.indices.contains(index) { focused = index }
    }

    public mutating func found(_ found: Found) -> Command? {
        switch (found, step) {
        case (.volume(let volume), .waitingForDownload), (.volume(let volume), .waitingForDisk):
            go(to: .copying)
            return .copy(volume)
        case (.diskImage(let image), .waitingForDownload):
            go(to: .waitingForDisk(image))
            return .openDisk(image)
        default:
            return nil
        }
    }

    public mutating func finished(success: Bool) {
        go(to: success ? .installed : .failed)
    }

    private mutating func choose(_ option: Option) -> Command? {
        switch option {
        case .openPage:
            go(to: .waitingForDownload)
            return .openPage
        case .alreadyDownloaded, .retry:
            go(to: .waitingForDownload)
            return nil
        case .openDisk:
            guard case .waitingForDisk(let image) = step else { return nil }
            return .openDisk(image)
        case .skip, .done:
            return .close
        }
    }

    private mutating func go(to step: Step) {
        self.step = step
        focused = 0
    }
}
