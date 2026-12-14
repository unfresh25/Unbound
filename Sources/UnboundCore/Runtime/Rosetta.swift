import Foundation

public enum RosettaError: Error, Equatable {
    case installFailed(exitCode: Int32)
}

/// Apple's translator for Intel programs. Wine is one, so nothing from Windows runs without it.
public enum Rosetta {
    public static var isInstalled: Bool {
        FileManager.default.fileExists(atPath: "/Library/Apple/usr/libexec/oah/libRosettaRuntime")
    }

    /// Installs it with Apple's own tool. The caller must have told the owner that this accepts Apple's licence.
    public static func install(runner: any ProcessRunner) async throws {
        let result = try await runner.run(ProcessSpec(executable: URL(filePath: "/usr/sbin/softwareupdate"),
                                                      arguments: ["--install-rosetta", "--agree-to-license"]))
        guard result.exitCode == 0 else { throw RosettaError.installFailed(exitCode: result.exitCode) }
    }
}
