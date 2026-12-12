import Foundation

/// A restorable playback position for one feed channel and work.
public struct FeedPlaybackCheckpoint: Equatable, Sendable {
    public let itemID: String
    public let time: TimeInterval
    public let wasPlaying: Bool

    public init(
        itemID: String,
        time: TimeInterval,
        wasPlaying: Bool
    ) {
        self.itemID = itemID
        self.time = time.isFinite ? max(0, time) : 0
        self.wasPlaying = wasPlaying
    }
}

/// Retains one latest checkpoint per feed channel.
///
/// Channel switching is a presentation change, not a request to restart the
/// active short. Keeping this state in Core makes the selected work, playback
/// time, and play intent independently testable from AVPlayer.
public struct FeedPlaybackCheckpointStore: Equatable, Sendable {
    private var checkpoints: [FeedChannel: FeedPlaybackCheckpoint] = [:]

    public init() {}

    public mutating func save(
        channel: FeedChannel,
        itemID: String,
        time: TimeInterval,
        wasPlaying: Bool
    ) {
        checkpoints[channel] = FeedPlaybackCheckpoint(
            itemID: itemID,
            time: time,
            wasPlaying: wasPlaying
        )
    }

    public mutating func save(
        channel: FeedChannel,
        checkpoint: FeedPlaybackCheckpoint
    ) {
        checkpoints[channel] = checkpoint
    }

    public func checkpoint(
        for channel: FeedChannel,
        itemID: String
    ) -> FeedPlaybackCheckpoint? {
        guard checkpoints[channel]?.itemID == itemID else { return nil }
        return checkpoints[channel]
    }

    public mutating func remove(channel: FeedChannel) {
        checkpoints.removeValue(forKey: channel)
    }

    public mutating func removeAll() {
        checkpoints.removeAll()
    }
}
