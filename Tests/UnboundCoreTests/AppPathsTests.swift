import Foundation
import Testing
@testable import UnboundCore

@Suite struct AppPathsTests {
    @Test func layoutUnderRoot() throws {
        let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        let p = AppPaths(root: root)
        #expect(p.runtimes == root.appending(path: "Runtimes"))
        #expect(p.bottles == root.appending(path: "Bottles"))
        #expect(p.logs == root.appending(path: "Logs"))
        #expect(p.downloads == root.appending(path: "Downloads"))
        #expect(p.bottle("abc") == root.appending(path: "Bottles/abc"))
        #expect(p.runtime("w") == root.appending(path: "Runtimes/w"))
        try p.createDirectories()
        #expect(FileManager.default.fileExists(atPath: p.bottles.path))
    }

    @Test func appPathsHaveNewFolders() {
        let p = AppPaths(root: URL(filePath: "/tmp/r"))
        #expect(p.achievementIcons == p.root.appending(path: "AchievementIcons"))
        #expect(p.storeInfo == p.root.appending(path: "StoreInfo"))
    }

    @Test func standardRoot() {
        #expect(AppPaths.standard.root.path.hasSuffix("Library/Application Support/Unbound"))
    }

    @Test func honorsUnboundRoot() {
        #expect(AppPaths.from(environment: ["UNBOUND_ROOT": "/tmp/x"]).root.path == "/tmp/x")
        #expect(AppPaths.from(environment: [:]).root.path.hasSuffix("Library/Application Support/Unbound"))
    }

    @Test func rosettaCheckReportsInstalledOnThisMac() {
        // Dev machine has Rosetta (verified during planning).
        #expect(SystemCheck.rosettaInstalled())
    }
}
