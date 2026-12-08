import Foundation

public enum ShortsPlayPauseAction: Equatable, Sendable {
    case togglePlayback
    case refreshRecommendations
}

public struct ShortsPlayPauseRouter: Sendable {
    public static let doublePressInterval: TimeInterval = 0.38

    private var lastPressAt: TimeInterval?

    public init() {}

    public mutating func action(forPressAt timestamp: TimeInterval) -> ShortsPlayPauseAction {
        if let lastPressAt {
            let elapsed = timestamp - lastPressAt
            if elapsed >= 0, elapsed <= Self.doublePressInterval {
                self.lastPressAt = nil
                return .refreshRecommendations
            }
        }
        self.lastPressAt = timestamp
        return .togglePlayback
    }
}
