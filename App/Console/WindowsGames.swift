import AppKit
import UniformTypeIdentifiers
import UnboundCore

/// What the console asks of the Windows games Unbound installs: the installers in Downloads,
/// macOS's file panel for any other one, and the Steam store's art for a new game.
enum WindowsGames {
    /// Lists Downloads off the main thread; the first time, macOS asks the owner for access.
    @concurrent
    nonisolated static func installersInDownloads() async -> [InstallerFile] {
        InstallerScanner(folder: InstallerScanner.downloads).installers()
    }

    /// The file panel, over the console, opening in Downloads. Nil when the owner cancels.
    static func chooseInstaller() async -> URL? {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = ["exe", "msi"].compactMap { UTType(filenameExtension: $0) }
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        panel.directoryURL = InstallerScanner.downloads
        panel.prompt = String(localized: "Instalar")
        guard let window = NSApp.keyWindow ?? NSApp.mainWindow else {
            return panel.runModal() == .OK ? panel.url : nil
        }
        let response = await panel.beginSheetModal(for: window)
        return response == .OK ? panel.url : nil
    }

    /// Looks the game up in the Steam store and saves what it found, even "nothing". Offline,
    /// nothing is saved and the next launch tries again. True when the game's record changed.
    @concurrent
    nonisolated static func findArt(for installed: InstalledGame, paths: AppPaths) async -> Bool {
        let search = SteamAppSearch(fetcher: URLSessionArtworkFetcher())
        do {
            var game = installed.game
            game.steamAppID = try await search.appID(named: game.name)
            game.artSearched = true
            try WindowsGameStore(paths: paths).save(game, bottleID: installed.bottleID)
            return true
        } catch {
            return false
        }
    }
}
