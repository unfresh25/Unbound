import ArgumentParser
import UnboundCore

@main
struct Unbound: AsyncParsableCommand {
    static let configuration = CommandConfiguration(commandName: "unbound", version: UnboundCore.version)
}
