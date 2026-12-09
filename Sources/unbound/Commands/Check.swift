import ArgumentParser
import UnboundCore

struct Check: AsyncParsableCommand {
    static let configuration = CommandConfiguration(abstract: "Muestra el estado de Rosetta, Wine y DXVK.")

    func run() async throws {
        let ctx = Context()
        print("rosetta: \(SystemCheck.rosettaInstalled() ? "ok" : "missing")")
        for d in [Runtimes.wine, Runtimes.dxvk] {
            if let root = await ctx.installer.installedRoot(d) {
                print("\(d.id): installed \(root.path)")
            } else {
                print("\(d.id): missing")
            }
        }
    }
}
