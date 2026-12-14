import Foundation

public enum RuntimeKind: String, Codable, Sendable {
    case wine, dxvk
}

/// A downloadable runtime pinned by URL and SHA-256.
public struct RuntimeDescriptor: Sendable, Codable, Equatable {
    public let id: String
    public let kind: RuntimeKind
    public let version: String
    public let url: URL
    public let sha256: String
    /// Folder inside the archive treated as the installed root.
    public let rootSubpath: String

    public init(id: String, kind: RuntimeKind, version: String, url: URL, sha256: String, rootSubpath: String) {
        self.id = id
        self.kind = kind
        self.version = version
        self.url = url
        self.sha256 = sha256
        self.rootSubpath = rootSubpath
    }
}

public enum Runtimes {
    /// Wine built from CrossOver 26.3.0's sources plus `patches/wine/`
    /// (see `.github/workflows/build-wine.yml`).
    public static let wine = RuntimeDescriptor(
        id: "wine-cx-26.3.0-4",
        kind: .wine,
        version: "cx-26.3.0-4",
        url: URL(string: "https://github.com/unfresh25/Unbound/releases/download/wine-cx-26.3.0-4/wine-cx-26.3.0-4-macos-x64.tar.xz")!,
        sha256: "91115404ca04f430e86473f44c887e574263f51a848d4c8a4774c6bbdca08a66",
        rootSubpath: "wine"
    )

    public static let dxvk = RuntimeDescriptor(
        id: "dxvk-macos-1.10.3",
        kind: .dxvk,
        version: "1.10.3-20230507-repack",
        url: URL(string: "https://github.com/Gcenx/DXVK-macOS/releases/download/v1.10.3-20230507-repack/dxvk-macOS-async-v1.10.3-20230507-repack.tar.gz")!,
        sha256: "acd1520ad105d8ef124a09c8e11a259a5dc8bdc565ad18e0e52693f9807b2477",
        rootSubpath: "dxvk-macOS-async-v1.10.3-20230507-repack"
    )
}
