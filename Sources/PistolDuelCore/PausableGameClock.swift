import Foundation

/// Converts a monotonic timestamp into game time while excluding paused intervals.
public struct PausableGameClock: Equatable, Sendable {
    private var totalPausedDuration = 0.0
    private var pauseStartedAt: Double?

    public init() {}

    public func gameTime(for timestamp: Double) -> Double {
        let currentPauseDuration = pauseStartedAt.map { max(0, timestamp - $0) } ?? 0
        return timestamp - totalPausedDuration - currentPauseDuration
    }

    public mutating func pause(at timestamp: Double) {
        guard timestamp.isFinite, pauseStartedAt == nil else { return }
        pauseStartedAt = timestamp
    }

    public mutating func resume(at timestamp: Double) {
        guard timestamp.isFinite, let pauseStartedAt else { return }
        totalPausedDuration += max(0, timestamp - pauseStartedAt)
        self.pauseStartedAt = nil
    }

    public mutating func reset() {
        totalPausedDuration = 0
        pauseStartedAt = nil
    }
}
