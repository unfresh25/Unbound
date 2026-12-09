import Foundation

/// An installed Wine runtime; `root` is the folder that contains `bin/wine`.
public struct WineInstallation: Sendable, Equatable {
    public let root: URL

    public init(root: URL) {
        self.root = root
    }

    public var wine: URL { root.appending(path: "bin/wine") }
    public var wineserver: URL { root.appending(path: "bin/wineserver") }
}
