/// The screen that covers the console while a game installs: working (with only Cancelar),
/// choosing which program is the game, or failed (with only Volver).
public enum GameInstallScreen: Sendable, Equatable {
    case working(name: String, step: GameInstallStep)
    /// `focused` past the last program is Cancelar.
    case choosing(PendingGameChoice, focused: Int)
    /// `reason` is nil for an error with nothing more to say.
    case failed(name: String, reason: GameInstallError?)

    public enum Command: Sendable, Equatable {
        /// Stop and remove what was installed.
        case cancel
        case choose(GameCandidate)
        case close
    }

    public mutating func handle(_ action: ConsoleAction) -> Command? {
        switch self {
        case .working:
            return action == .confirm ? .cancel : nil
        case .choosing(let choice, let focused):
            switch action {
            case .up:
                self = .choosing(choice, focused: max(focused - 1, 0))
            case .down:
                self = .choosing(choice, focused: min(focused + 1, choice.candidates.count))
            case .back:
                return .cancel
            case .confirm:
                return choice.candidates.indices.contains(focused) ? .choose(choice.candidates[focused]) : .cancel
            default: break
            }
            return nil
        case .failed:
            return action == .confirm || action == .back ? .close : nil
        }
    }

    /// A click on a program, or on Cancelar (one past the last program).
    public mutating func focus(_ index: Int) {
        guard case .choosing(let choice, _) = self, (0...choice.candidates.count).contains(index) else { return }
        self = .choosing(choice, focused: index)
    }
}
