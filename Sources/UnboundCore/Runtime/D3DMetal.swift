import Foundation

public enum D3DMetalError: Error, Equatable {
    /// The folder doesn't hold Apple's D3DMetal.
    case notFound
}

/// Apple's D3DMetal (DirectX 11 and 12 on Metal), from the Game Porting Toolkit. Its licence
/// doesn't let Unbound ship or download it: the owner gets it from Apple and Unbound keeps a copy.
///
/// Wine looks in its own folder before any other, so Apple's files have to sit there. They go in
/// a copy of Wine (a clone, so it takes almost no space) and the original keeps serving DXVK.
public struct D3DMetal: Sendable {
    private static let copySuffix = "+d3dmetal"
    private static let required = ["external/libd3dshared.dylib", "external/D3DMetal.framework", "wine/x86_64-unix/d3d12.so",
                                   "wine/x86_64-windows/d3d12.dll", "wine/x86_64-windows/d3d11.dll", "wine/x86_64-windows/dxgi.dll"]

    private let paths: AppPaths

    public init(paths: AppPaths) {
        self.paths = paths
    }

    private var folder: URL { paths.runtime("d3dmetal") }

    public var isInstalled: Bool { Self.isLibrary(folder) }

    /// Apple's `lib` folder inside `folder`: the disk image keeps it in `redist/lib`.
    public static func library(in folder: URL) -> URL? {
        var level = [folder]
        for _ in 0..<4 {
            if let found = level.first(where: isLibrary) { return found }
            level = level.flatMap(subfolders)
        }
        return nil
    }

    /// Keeps a copy of Apple's files found in `source`, replacing an earlier version.
    public func install(from source: URL) throws {
        guard let library = Self.library(in: source) else { throw D3DMetalError.notFound }
        let fm = FileManager.default
        try paths.createDirectories()
        let partial = paths.runtimes.appending(path: ".d3dmetal.partial-\(UUID().uuidString)")
        do {
            try fm.createDirectory(at: partial, withIntermediateDirectories: true)
            for part in ["external", "wine"] {
                try fm.copyItem(at: library.appending(path: part), to: partial.appending(path: part))
            }
            try remove()
            try fm.moveItem(at: partial, to: folder)
        } catch {
            try? fm.removeItem(at: partial)
            throw error
        }
    }

    /// Takes D3DMetal out, along with the copies of Wine that use it.
    public func remove() throws {
        let fm = FileManager.default
        for name in (try? fm.contentsOfDirectory(atPath: paths.runtimes.path)) ?? [] where name.hasSuffix(Self.copySuffix) {
            try fm.removeItem(at: paths.runtimes.appending(path: name))
        }
        if fm.fileExists(atPath: folder.path) { try fm.removeItem(at: folder) }
    }

    /// `wine` with its D3DMetal copy, made the first time; `wine` as it was when D3DMetal isn't installed.
    public func prepare(_ wine: WineInstallation) throws -> WineInstallation {
        guard isInstalled else { return wine }
        let fm = FileManager.default
        let home = paths.runtime(wine.root.deletingLastPathComponent().lastPathComponent + Self.copySuffix)
        let root = home.appending(path: wine.root.lastPathComponent)
        if !fm.fileExists(atPath: root.path) {
            let partial = paths.runtimes.appending(path: ".wine-d3dmetal.partial-\(UUID().uuidString)")
            do {
                try fm.createDirectory(at: partial, withIntermediateDirectories: true)
                let copy = partial.appending(path: wine.root.lastPathComponent)
                try fm.copyItem(at: wine.root, to: copy)
                try overlay(copy.appending(path: "lib"))
                try? fm.removeItem(at: home)
                try fm.moveItem(at: partial, to: home)
            } catch {
                try? fm.removeItem(at: partial)
                throw error
            }
        }
        return WineInstallation(root: wine.root, d3dMetalRoot: root)
    }

    // MARK: - Private

    private func overlay(_ lib: URL) throws {
        let fm = FileManager.default
        try fm.copyItem(at: folder.appending(path: "external"), to: lib.appending(path: "external"))
        for arch in ["x86_64-windows", "x86_64-unix"] {
            let source = folder.appending(path: "wine/\(arch)"), target = lib.appending(path: "wine/\(arch)")
            for name in try fm.contentsOfDirectory(atPath: source.path) {
                let file = target.appending(path: name)
                try? fm.removeItem(at: file)
                try fm.copyItem(at: source.appending(path: name), to: file)
            }
        }
        // D3DMetal is 64-bit only. Without Wine's own 32-bit d3d11, 32-bit games load the bottle's DXVK.
        try? fm.removeItem(at: lib.appending(path: "wine/i386-windows/d3d11.dll"))
    }

    private static func isLibrary(_ folder: URL) -> Bool {
        required.allSatisfy { FileManager.default.fileExists(atPath: folder.appending(path: $0).path) }
    }

    private static func subfolders(of folder: URL) -> [URL] {
        let keys: Set<URLResourceKey> = [.isDirectoryKey, .isSymbolicLinkKey]
        let entries = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: Array(keys),
                                                                    options: .skipsHiddenFiles)) ?? []
        return entries.filter {
            guard let values = try? $0.resourceValues(forKeys: keys) else { return false }
            return values.isDirectory == true && values.isSymbolicLink != true
        }
    }
}
