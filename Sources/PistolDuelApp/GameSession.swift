import Combine

@MainActor
final class GameSession: ObservableObject {
    @Published private(set) var match = GameMatch()
    @Published var isInGame = false
    @Published private(set) var isPaused = false
    @Published private(set) var isResolvingHit = false

    var canPause: Bool {
        isInGame && (match.phase == .active || isResolvingHit)
    }

    func startMatch() {
        match.start()
        isInGame = true
        isPaused = false
        isResolvingHit = false
    }

    func pauseMatch() {
        guard canPause, !isPaused else { return }
        isPaused = true
    }

    func resumeMatch() {
        guard isInGame, isPaused else { return }
        isPaused = false
    }

    func returnToMenu() {
        isInGame = false
        isPaused = false
        isResolvingHit = false
    }

    func recordHit(by winner: Duelist) {
        guard match.phase == .active else { return }
        match.recordHit(by: winner)
        isResolvingHit = true
    }

    func completeRoundTransition() {
        guard isResolvingHit else { return }
        isResolvingHit = false
        match.startNextRound()
    }
}
