import Foundation

public struct DXVKInstaller: Sendable {
    public init() {}

    /// Copies DXVK's 64-bit DLLs to system32 and 32-bit DLLs to syswow64, overwriting.
    public func install(dxvkRoot: URL, into prefix: URL) throws {
        let fm = FileManager.default
        let windows = prefix.appending(path: "drive_c/windows")
        for (arch, target) in [("x64", "system32"), ("x32", "syswow64")] {
            let src = dxvkRoot.appending(path: arch)
            let dst = windows.appending(path: target)
            try fm.createDirectory(at: dst, withIntermediateDirectories: true)
            for name in try fm.contentsOfDirectory(atPath: src.path) where name.lowercased().hasSuffix(".dll") {
                let to = dst.appending(path: name)
                try? fm.removeItem(at: to)
                try fm.copyItem(at: src.appending(path: name), to: to)
            }
        }
    }
}
