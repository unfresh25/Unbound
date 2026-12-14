import Foundation

/// An installed Wine runtime; `root` is the folder that contains `bin/wine`.
public struct WineInstallation: Sendable, Equatable {
    public let root: URL
    /// The copy of this Wine with Apple's D3DMetal in it; nil while the owner hasn't added D3DMetal.
    public let d3dMetalRoot: URL?

    public init(root: URL, d3dMetalRoot: URL? = nil) {
        self.root = root
        self.d3dMetalRoot = d3dMetalRoot
    }

    /// The Wine that runs games with `backend`, already resolved.
    public func serving(_ backend: GraphicsBackend) -> WineInstallation {
        guard backend == .d3dMetal, let d3dMetalRoot else { return self }
        return WineInstallation(root: d3dMetalRoot)
    }

    public var wine: URL { root.appending(path: "bin/wine") }
    public var wineserver: URL { root.appending(path: "bin/wineserver") }
}
