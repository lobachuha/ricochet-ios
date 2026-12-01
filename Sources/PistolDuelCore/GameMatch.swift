import Foundation

public enum Duelist: String, Equatable, Sendable {
    case player
    case bot
}

public enum MatchPhase: Equatable, Sendable {
    case ready
    case active
    case betweenRounds(winner: Duelist)
    case finished(winner: Duelist)
}

public struct GameMatch: Equatable, Sendable {
    public private(set) var playerWins = 0
    public private(set) var botWins = 0
    public private(set) var roundNumber = 0
    public private(set) var phase: MatchPhase = .ready

    public init() {}

    public mutating func start() {
        playerWins = 0
        botWins = 0
        roundNumber = 1
        phase = .active
    }

    /// Resolves the first hit in an active round. Further contacts are ignored.
    public mutating func recordHit(by winner: Duelist) {
        guard phase == .active else { return }

        switch winner {
        case .player: playerWins += 1
        case .bot: botWins += 1
        }

        if playerWins == 2 || botWins == 2 || roundNumber >= 3 {
            phase = .finished(winner: winner)
        } else {
            phase = .betweenRounds(winner: winner)
        }
    }

    public mutating func startNextRound() {
        guard case .betweenRounds = phase, roundNumber < 3 else { return }
        roundNumber += 1
        phase = .active
    }
}

public enum GameTuning {
    public static let playerShotCooldown: TimeInterval = 0.24
    public static let botShotDelayRange: ClosedRange<TimeInterval> = 2.2...3.6
    public static let bulletTrailDuration: TimeInterval = 0.20
    public static let roundTransitionDuration: TimeInterval = 2.0
}
