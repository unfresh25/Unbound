import Foundation

struct FreeArcSetup {
    let drive: URL
    let installer: URL

    static func loaderArgument(for installer: URL) -> String? {
        let archive = installer.deletingLastPathComponent().appending(path: "fg-01.bin")
        guard let input = try? FileHandle(forReadingFrom: archive) else { return nil }
        defer { try? input.close() }
        guard (try? input.read(upToCount: 4)) == Data([65, 114, 67, 1]),
              let source = try? FileHandle(forReadingFrom: installer) else { return nil }
        defer { try? source.close() }
        let signature = Data([114, 68, 108, 80, 116, 83, 205, 230, 215, 123, 11, 42, 1, 0, 0, 0])
        guard let header = try? source.read(upToCount: 1 << 20),
              let start = header.range(of: signature)?.lowerBound, start + 44 <= header.count else { return nil }
        let setup = header.uint32(at: start + 32)
        let files = header.uint32(at: start + 36)
        let version = Data("Inno Setup Setup Data (5.5.0) (u)".utf8)
        guard files > start + 44, files < setup,
              (try? source.seek(toOffset: UInt64(setup))) != nil,
              (try? source.read(upToCount: version.count)) == version else { return nil }
        let path = installer.path.replacingOccurrences(of: "/", with: #"\"#)
        return "/SL5=$0,\(setup),\(files),Z:\(path)"
    }

    static func limitedCopy(_ image: Data) -> Data? {
        guard image.count >= 64, image.starts(with: [77, 90]) else { return nil }
        let offset = image.uint32(at: 60)
        guard offset >= 64, offset + 26 <= image.count,
              image[offset...].starts(with: [80, 69, 0, 0, 76, 1]),
              image[(offset + 24)...].starts(with: [11, 1]), image[offset + 22] & 0x20 != 0 else { return nil }
        var copy = image
        copy[offset + 22] &= ~0x20
        return copy
    }

    func folders() -> Set<URL> {
        let users = drive.appending(path: "users")
        guard !drive.isSymbolicLink, !users.isSymbolicLink else { return [] }
        let manager = FileManager.default
        let profiles = (try? manager.contentsOfDirectory(at: users, includingPropertiesForKeys: nil)) ?? []
        return Set(profiles.flatMap { profile -> [URL] in
            let temp = profile.appending(path: "AppData/Local/Temp")
            guard temp.resolvingSymlinksInPath().path.hasPrefix(users.resolvingSymlinksInPath().path + "/") else { return [] }
            return ((try? manager.contentsOfDirectory(at: temp, includingPropertiesForKeys: nil)) ?? []).filter {
                $0.lastPathComponent.hasPrefix("is-") && $0.pathExtension == "tmp" && !$0.isSymbolicLink
            }
        })
    }

    func run(spec: ProcessSpec, argument: String, runner: any ProcessRunner,
             stop: @Sendable () async throws -> Void) async throws -> ProcessResult {
        let manager = FileManager.default
        let existing = folders()
        var probe = spec
        probe.arguments = [installer.path, "/HELP"]
        let helper = try runner.start(probe)
        var image: Data?
        let name = installer.deletingPathExtension().lastPathComponent + ".tmp"
        for _ in 0..<150 {
            try await Task.sleep(for: .milliseconds(100))
            let created = folders().subtracting(existing)
            guard created.contains(where: { manager.fileExists(atPath: $0.appending(path: "ISDone.dll").path) }),
                  let file = created.map({ $0.appending(path: name) }).first(where: { manager.fileExists(atPath: $0.path) }),
                  !file.isSymbolicLink, let input = try? FileHandle(forReadingFrom: file) else { continue }
            defer { try? input.close() }
            if let data = try input.read(upToCount: 32 << 20), data.count < 32 << 20 { image = Self.limitedCopy(data) }
            break
        }
        try await stop()
        _ = await helper.waitUntilExit()
        try Task.checkCancellation()
        for folder in folders().subtracting(existing) {
            if manager.fileExists(atPath: folder.appending(path: name).path) ||
                manager.fileExists(atPath: folder.appending(path: "ISDone.dll").path) {
                try? manager.removeItem(at: folder)
            }
        }
        guard let image else { return try await runner.run(spec) }
        let workspace = drive.appending(path: UUID().uuidString)
        try manager.createDirectory(at: workspace, withIntermediateDirectories: false)
        defer { try? manager.removeItem(at: workspace) }
        let copy = workspace.appending(path: name)
        try image.write(to: copy, options: .withoutOverwriting)
        var launch = spec
        launch.arguments = [copy.path, argument] + spec.arguments.dropFirst()
        launch.environment["WINEPATH"] = "C:\\\(workspace.lastPathComponent)\\tools"
        let before = folders()
        let link = Task { @Sendable in
            let manager = FileManager.default
            while !Task.isCancelled {
                for folder in folders().subtracting(before) where manager.fileExists(atPath: folder.appending(path: "ISDone.dll").path) {
                    try manager.createSymbolicLink(at: workspace.appending(path: "tools"), withDestinationURL: folder)
                    return
                }
                try await Task.sleep(for: .milliseconds(100))
            }
        }
        defer { link.cancel() }
        return try await runner.run(launch)
    }
}

private extension Data {
    func uint32(at offset: Int) -> Int {
        withUnsafeBytes { Int(UInt32(littleEndian: $0.loadUnaligned(fromByteOffset: offset, as: UInt32.self))) }
    }
}

private extension URL {
    var isSymbolicLink: Bool { (try? resourceValues(forKeys: [.isSymbolicLinkKey]).isSymbolicLink) != false }
}
