import Foundation

public struct AuthorWorksPager: Equatable, Sendable {
    public private(set) var items: [FeedItem]
    public private(set) var cursor: String
    public private(set) var hasMore: Bool

    public init(
        cursor: String = "0",
        hasMore: Bool = true
    ) {
        items = []
        self.cursor = cursor
        self.hasMore = hasMore
    }

    public mutating func reset() {
        self = Self()
    }

    @discardableResult
    public mutating func accept(_ page: FeedPage) -> Int {
        let requestedCursor = cursor
        var seen = Set(items.map(\.id))
        var fresh: [FeedItem] = []

        for item in page.items where item.isPlayable {
            guard seen.insert(item.id).inserted else { continue }
            fresh.append(item)
        }

        items.append(contentsOf: fresh)
        let nextCursor = page.cursor ?? requestedCursor
        cursor = nextCursor
        hasMore = page.hasMore
            && nextCursor != requestedCursor
        return fresh.count
    }

    @discardableResult
    public mutating func merge(
        _ incoming: [FeedItem],
        cursor: String? = nil,
        hasMore: Bool? = nil
    ) -> Int {
        var seen = Set(items.map(\.id))
        let fresh = incoming.filter {
            $0.isPlayable && seen.insert($0.id).inserted
        }
        items.append(contentsOf: fresh)
        if let cursor {
            self.cursor = cursor
        }
        if let hasMore {
            self.hasMore = hasMore
        }
        return fresh.count
    }

    public mutating func showFallback(_ item: FeedItem) {
        items = item.isPlayable ? [item] : []
        cursor = "0"
        hasMore = false
    }
}
