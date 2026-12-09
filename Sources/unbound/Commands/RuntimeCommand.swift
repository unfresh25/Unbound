import ArgumentParser
import Foundation
import UnboundCore

struct RuntimeCommand: AsyncParsableCommand {
    static let configuration = CommandConfiguration(commandName: "runtime", subcommands: [Install.self])

    struct Install: AsyncParsableCommand {
        static let configuration = CommandConfiguration(abstract: "Descarga e instala Wine y DXVK.")

        func run() async throws {
            guard SystemCheck.rosettaInstalled() else {
                print("Falta Rosetta 2. Instálalo con: softwareupdate --install-rosetta --agree-to-license")
                throw ExitCode(2)
            }
            let ctx = Context()
            for d in [Runtimes.wine, Runtimes.dxvk] {
                let progress = ProgressPrinter(label: d.id)
                let root = try await ctx.installer.install(d) { progress.update($0) }
                print("\n\(d.id): \(root.path)")
            }
        }
    }
}

final class ProgressPrinter: @unchecked Sendable {
    private let label: String
    private let lock = NSLock()
    private var last = -1

    init(label: String) { self.label = label }

    func update(_ fraction: Double) {
        let pct = Int(fraction * 100)
        let shouldPrint = lock.withLock {
            guard pct != last else { return false }
            last = pct
            return true
        }
        if shouldPrint {
            print("\r\(label): \(pct)%", terminator: "")
            fflush(stdout)
        }
    }
}
