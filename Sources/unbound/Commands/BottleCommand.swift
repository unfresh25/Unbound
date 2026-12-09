import ArgumentParser
import UnboundCore

struct BottleCommand: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "bottle",
        subcommands: [Create.self, List.self, Delete.self, SetBackend.self]
    )

    struct Create: AsyncParsableCommand {
        static let configuration = CommandConfiguration(abstract: "Crea un bottle e imprime su id.")
        @Argument var name: String

        func run() async throws {
            let b = try await Context().bottles().create(name: name)
            print(b.id)
        }
    }

    struct List: AsyncParsableCommand {
        static let configuration = CommandConfiguration(abstract: "Lista los bottles.")

        func run() async throws {
            for b in try await Context().bottles().list() {
                print("\(b.id)  \(b.name)  \(b.backend.rawValue)  dxvk:\(b.dxvkInstalled ? "yes" : "no")")
            }
        }
    }

    struct Delete: AsyncParsableCommand {
        static let configuration = CommandConfiguration(abstract: "Cierra los procesos de un bottle y lo borra.")
        @Argument var id: String

        func run() async throws {
            try await Context().bottles().delete(id: id)
        }
    }

    struct SetBackend: AsyncParsableCommand {
        static let configuration = CommandConfiguration(commandName: "set-backend", abstract: "Cambia la capa gráfica de un bottle.")
        @Argument var id: String
        @Argument var backend: GraphicsBackend

        func run() async throws {
            let m = try await Context().bottles()
            var b = try await m.bottle(id: id)
            b.backend = backend
            try await m.save(b)
        }
    }
}
