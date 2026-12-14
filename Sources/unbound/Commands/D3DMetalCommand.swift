import ArgumentParser
import Foundation
import UnboundCore

struct D3DMetalCommand: AsyncParsableCommand {
    static let configuration = CommandConfiguration(commandName: "d3dmetal", abstract: "D3DMetal de Apple (descargado por ti).",
                                                    subcommands: [Install.self, Remove.self, Status.self])

    struct Install: AsyncParsableCommand {
        static let configuration = CommandConfiguration(abstract: "Guarda D3DMetal desde el disco de Apple ya abierto.")
        @Argument(help: "El volumen o la carpeta que contiene redist/lib") var folder: String

        func run() async throws {
            let ctx = Context()
            try D3DMetal(paths: ctx.paths).install(from: URL(filePath: (folder as NSString).expandingTildeInPath))
            print("instalado: \(try await ctx.wine().d3dMetalRoot?.path ?? "-")")
        }
    }

    struct Remove: AsyncParsableCommand {
        static let configuration = CommandConfiguration(abstract: "Quita D3DMetal; los juegos vuelven a DXVK.")
        func run() async throws { try D3DMetal(paths: Context().paths).remove() }
    }

    struct Status: AsyncParsableCommand {
        static let configuration = CommandConfiguration(abstract: "Dice si D3DMetal está instalado.")
        func run() async throws { print(D3DMetal(paths: Context().paths).isInstalled ? "instalado" : "no instalado") }
    }
}
