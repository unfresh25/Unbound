/// Which Steam a game comes from: Windows Steam in Unbound's bottle, or the native Mac Steam.
public enum SteamStore: String, Codable, Sendable, Equatable, CaseIterable {
    case windows, mac
}
