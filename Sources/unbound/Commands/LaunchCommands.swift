import ArgumentParser
import Foundation
import UnboundCore

struct DXVKCommand: AsyncParsableCommand {
    static let configuration = CommandConfiguration(commandName: "dxvk", subcommands: [Install.self])

    struct Install: AsyncParsableCommand {
        static let configuration = CommandConfiguration(abstract: "Copia DXVK en un bottle.")
        @Argument var id: String

        func run() async throws {
            let ctx = Context()
            guard let dxvk = await ctx.installer.installedRoot(Runtimes.dxvk) else {
                throw ValidationError("DXVK no está instalado. Ejecuta: unbound runtime install")
            }
            let m = try await ctx.bottles()
            var b = try await m.bottle(id: id)
            try DXVKInstaller().install(dxvkRoot: dxvk, into: ctx.paths.bottle(b.id))
            b.dxvkInstalled = true
            try await m.save(b)
        }
    }
}

struct Run: AsyncParsableCommand {
    static let configuration = CommandConfiguration(abstract: "Abre un .exe dentro de un bottle.")
    @Argument var id: String
    @Argument(help: "Ruta del Mac al .exe") var exe: String
    @Argument(parsing: .captureForPassthrough) var arguments: [String] = []
    @Flag var detach = false

    func run() async throws {
        let ctx = Context()
        let b = try await ctx.bottles().bottle(id: id)
        let launcher = Launcher(paths: ctx.paths, wine: try await ctx.wine(), runner: ctx.runner)
        let exeURL = URL(filePath: (exe as NSString).expandingTildeInPath).standardizedFileURL
        guard FileManager.default.fileExists(atPath: exeURL.path) else {
            throw ValidationError("No existe: \(exeURL.path). Usa una ruta del Mac (por ejemplo, dentro de drive_c del bottle).")
        }
        let spec = launcher.spec(for: exeURL, arguments: arguments, in: b)
        let process = try launcher.launch(exeURL, arguments: arguments, in: b)
        print("log: \(spec.logFile?.path ?? "-")")
        if !detach {
            let code = await process.waitUntilExit()
            throw ExitCode(code)
        }
    }
}

struct Kill: AsyncParsableCommand {
    static let configuration = CommandConfiguration(abstract: "Cierra todos los procesos de un bottle.")
    @Argument var id: String

    func run() async throws {
        let m = try await Context().bottles()
        try await m.killAll(in: try await m.bottle(id: id))
    }
}
