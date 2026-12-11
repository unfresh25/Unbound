import AppKit
import UnboundCore

/// What Unbound asks of the games in the Applications folders: where they are, open one, bring
/// one that is already open to the front, and how big it is. It never closes or changes them.
enum MacAppGames {
    static let scanner = MacAppScanner(
        folders: MacAppScanner.standardFolders(home: FileManager.default.homeDirectoryForCurrentUser))

    /// Like a double click in Finder.
    static func open(_ app: URL) async throws {
        _ = try await NSWorkspace.shared.openApplication(at: app, configuration: NSWorkspace.OpenConfiguration())
    }

    /// Brings the newest window-owning process inside `folder` to the front: LoL's match rather
    /// than its client. False when there is none.
    static func bringForward(folder: URL) -> Bool {
        let base = folder.standardizedFileURL.path.lowercased() + "/"
        let running = NSWorkspace.shared.runningApplications.filter { app in
            guard app.activationPolicy == .regular, let executable = app.executableURL else { return false }
            return executable.standardizedFileURL.path.lowercased().hasPrefix(base)
        }
        guard let newest = running.max(by: { ($0.launchDate ?? .distantPast) < ($1.launchDate ?? .distantPast) }) else { return false }
        // Activation is cooperative since macOS 14: Unbound, in front now, hands it over.
        return newest.activate(from: .current, options: [.activateAllWindows])
    }

    /// Bytes the folder takes on disk. Off the main thread: a game can have thousands of files.
    @concurrent
    nonisolated static func size(of folder: URL) async -> Int64 {
        measure(folder)
    }

    private nonisolated static func measure(_ folder: URL) -> Int64 {
        let files = FileManager.default.enumerator(at: folder, includingPropertiesForKeys: [.totalFileAllocatedSizeKey])
        var total: Int64 = 0
        while let file = files?.nextObject() as? URL {
            total += Int64((try? file.resourceValues(forKeys: [.totalFileAllocatedSizeKey]))?.totalFileAllocatedSize ?? 0)
        }
        return total
    }
}
