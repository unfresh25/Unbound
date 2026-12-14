import ArgumentParser
import UnboundCore

@main
struct Unbound: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "unbound",
        abstract: "Herramienta de desarrollo de Unbound: runtimes, bottles y lanzamiento.",
        version: UnboundCore.version,
        subcommands: [Check.self, RuntimeCommand.self, BottleCommand.self, DXVKCommand.self, D3DMetalCommand.self, Run.self, Kill.self]
    )
}
