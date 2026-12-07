import Foundation

public struct FeedAuthor: Codable, Equatable, Hashable, Sendable {
    public let name: String
    public let avatar: String?
    public let secUid: String?
    public let uid: String?
    public let signature: String
    public let cover: String?
    public let followers: Int
    public let following: Int
    public let likes: Int
    public let works: Int
    public let ip: String?

    public init(
        name: String,
        avatar: String? = nil,
        secUid: String? = nil,
        uid: String? = nil,
        signature: String = "",
        cover: String? = nil,
        followers: Int = 0,
        following: Int = 0,
        likes: Int = 0,
        works: Int = 0,
        ip: String? = nil
    ) {
        self.name = name
        self.avatar = avatar
        self.secUid = secUid
        self.uid = uid
        self.signature = signature
        self.cover = cover
        self.followers = followers
        self.following = following
        self.likes = likes
        self.works = works
        self.ip = ip
    }

    private enum CodingKeys: String, CodingKey {
        case name
        case avatar
        case secUid
        case uid
        case signature
        case cover
        case followers
        case following
        case likes
        case works
        case ip
    }

    public init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        name = try values.decode(String.self, forKey: .name)
        avatar = try values.decodeIfPresent(String.self, forKey: .avatar)
        secUid = try values.decodeIfPresent(String.self, forKey: .secUid)
        uid = try values.decodeIfPresent(String.self, forKey: .uid)
        signature = try values.decodeIfPresent(String.self, forKey: .signature) ?? ""
        cover = try values.decodeIfPresent(String.self, forKey: .cover)
        followers = try values.decodeIfPresent(Int.self, forKey: .followers) ?? 0
        following = try values.decodeIfPresent(Int.self, forKey: .following) ?? 0
        likes = try values.decodeIfPresent(Int.self, forKey: .likes) ?? 0
        works = try values.decodeIfPresent(Int.self, forKey: .works) ?? 0
        ip = try values.decodeIfPresent(String.self, forKey: .ip)
    }

    public var hasExtendedProfile: Bool {
        !signature.isEmpty
            || cover?.isEmpty == false
            || followers > 0
            || following > 0
            || likes > 0
            || works > 0
            || ip?.isEmpty == false
    }

    public func profile(followStatus: Int = 0, blocked: Bool = false) -> FeedUserProfile {
        FeedUserProfile(
            name: name,
            avatar: avatar,
            signature: signature,
            secUid: secUid ?? "",
            uid: uid ?? "",
            followers: followers,
            following: following,
            likes: likes,
            works: works,
            ip: ip,
            cover: cover,
            followStatus: followStatus,
            blocked: blocked
        )
    }
}

public struct FeedUserProfile: Codable, Equatable, Sendable {
    public let name: String
    public let avatar: String?
    public let signature: String
    public let secUid: String
    public let uid: String
    public let followers: Int
    public let following: Int
    public let likes: Int
    public let works: Int
    public let ip: String?
    public let cover: String?
    public let followStatus: Int
    public let blocked: Bool

    public init(
        name: String,
        avatar: String? = nil,
        signature: String = "",
        secUid: String,
        uid: String,
        followers: Int = 0,
        following: Int = 0,
        likes: Int = 0,
        works: Int = 0,
        ip: String? = nil,
        cover: String? = nil,
        followStatus: Int = 0,
        blocked: Bool = false
    ) {
        self.name = name
        self.avatar = avatar
        self.signature = signature
        self.secUid = secUid
        self.uid = uid
        self.followers = followers
        self.following = following
        self.likes = likes
        self.works = works
        self.ip = ip
        self.cover = cover
        self.followStatus = followStatus
        self.blocked = blocked
    }

    public var isFollowing: Bool {
        followStatus > 0
    }

    public func updatingFollowStatus(_ status: Int) -> FeedUserProfile {
        FeedUserProfile(
            name: name,
            avatar: avatar,
            signature: signature,
            secUid: secUid,
            uid: uid,
            followers: followers,
            following: following,
            likes: likes,
            works: works,
            ip: ip,
            cover: cover,
            followStatus: status,
            blocked: blocked
        )
    }

    public func mergingFallback(_ author: FeedAuthor) -> FeedUserProfile {
        FeedUserProfile(
            name: name.isEmpty ? author.name : name,
            avatar: avatar ?? author.avatar,
            signature: signature.isEmpty ? author.signature : signature,
            secUid: secUid.isEmpty ? (author.secUid ?? "") : secUid,
            uid: uid.isEmpty ? (author.uid ?? "") : uid,
            followers: followers > 0 ? followers : author.followers,
            following: following > 0 ? following : author.following,
            likes: likes > 0 ? likes : author.likes,
            works: works > 0 ? works : author.works,
            ip: ip ?? author.ip,
            cover: cover ?? author.cover,
            followStatus: followStatus,
            blocked: blocked
        )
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
    public let cursor: String?

    public init(
        status: Int,
        items: [FeedItem],
        hasMore: Bool,
        message: String? = nil,
        cursor: String? = nil
    ) {
        self.status = status
        self.items = items
        self.hasMore = hasMore
        self.message = message
        self.cursor = cursor
    }

    enum CodingKeys: String, CodingKey {
        case status
        case items
        case hasMore
        case message = "msg"
        case cursor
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
    public let replyToName: String?
    public let images: [String]?

    public init(
        id: String,
        text: String,
        name: String,
        avatar: String? = nil,
        digg: Int = 0,
        time: Double = 0,
        replies: Int = 0,
        ip: String? = nil,
        replyToName: String? = nil,
        images: [String]? = nil
    ) {
        self.id = id
        self.text = text
        self.name = name
        self.avatar = avatar
        self.digg = digg
        self.time = time
        self.replies = replies
        self.ip = ip
        self.replyToName = replyToName
        self.images = images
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
