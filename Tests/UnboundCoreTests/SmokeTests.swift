import Foundation
import Testing
@testable import UnboundCore

/// The app's version lives in project.yml; the core carries its own copy for the command line.
@Test func versionMatchesTheApp() throws {
    let project = URL(filePath: #filePath).deletingLastPathComponent().appending(path: "../../project.yml")
    let text = try String(contentsOf: project.standardizedFileURL, encoding: .utf8)
    #expect(text.contains("MARKETING_VERSION: \"\(UnboundCore.version)\""))
}
