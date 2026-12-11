import Foundation
import Testing
@testable import UnboundCore

@Suite struct InstallerScannerTests {
    @discardableResult
    func file(_ dir: URL, _ relative: String, bytes: Int = 10, modified: Date? = nil, contents: Data? = nil) throws -> URL {
        let url = dir.appending(path: relative)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try (contents ?? Data(repeating: 0, count: bytes)).write(to: url)
        if let modified {
            try FileManager.default.setAttributes([.modificationDate: modified], ofItemAtPath: url.path)
        }
        return url
    }

    @Test(arguments: [
        ("setup_the_last_spell_1.3.32.10_(89863).exe", "The Last Spell"),
        ("setup_overcooked_2_6.231.1_dlcfix_(85597).exe", "Overcooked 2"),
        ("My_Game.msi", "My Game"),
        ("Hades Setup.exe", "Hades Setup"),
    ])
    func namesComeFromTheFile(_ fileName: String, _ expected: String) {
        #expect(InstallerScanner.displayName(for: URL(filePath: "/x/\(fileName)")) == expected)
    }

    @Test func aGenericNameUsesItsFolder() {
        #expect(InstallerScanner.displayName(for: URL(filePath: "/Downloads/Celeste/setup.exe")) == "Celeste")
        #expect(InstallerScanner.displayName(for: URL(filePath: "/Downloads/Celeste/Install.EXE")) == "Celeste")
    }

    @Test func findsInstallersOneFolderDownAndSkipsTheRest() throws {
        let dir = try Fixtures.tempDir()
        try file(dir, "setup_a_1.0_(1).exe")
        try file(dir, "Game B/setup_b_2.0_(2).exe")
        try file(dir, "Deep/Deeper/setup_c_1.0_(3).exe")
        try file(dir, "Game B/patch_b_2.0_(2)_to_2.1_(3).exe")
        try file(dir, "GOG_Galaxy_The_Last_Spell.exe")
        try file(dir, "SteamSetup.exe")
        try file(dir, "SteamSetup (1).exe")
        try file(dir, "notes.pdf")
        try file(dir, "tool.msi")
        let names = InstallerScanner(folder: dir).installers().map(\.name).sorted()
        #expect(names == ["A", "B", "Tool"])
    }

    @Test func sizeIncludesTheBinFilesBesideIt() throws {
        let dir = try Fixtures.tempDir()
        let exe = try file(dir, "setup_a_1.0_(1).exe", bytes: 100)
        try file(dir, "setup_a_1.0_(1)-1.bin", bytes: 1000)
        try file(dir, "setup_a_1.0_(1)-2.bin", bytes: 500)
        try file(dir, "setup_other_1.0_(2)-1.bin", bytes: 7)
        #expect(InstallerScanner.file(at: exe)?.bytes == 1600)
        #expect(InstallerScanner.companions(of: exe).map(\.lastPathComponent).sorted()
            == ["setup_a_1.0_(1)-1.bin", "setup_a_1.0_(1)-2.bin"])
    }

    @Test func newestFirstUpToTheLimit() throws {
        let dir = try Fixtures.tempDir()
        let now = Date.now
        for i in 0..<8 {
            try file(dir, "setup_g\(i)_1.0_(1).exe", modified: now.addingTimeInterval(Double(i) * 60))
        }
        let found = InstallerScanner(folder: dir).installers(limit: 6)
        #expect(found.map(\.name) == ["G7", "G6", "G5", "G4", "G3", "G2"])
    }

    @Test func aMissingFolderHasNoInstallers() {
        #expect(InstallerScanner(folder: URL(filePath: "/nonexistent-\(UUID())")).installers().isEmpty)
    }

    @Test func onlyExeAndMsiAreInstallers() throws {
        let dir = try Fixtures.tempDir()
        #expect(InstallerScanner.file(at: try file(dir, "a.zip")) == nil)
        #expect(InstallerScanner.file(at: try file(dir, "b.EXE")) != nil)
    }

    @Test func tellsInnoSetupMsiAndOthersApart() throws {
        let dir = try Fixtures.tempDir()
        var inno = Data(repeating: 0x4D, count: 300_000)
        inno.append(Data("Inno Setup Setup Data (5.6.2) (u)".utf8))
        #expect(InstallerScanner.kind(of: try file(dir, "setup_a.exe", contents: inno)) == .innoSetup)
        #expect(InstallerScanner.kind(of: try file(dir, "b.msi")) == .msi)
        #expect(InstallerScanner.kind(of: try file(dir, "c.exe", contents: Data("MZ nullsoft".utf8))) == .other)
    }
}
