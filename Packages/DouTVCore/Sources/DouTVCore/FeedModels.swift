import Foundation

public struct FeedAuthor: Codable, Equatable, Hashable, Sendable {
    public let name: String
    public let avatar: String?
    public let secUid: String?
    public let uid: String?
    public let douyinID: String?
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
        douyinID: String? = nil,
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
        self.douyinID = douyinID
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
        case douyinID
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
        douyinID = try values.decodeIfPresent(String.self, forKey: .douyinID)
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
            || douyinID?.isEmpty == false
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
            douyinID: douyinID,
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
    public let douyinID: String?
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
        douyinID: String? = nil,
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
        self.douyinID = douyinID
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
            douyinID: douyinID,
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
            douyinID: douyinID ?? author.douyinID,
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

public struct FeedVideoGear: Codable, Equatable, Sendable {
    public let resolution: Int
    public let url: String

    public init(resolution: Int, url: String) {
        self.resolution = resolution
        self.url = url
    }
}

public enum FeedVideoQuality: String, CaseIterable, Identifiable, Sendable {
    case auto
    case p1080 = "1080"
    case p720 = "720"
    case p540 = "540"

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .auto: "自动"
        case .p1080: "1080p"
        case .p720: "720p"
        case .p540: "540p"
        }
    }

    public var maxResolution: Int? {
        self == .auto ? nil : Int(rawValue)
    }
}

public enum FeedDanmakuDensity: String, CaseIterable, Identifiable, Sendable {
    case light
    case standard
    case high

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .light: "精简"
        case .standard: "标准"
        case .high: "丰富"
        }
    }

    public var visibleLimit: Int {
        switch self {
        case .light: 20
        case .standard: 60
        case .high: 200
        }
    }

    public var maxLanes: Int {
        switch self {
        case .light: 2
        case .standard: 4
        case .high: 5
        }
    }

    public var maxPerSecond: Int {
        switch self {
        case .light: 3
        case .standard: 6
        case .high: 12
        }
    }
}

public enum FeedDanmakuFontSize: String, CaseIterable, Identifiable, Sendable {
    case small
    case standard
    case large
    case extraLarge = "extra-large"

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .small: "小"
        case .standard: "标准"
        case .large: "大"
        case .extraLarge: "特大"
        }
    }

    public var pointSize: CGFloat {
        switch self {
        case .small: 22
        case .standard: 26
        case .large: 30
        case .extraLarge: 34
        }
    }
}

public enum FeedDanmakuWeight: String, CaseIterable, Identifiable, Sendable {
    case regular
    case medium
    case semibold
    case bold

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .regular: "常规"
        case .medium: "中等"
        case .semibold: "半粗"
        case .bold: "粗体"
        }
    }

    public var widthScale: CGFloat {
        switch self {
        case .regular: 0.98
        case .medium: 1
        case .semibold: 1.04
        case .bold: 1.08
        }
    }
}

public enum FeedDanmakuTopMargin: String, CaseIterable, Identifiable, Sendable {
    case near
    case standard
    case relaxed
    case lower

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .near: "近"
        case .standard: "标准"
        case .relaxed: "远"
        case .lower: "更低"
        }
    }

    public var points: CGFloat {
        switch self {
        case .near: 12
        case .standard: 28
        case .relaxed: 48
        case .lower: 72
        }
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
    public let gears: [FeedVideoGear]?
    public let hashtags: [String]?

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
        isCollect: Int? = nil,
        gears: [FeedVideoGear]? = nil,
        hashtags: [String]? = nil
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
        self.gears = gears
        self.hashtags = hashtags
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
        guard let playbackURL else { return false }
        return ["http", "https"].contains(
            playbackURL.scheme?.lowercased() ?? ""
        )
    }

    public func playbackURL(maxResolution: Int?) -> URL? {
        playbackURLs(maxResolution: maxResolution).first
    }

    /// Returns all distinct playback sources in preference order. If the
    /// preferred quality or its signed URL fails, the player can advance to
    /// the remaining gear URLs and finally the item's default play address
    /// instead of leaving a blank standalone playback page.
    public func playbackURLs(maxResolution: Int?) -> [URL] {
        var ordered: [URL] = []
        var seen = Set<String>()

        func append(_ rawURL: String?) {
            guard
                let rawURL,
                let url = URL(string: rawURL),
                ["http", "https"].contains(
                    url.scheme?.lowercased() ?? ""
                ),
                seen.insert(url.absoluteString).inserted
            else {
                return
            }
            ordered.append(url)
        }

        if let maxResolution, let gears, !gears.isEmpty {
            for gear in gears
            .filter({ $0.resolution > 0 && $0.resolution <= maxResolution })
            .sorted(by: { $0.resolution > $1.resolution }) {
                guard gear.url != play else { continue }
                append(gear.url)
            }
            append(play)
        } else {
            append(play)
            for gear in (gears ?? [])
            .filter({ $0.resolution > 0 })
            .sorted(by: { $0.resolution > $1.resolution }) {
                guard gear.url != play else { continue }
                append(gear.url)
            }
        }
        return ordered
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
    public let uid: String?
    public let isDigged: Int?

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
        images: [String]? = nil,
        uid: String? = nil,
        isDigged: Int? = nil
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
        self.uid = uid
        self.isDigged = isDigged
    }

    public var likedByViewer: Bool {
        (isDigged ?? 0) != 0
    }

    public func updatingLiked(_ liked: Bool) -> CommentItem {
        CommentItem(
            id: id,
            text: text,
            name: name,
            avatar: avatar,
            digg: max(0, digg + (liked == likedByViewer ? 0 : (liked ? 1 : -1))),
            time: time,
            replies: replies,
            ip: ip,
            replyToName: replyToName,
            images: images,
            uid: uid,
            isDigged: liked ? 1 : 0
        )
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
