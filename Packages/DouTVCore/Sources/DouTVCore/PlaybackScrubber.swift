import Foundation

public enum PlaybackScrubber {
    public static let minimumCommitDelta: TimeInterval = 0.05
    public static let maximumAdaptiveSpan: TimeInterval = 90
    public static let dragAccelerationExponent: Double = 1.45

    public static func seekDelta(
        horizontalTranslation: Double,
        trackWidth: Double,
        duration: TimeInterval
    ) -> TimeInterval {
        guard
            trackWidth > 0,
            duration.isFinite,
            duration > 0,
            horizontalTranslation.isFinite
        else {
            return 0
        }
        let normalized = min(
            max(horizontalTranslation / trackWidth, -1),
            1
        )
        let acceleratedMagnitude = pow(
            abs(normalized),
            dragAccelerationExponent
        )
        let direction = normalized < 0 ? -1.0 : 1.0
        let span = min(duration, maximumAdaptiveSpan)
        return direction * acceleratedMagnitude * span
    }

    /// Resolves the final absolute position after a drag preview.
    /// Callers should commit this value once, when the gesture ends.
    public static func seekTarget(
        startTime: TimeInterval,
        horizontalTranslation: Double,
        trackWidth: Double,
        duration: TimeInterval
    ) -> TimeInterval {
        guard duration.isFinite, duration > 0 else {
            return max(0, startTime)
        }
        let target = startTime + seekDelta(
            horizontalTranslation: horizontalTranslation,
            trackWidth: trackWidth,
            duration: duration
        )
        return min(max(target, 0), duration)
    }

    public static func shouldCommit(
        startTime: TimeInterval,
        targetTime: TimeInterval,
        minimumDelta: TimeInterval = minimumCommitDelta
    ) -> Bool {
        guard
            startTime.isFinite,
            targetTime.isFinite,
            minimumDelta.isFinite,
            minimumDelta >= 0
        else {
            return false
        }
        return abs(targetTime - startTime) >= minimumDelta
    }
}
