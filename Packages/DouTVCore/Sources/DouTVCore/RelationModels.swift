import Foundation

public enum FeedRelationKind: String, CaseIterable, Identifiable, Sendable {
    case following
    case followers

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .following: "关注"
        case .followers: "粉丝"
        }
    }
}

public struct FeedRelationUser: Codable, Equatable, Identifiable, Sendable {
    public let uid: String
    public let secUid: String
    public let name: String
    public let avatar: String?
    public let signature: String

    public init(
        uid: String,
        secUid: String,
        name: String,
        avatar: String? = nil,
        signature: String = ""
    ) {
        self.uid = uid
        self.secUid = secUid
        self.name = name
        self.avatar = avatar
        self.signature = signature
    }

    public var id: String {
        uid.isEmpty ? secUid : uid
    }

    public var author: FeedAuthor {
        FeedAuthor(
            name: name,
            avatar: avatar,
            secUid: secUid.isEmpty ? nil : secUid,
            uid: uid.isEmpty ? nil : uid,
            signature: signature
        )
    }
}

public struct FeedRelationCursor: Codable, Equatable, Sendable {
    public var offset: Int
    public var maxTime: Int
    public var minTime: Int

    public init(offset: Int = 0, maxTime: Int = 0, minTime: Int = 0) {
        self.offset = offset
        self.maxTime = maxTime
        self.minTime = minTime
    }

    public func advanced(
        itemCount: Int,
        serverMaxTime: Int,
        serverMinTime: Int
    ) -> FeedRelationCursor {
        FeedRelationCursor(
            offset: offset + max(itemCount, 0),
            maxTime: serverMaxTime > 0 ? serverMaxTime : maxTime,
            minTime: serverMinTime > 0 ? serverMinTime : minTime
        )
    }

    public func stalled(before next: FeedRelationCursor) -> Bool {
        offset == next.offset
            && maxTime == next.maxTime
            && minTime == next.minTime
    }
}

public struct FeedRelationPage: Codable, Equatable, Sendable {
    public let status: Int
    public let items: [FeedRelationUser]
    public let cursor: FeedRelationCursor
    public let hasMore: Bool
    public let total: Int
    public let message: String?

    public init(
        status: Int,
        items: [FeedRelationUser],
        cursor: FeedRelationCursor,
        hasMore: Bool,
        total: Int = 0,
        message: String? = nil
    ) {
        self.status = status
        self.items = items
        self.cursor = cursor
        self.hasMore = hasMore
        self.total = total
        self.message = message
    }

    enum CodingKeys: String, CodingKey {
        case status
        case items
        case cursor
        case hasMore
        case total
        case message = "msg"
    }
}

public struct FeedRelationsPager: Equatable, Sendable {
    public private(set) var items: [FeedRelationUser] = []
    public private(set) var cursor = FeedRelationCursor()
    public private(set) var hasMore = true
    public private(set) var total = 0

    public init() {}

    public mutating func reset() {
        items = []
        cursor = FeedRelationCursor()
        hasMore = true
        total = 0
    }

    @discardableResult
    public mutating func accept(_ page: FeedRelationPage) -> [FeedRelationUser] {
        if page.total > 0 {
            total = page.total
        }
        let previousCursor = cursor
        var seen = Set(items.map(\.id))
        let fresh = page.items.filter { seen.insert($0.id).inserted }
        items.append(contentsOf: fresh)
        let stoppedByCursor = page.items.isEmpty
            || previousCursor.stalled(before: page.cursor)
        hasMore = page.hasMore && !stoppedByCursor && !fresh.isEmpty
        cursor = page.cursor
        return fresh
    }

    public mutating func remove(id: String) {
        let previousCount = items.count
        items.removeAll { $0.id == id }
        guard items.count < previousCount, total > 0 else { return }
        total -= 1
    }
}
