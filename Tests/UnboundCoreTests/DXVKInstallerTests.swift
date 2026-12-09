import Foundation
import Testing
@testable import UnboundCore

@Suite struct DXVKInstallerTests {
    @Test func dxvkCopiesBothArchitectures() throws {
        let fm = FileManager.default
        let dxvk = try Fixtures.tempDir()
        for arch in ["x64", "x32"] {
            try fm.createDirectory(at: dxvk.appending(path: arch), withIntermediateDirectories: true)
            try Data(arch.utf8).write(to: dxvk.appending(path: "\(arch)/d3d11.dll"))
        }
        let prefix = try Fixtures.tempDir()
        let win = prefix.appending(path: "drive_c/windows")
        try fm.createDirectory(at: win.appending(path: "system32"), withIntermediateDirectories: true)
        try fm.createDirectory(at: win.appending(path: "syswow64"), withIntermediateDirectories: true)
        try Data("old".utf8).write(to: win.appending(path: "system32/d3d11.dll"))

        try DXVKInstaller().install(dxvkRoot: dxvk, into: prefix)

        #expect(try String(contentsOf: win.appending(path: "system32/d3d11.dll"), encoding: .utf8) == "x64")
        #expect(try String(contentsOf: win.appending(path: "syswow64/d3d11.dll"), encoding: .utf8) == "x32")
    }
}
