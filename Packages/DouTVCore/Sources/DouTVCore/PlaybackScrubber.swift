import Foundation

public enum PlaybackScrubber {
    public static let tvOSDragSensitivity = 0.5
    public static let minimumCommitDelta: TimeInterval = 0.05

    public static func seekDelta(
        horizontalTranslation: Double,
        trackWidth: Double,
        duration: TimeInterval,
        sensitivity: Double = 1
    ) -> TimeInterval {
        guard trackWidth > 0, duration.isFinite, duration > 0 else { return 0 }
        return horizontalTranslation / trackWidth * duration * sensitivity
    }

    /// Resolves the final absolute position after a drag preview.
    /// Callers should commit this value once, when the gesture ends.
    public static func seekTarget(
        startTime: TimeInterval,
        horizontalTranslation: Double,
        trackWidth: Double,
        duration: TimeInterval,
        sensitivity: Double = 1
    ) -> TimeInterval {
        guard duration.isFinite, duration > 0 else {
            return max(0, startTime)
        }
        let target = startTime + seekDelta(
            horizontalTranslation: horizontalTranslation,
            trackWidth: trackWidth,
            duration: duration,
            sensitivity: sensitivity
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
