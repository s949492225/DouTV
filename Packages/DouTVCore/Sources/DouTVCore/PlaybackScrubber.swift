import Foundation

public enum PlaybackScrubber {
    public static func seekDelta(
        horizontalTranslation: Double,
        trackWidth: Double,
        duration: TimeInterval
    ) -> TimeInterval {
        guard trackWidth > 0, duration.isFinite, duration > 0 else { return 0 }
        return horizontalTranslation / trackWidth * duration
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
}
