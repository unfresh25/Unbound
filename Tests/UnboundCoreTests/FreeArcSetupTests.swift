import Foundation
import Testing
@testable import UnboundCore

@Suite struct FreeArcSetupTests {
    @Test func ignoresRedirectedUsersDirectory() throws {
        let root = try Fixtures.tempDir()
        let drive = root.appending(path: "drive_c")
        let users = drive.appending(path: "users")
        let outside = root.appending(path: "outside")
        let manager = FileManager.default
        try manager.createDirectory(at: users.appending(path: "player/AppData/Local/Temp/is-test.tmp"), withIntermediateDirectories: true)
        let setup = FreeArcSetup(drive: drive, installer: root.appending(path: "setup.exe"))
        #expect(setup.folders().count == 1)
        try manager.moveItem(at: users, to: outside)
        try manager.createSymbolicLink(at: users, withDestinationURL: outside)
        #expect(setup.folders().isEmpty)
    }

    @Test func limitsOnlyLargeAddressAwareWin32Copies() throws {
        var original = Data(repeating: 0, count: 512)
        original[0...1] = Data("MZ".utf8)
        original[60] = 128
        original[128...133] = Data([80, 69, 0, 0, 76, 1])
        original[150] = 0x2f
        original[152...153] = Data([11, 1])
        let copy = try #require(FreeArcSetup.limitedCopy(original))
        #expect(original[150] == 0x2f)
        original[150] = 0x0f
        #expect(copy == original)
        #expect(FreeArcSetup.limitedCopy(copy) == nil)
        original[150] = 0x2f
        original[153] = 2
        #expect(FreeArcSetup.limitedCopy(original) == nil)
        original[63] = 255
        #expect(FreeArcSetup.limitedCopy(original) == nil)
        #expect(FreeArcSetup.limitedCopy(Data()) == nil)
    }

    @Test func requiresBothAnArchiveAndCompatibleLoader() throws {
        let folder = try Fixtures.tempDir()
        let setup = folder.appending(path: "setup.exe")
        let archive = folder.appending(path: "fg-01.bin")
        try Data("Inno Setup Setup Data (5.5.0)".utf8).write(to: setup)
        try Data("ArC\u{1}".utf8).write(to: archive)
        #expect(FreeArcSetup.loaderArgument(for: setup) == nil)
        var data = Data([114,68,108,80,116,83,205,230,215,123,11,42,1,0,0,0])
        data.append(Data(repeating: 0, count: 16))
        data.append(contentsOf: [128,0,0,0,64,0,0,0])
        data.append(Data(repeating: 0, count: 88))
        data.append(Data("Inno Setup Setup Data (5.5.0) (u)".utf8))
        try data.write(to: setup)
        #expect(FreeArcSetup.loaderArgument(for: setup)?.hasPrefix("/SL5=$0,128,64,Z:") == true)
        try Data("other".utf8).write(to: archive)
        #expect(FreeArcSetup.loaderArgument(for: setup) == nil)
    }
}
