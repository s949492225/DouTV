import Foundation

public enum TVAuthorSwipeDecision: Equatable, Sendable {
    case ignore
    case preview(progress: Double)
    case commit
    case cancel
}

public enum TVAuthorSwipePolicy {
    public static let startDistance = 16.0
    public static let commitDistance = 140.0
    public static let commitVelocity = 650.0
    public static let horizontalDominance = 1.25

    public static func update(
        isTracking: Bool,
        translationX: Double,
        translationY: Double
    ) -> TVAuthorSwipeDecision {
        guard isHorizontallyDominant(
            horizontal: translationX,
            vertical: translationY
        ) else {
            return isTracking ? .cancel : .ignore
        }

        guard translationX < 0 else {
            return isTracking ? .cancel : .ignore
        }
        if !isTracking {
            guard translationX <= -startDistance else { return .ignore }
        }
        return .preview(progress: min(1, -translationX / commitDistance))
    }

    public static func end(
        translationX: Double,
        translationY: Double,
        velocityX: Double,
        velocityY: Double
    ) -> TVAuthorSwipeDecision {
        guard isHorizontallyDominant(
            horizontal: translationX,
            vertical: translationY
        ), translationX < 0 else {
            return .cancel
        }

        let horizontalVelocityDominates =
            abs(velocityX) >= abs(velocityY) * horizontalDominance
        if translationX <= -commitDistance ||
            (horizontalVelocityDominates && velocityX <= -commitVelocity) {
            return .commit
        }
        return .cancel
    }

    private static func isHorizontallyDominant(
        horizontal: Double,
        vertical: Double
    ) -> Bool {
        abs(horizontal) >= abs(vertical) * horizontalDominance
    }
}
