import Foundation

public struct FeedSequencer: Equatable, Sendable {
    public static let prefetchThreshold = 4

    public private(set) var items: [FeedItem]
    public private(set) var currentID: String?

    public init(items: [FeedItem] = [], currentID: String? = nil) {
        self.items = Self.uniquePlayable(items)
        if let currentID, self.items.contains(where: { $0.id == currentID }) {
            self.currentID = currentID
        } else {
            self.currentID = self.items.first?.id
        }
    }

    public var currentIndex: Int? {
        guard let currentID else { return nil }
        return items.firstIndex(where: { $0.id == currentID })
    }

    public var current: FeedItem? {
        currentIndex.map { items[$0] }
    }

    public mutating func replace(with newItems: [FeedItem]) {
        items = Self.uniquePlayable(newItems)
        currentID = items.first?.id
    }

    @discardableResult
    public mutating func append(_ newItems: [FeedItem]) -> Int {
        let replacements = Dictionary(
            Self.uniquePlayable(newItems).map { ($0.id, $0) },
            uniquingKeysWith: { _, latest in latest }
        )
        items = items.map { replacements[$0.id] ?? $0 }
        var seen = Set(items.map(\.id))
        let fresh = Self.uniquePlayable(newItems).filter { seen.insert($0.id).inserted }
        items.append(contentsOf: fresh)
        if currentID == nil { currentID = items.first?.id }
        return fresh.count
    }

    @discardableResult
    public mutating func move(_ direction: FeedDirection) -> FeedItem? {
        guard let index = currentIndex else {
            currentID = items.first?.id
            return current
        }
        let requested = direction == .next ? index + 1 : index - 1
        guard items.indices.contains(requested) else { return nil }
        currentID = items[requested].id
        return current
    }

    @discardableResult
    public mutating func select(id: String) -> Bool {
        guard items.contains(where: { $0.id == id }) else { return false }
        currentID = id
        return true
    }

    public var needsMore: Bool {
        needsMore(threshold: Self.prefetchThreshold)
    }

    public func needsMore(threshold: Int) -> Bool {
        guard let index = currentIndex else { return true }
        return items.count - index - 1 < threshold
    }

    public static func uniquePlayable(_ items: [FeedItem]) -> [FeedItem] {
        var seen = Set<String>()
        return items.filter { item in
            item.isPlayable && !item.id.isEmpty && seen.insert(item.id).inserted
        }
    }
}

public enum FeedDirection: Equatable, Sendable {
    case next
    case previous
}

public enum PlaybackCompletionPolicy {
    public static let completionThreshold = 0.95

    public static func didComplete(
        currentTime: Double,
        duration: Double,
        fallbackDuration: Double = 0
    ) -> Bool {
        let effectiveDuration = duration > 0 ? duration : fallbackDuration
        guard
            currentTime.isFinite,
            effectiveDuration.isFinite,
            currentTime >= 0,
            effectiveDuration > 0
        else {
            return false
        }
        return currentTime / effectiveDuration >= completionThreshold
    }
}
