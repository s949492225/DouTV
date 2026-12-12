import Foundation

/// Immutable handoff used to construct one independent playback-page session.
///
/// Mutable playback queues, pagination, focus, and player state belong to the
/// newly created page. This seed only captures the source page's stable identity
/// and the initial values needed to construct that page.
public struct TVPlaybackPageSeed: Equatable, Sendable {
    public let sourcePageInstanceID: UUID
    public let author: FeedAuthor
    public let authorName: String
    public let sourceItem: FeedItem
    public let works: [FeedItem]
    public let currentWorkID: String
    public let profile: FeedUserProfile?
    public let cursor: String
    public let hasMore: Bool
    public let selectedChannel: FeedChannel
    public let accountProfile: FeedUserProfile?
    public let accountScope: String?
    public let initialPlaybackTime: Double
    public let autoplay: Bool

    public init(
        sourcePageInstanceID: UUID,
        author: FeedAuthor,
        authorName: String? = nil,
        sourceItem: FeedItem,
        works: [FeedItem],
        currentWorkID: String,
        profile: FeedUserProfile? = nil,
        cursor: String = "0",
        hasMore: Bool = false,
        selectedChannel: FeedChannel,
        accountProfile: FeedUserProfile? = nil,
        accountScope: String? = nil,
        initialPlaybackTime: Double = 0,
        autoplay: Bool = true
    ) {
        self.sourcePageInstanceID = sourcePageInstanceID
        self.author = author
        self.authorName = authorName ?? author.name
        self.sourceItem = sourceItem
        self.works = works
        self.currentWorkID = currentWorkID
        self.profile = profile
        self.cursor = cursor
        self.hasMore = hasMore
        self.selectedChannel = selectedChannel
        self.accountProfile = accountProfile
        self.accountScope = accountScope
        self.initialPlaybackTime = max(0, initialPlaybackTime)
        self.autoplay = autoplay
    }

    /// The source author's playable works in source order, deduplicated by ID.
    public var eligibleWorks: [FeedItem] {
        FeedSequencer.uniquePlayable(
            works.filter { author.matchesAuthor(of: $0) }
        )
    }

    /// Resolve by stable work ID and fall back only when that work disappeared.
    public var resolvedCurrentWorkID: String? {
        let eligible = eligibleWorks
        if eligible.contains(where: { $0.id == currentWorkID }) {
            return currentWorkID
        }
        return eligible.first?.id
    }
}
