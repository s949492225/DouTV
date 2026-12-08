import Foundation

public enum PlaybackScrubber {
    public static func seekDelta(
        horizontalTranslation: Double,
        trackWidth: Double,
        duration: TimeInterval
    ) -> TimeInterval {
        guard trackWidth > 0, duration > 0 else { return 0 }
        return horizontalTranslation / trackWidth * duration
    }
}
