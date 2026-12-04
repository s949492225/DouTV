import Foundation

public struct FeedAuthor: Codable, Equatable, Hashable, Sendable {
    public let name: String
    public let avatar: String?
    public let secUid: String?
    public let uid: String?

    public init(name: String, avatar: String? = nil, secUid: String? = nil, uid: String? = nil) {
        self.name = name
        self.avatar = avatar
        self.secUid = secUid
        self.uid = uid
    }
}

public struct FeedStats: Codable, Equatable, Sendable {
    public let digg: Int
    public let comment: Int
    public let collect: Int
    public let share: Int

    public init(digg: Int = 0, comment: Int = 0, collect: Int = 0, share: Int = 0) {
        self.digg = digg
        self.comment = comment
        self.collect = collect
        self.share = share
    }
}

public struct FeedItem: Codable, Equatable, Identifiable, Sendable {
    public let id: String
    public let desc: String
    public let width: Double
    public let height: Double
    public let duration: Double
    public let play: String?
    public let cover: String?
    public let author: FeedAuthor
    public let stats: FeedStats
    public let music: String
    public let isAd: Bool?
    public let publishedAt: TimeInterval?
    public let userDigged: Int?
    public let isCollect: Int?

    public init(
        id: String,
        desc: String,
        width: Double,
        height: Double,
        duration: Double,
        play: String? = nil,
        cover: String? = nil,
        author: FeedAuthor,
        stats: FeedStats = FeedStats(),
        music: String = "",
        isAd: Bool? = nil,
        publishedAt: TimeInterval? = nil,
        userDigged: Int? = nil,
        isCollect: Int? = nil
    ) {
        self.id = id
        self.desc = desc
        self.width = width
        self.height = height
        self.duration = duration
        self.play = play
        self.cover = cover
        self.author = author
        self.stats = stats
        self.music = music
        self.isAd = isAd
        self.publishedAt = publishedAt
        self.userDigged = userDigged
        self.isCollect = isCollect
    }

    public var playbackURL: URL? {
        play.flatMap(URL.init(string:))
    }

    public var coverURL: URL? {
        cover.flatMap(URL.init(string:))
    }

    public var aspectRatio: Double {
        guard width.isFinite, height.isFinite, width > 0, height > 0 else {
            return 16.0 / 9.0
        }
        return width / height
    }

    public var isPortrait: Bool {
        aspectRatio < 1
    }

    public var isPlayable: Bool {
        playbackURL != nil
    }
}

public struct FeedPage: Codable, Equatable, Sendable {
    public let status: Int
    public let items: [FeedItem]
    public let hasMore: Bool
    public let message: String?

    public init(status: Int, items: [FeedItem], hasMore: Bool, message: String? = nil) {
        self.status = status
        self.items = items
        self.hasMore = hasMore
        self.message = message
    }

    enum CodingKeys: String, CodingKey {
        case status
        case items
        case hasMore
        case message = "msg"
    }
}

public struct CommentItem: Codable, Equatable, Identifiable, Sendable {
    public let id: String
    public let text: String
    public let name: String
    public let avatar: String?
    public let digg: Int
    public let time: Double
    public let replies: Int
    public let ip: String?

    public init(
        id: String,
        text: String,
        name: String,
        avatar: String? = nil,
        digg: Int = 0,
        time: Double = 0,
        replies: Int = 0,
        ip: String? = nil
    ) {
        self.id = id
        self.text = text
        self.name = name
        self.avatar = avatar
        self.digg = digg
        self.time = time
        self.replies = replies
        self.ip = ip
    }
}

public struct CommentPage: Codable, Equatable, Sendable {
    public let status: Int
    public let items: [CommentItem]
    public let cursor: Int
    public let hasMore: Bool
    public let total: Int
    public let message: String?

    public init(
        status: Int,
        items: [CommentItem],
        cursor: Int = 0,
        hasMore: Bool = false,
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
