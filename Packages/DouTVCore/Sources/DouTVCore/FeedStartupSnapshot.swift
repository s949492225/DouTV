import Foundation

/// A short-lived on-device snapshot used to start the recommendation surface
/// immediately while the signed network request refreshes in the background.
public struct FeedStartupSnapshot: Codable, Equatable, Sendable {
    public static let currentVersion = 2

    public let version: Int
    public let items: [FeedItem]
    public let currentID: String
    public let watchedIDs: [String]
    public let cachedAt: Date

    public init(
        version: Int = Self.currentVersion,
        items: [FeedItem],
        currentID: String,
        watchedIDs: [String] = [],
        cachedAt: Date
    ) {
        self.version = version
        self.items = items
        self.currentID = currentID
        self.watchedIDs = watchedIDs
        self.cachedAt = cachedAt
    }

    public func isUsable(
        now: Date = Date(),
        maximumAge: TimeInterval
    ) -> Bool {
        guard version == Self.currentVersion, maximumAge > 0 else {
            return false
        }
        let age = now.timeIntervalSince(cachedAt)
        guard age >= -60, age <= maximumAge else {
            return false
        }
        let sequence = FeedSequencer(items: items, currentID: currentID)
        return sequence.currentID == currentID && sequence.current != nil
    }

    public var sequence: FeedSequencer? {
        let sequence = FeedSequencer(items: items, currentID: currentID)
        guard sequence.currentID == currentID, sequence.current != nil else {
            return nil
        }
        return sequence
    }

    /// The snapshot's current item was already on screen when the snapshot was
    /// written, so it must never be restored as unseen even if the compacted
    /// account history file lags behind during process termination.
    public func unseenItems(seenIDs: Set<String>) -> [FeedItem] {
        guard let sequence else { return [] }
        var excluded = seenIDs
        excluded.formUnion(watchedIDs)
        excluded.insert(currentID)
        return sequence.items.filter { !excluded.contains($0.id) }
    }
}
