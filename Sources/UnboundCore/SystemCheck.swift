import Foundation

public enum SystemCheck {
    /// Wine builds are x86_64, so they need Rosetta 2.
    public static func rosettaInstalled() -> Bool {
        let p = Process()
        p.executableURL = URL(filePath: "/usr/bin/arch")
        p.arguments = ["-x86_64", "/usr/bin/true"]
        p.standardOutput = FileHandle.nullDevice
        p.standardError = FileHandle.nullDevice
        do {
            try p.run()
            p.waitUntilExit()
            return p.terminationStatus == 0
        } catch {
            return false
        }
    }
}
