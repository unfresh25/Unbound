import Foundation

/// A Wine prefix managed by Unbound. Users never see these directly.
public struct Bottle: Codable, Sendable, Equatable, Identifiable {
    public let id: String
    public var name: String
    public let createdAt: Date
    public var backend: GraphicsBackend
    public var dxvkInstalled: Bool

    public init(id: String, name: String, createdAt: Date, backend: GraphicsBackend = .automatic, dxvkInstalled: Bool = false) {
        self.id = id
        self.name = name
        self.createdAt = createdAt
        self.backend = backend
        self.dxvkInstalled = dxvkInstalled
    }
}
