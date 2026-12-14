public enum GraphicsBackend: String, Codable, Sendable, CaseIterable {
    case automatic, d3dMetal, dxvk, wined3d

    /// The backend actually used, given what is installed.
    public func resolved(dxvkInstalled: Bool, d3dMetalAvailable: Bool) -> GraphicsBackend {
        switch self {
        case .automatic, .d3dMetal:
            if d3dMetalAvailable { return .d3dMetal }
            return dxvkInstalled ? .dxvk : .wined3d
        case .dxvk:
            return dxvkInstalled ? .dxvk : .wined3d
        case .wined3d:
            return .wined3d
        }
    }
}
