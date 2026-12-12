import Combine
import DouTVCore
import Foundation
import UIKit

struct AuthorPlaybackContext: Equatable {
    let authorName: String
    let originItemID: String
    let isAuthorScoped: Bool
    let launchContext: AuthorPlaybackLaunchContext?
    let routeToken: TVRouteFocusToken
    let ownsModelRoute: Bool
}

struct AuthorPlaybackPanelSeed: Equatable {
    let items: [FeedItem]
    let cursor: String
    let hasMore: Bool
}

enum QueuePlaybackSource: Equatable {
    case library(DouyinLibraryKind)
    case collection(
        kind: DouyinCollectionKind,
        topicID: String
    )

    var title: String {
        switch self {
        case .library(let kind):
            kind.title
        case .collection(let kind, _):
            kind.title
        }
    }

    var libraryKind: DouyinLibraryKind? {
        if case .library(let kind) = self {
            return kind
        }
        return nil
    }

    var routeID: String {
        switch self {
        case .library(let kind):
            "route.library.playback.page.\(kind.rawValue)"
        case .collection(let kind, let topicID):
            "route.collection.playback.page.\(kind.rawValue).\(topicID)"
        }
    }

    var focusScopeID: String {
        switch self {
        case .library:
            "library.playback.page.focus"
        case .collection:
            "collection.playback.page.focus"
        }
    }

    var accessibilityPrefix: String {
        switch self {
        case .library:
            "doutv.library"
        case .collection:
            "doutv.collection"
        }
    }
}

struct QueuePlaybackContext: Equatable {
    let source: QueuePlaybackSource
    let sourceItemID: String
    let accountScope: String
    let routeToken: TVRouteFocusToken
    let ownsModelRoute: Bool
}

struct LivePlaybackContext: Equatable {
    let initialRoom: DouyinLiveRoom
    let routeToken: TVRouteFocusToken
    let ownsModelRoute: Bool
}

private struct AuthorWorksFillResult {
    let pager: AuthorWorksPager
    let pagesFetched: Int
    let budgetExhausted: Bool
}

struct CachedLibraryRecord: Codable, Equatable {
    let version: Int
    let items: [FeedItem]
    let cursor: String
    let hasMore: Bool
    let cachedAt: Date
}

enum FeedViewModelLifecycle {
    case root
    case detachedAuthorPlayback
}

@MainActor
final class FeedViewModel: ObservableObject {
    @Published private(set) var sequence = FeedSequencer()
    @Published private(set) var playerState = PlayerState()
    @Published private(set) var progressAutoHideRequest = 0
    @Published private(set) var loading = false
    @Published private(set) var refreshing = false
    @Published private(set) var initialLoadFinished = false
    @Published private(set) var errorMessage: String?
    @Published private(set) var liked: Set<String> = []
    @Published private(set) var collected: Set<String> = []
    @Published private(set) var libraryItems: [DouyinLibraryKind: [FeedItem]] = [:]
    @Published private(set) var libraryLoading: Set<DouyinLibraryKind> = []
    @Published private(set) var libraryErrors: [DouyinLibraryKind: String] = [:]
    @Published private(set) var libraryLoadCounts:
        [DouyinLibraryKind: Int] = [:]
    @Published private(set) var accountProfile: FeedUserProfile?
    @Published private(set) var comments: [CommentItem] = []
    @Published private(set) var commentsLoading = false
    @Published private(set) var commentLoadError: String?
    @Published private(set) var commentHasMore = false
    @Published private(set) var commentsPosting = false
    @Published private(set) var commentError: String?
    @Published private(set) var translatedComments: [String: String] = [:]
    @Published private(set) var translationLoading: Set<String> = []
    @Published private(set) var translationErrors: [String: String] = [:]
    @Published private(set) var commentActionLoading: Set<String> = []
    @Published private(set) var commentActionErrors: [String: String] = [:]
    @Published private(set) var commentLikeOverrides: [String: CommentItem] = [:]
    @Published private(set) var commentEmojis: [DouyinCommentEmoji] = []
    @Published private(set) var commentEmojisLoading = false
    @Published private(set) var danmakuItems: [DouyinDanmakuItem] = []
    @Published private(set) var danmakuLoading = false
    @Published private(set) var danmakuPosting = false
    @Published private(set) var danmakuError: String?
    @Published private(set) var searchResults: [FeedItem] = []
    @Published private(set) var searchLoading = false
    @Published private(set) var searchError: String?
    @Published private(set) var searchCursor = "0"
    @Published private(set) var searchHasMore = false
    @Published private(set) var generalSearchUsers: [DouyinSearchUser] = []
    @Published private(set) var searchVideoResults: [FeedItem] = []
    @Published private(set) var searchVideoCursor = "0"
    @Published private(set) var searchVideoHasMore = false
    @Published private(set) var searchKeyword = ""
    @Published private(set) var searchScope: DouyinSearchScope = .general
    @Published private(set) var searchUsers: [DouyinSearchUser] = []
    @Published private(set) var searchLiveRooms: [DouyinLiveRoom] = []
    @Published private(set) var searchUsersCursor = "0"
    @Published private(set) var searchLiveCursor = "0"
    @Published private(set) var searchUsersHasMore = false
    @Published private(set) var searchLiveHasMore = false
    @Published private(set) var searchHistory: [String]
    @Published private(set) var hotSearchWords: [DouyinHotSearchWord] = []
    @Published private(set) var hotSearchLoading = false
    @Published private(set) var hotSearchError: String?
    @Published private(set) var searchSuggestions: [String] = []
    @Published private(set) var searchSuggestionsLoading = false
    @Published private(set) var channelLoading = false
    @Published private(set) var liveRoomsLoading = false
    @Published private(set) var liveRooms: [DouyinLiveRoom] = []
    @Published private(set) var followedLiveRooms: [DouyinLiveRoom] = []
    @Published private(set) var followedLiveLoading = false
    @Published private(set) var currentLiveRoom: DouyinLiveRoom?
    @Published private(set) var liveChatMessages: [LiveChatMessage] = []
    @Published private(set) var liveChatLoading = false
    @Published private(set) var liveChatPosting = false
    @Published private(set) var liveChatError: String?
    @Published private(set) var toast: String?
    @Published private(set) var isLoggedIn = false
    @Published private(set) var authorPlaybackContext: AuthorPlaybackContext?
    @Published private(set) var authorPlaybackQueueInstanceID: UUID?
    @Published private(set) var authorPlaybackInitialLoading = false
    @Published private(set) var authorPlaybackLoadingMore = false
    @Published private(set) var detachedAuthorPlaybackSession:
        FeedViewModel?
    @Published private(set) var detachedAuthorPlaybackPresentationID: UUID?
    private(set) var authorPanelDismissedAt: TimeInterval = 0
    @Published private(set) var queuePlaybackContext: QueuePlaybackContext?
    @Published private(set) var queuePlaybackLoadingMore = false
    @Published private(set) var livePlaybackContext: LivePlaybackContext?
    @Published private(set) var routeFocusStack = TVRouteFocusStack()
    @Published var selectedChannel: FeedChannel = .recommended
    @Published var channelMessage: String?
    @Published var playbackRate: Float = 1
    @Published private(set) var isMuted = false
    @Published private(set) var startsMuted = false
    @Published private(set) var autoNext = false
    @Published private(set) var watchLaterMutatingItemID: String?
    @Published private(set) var videoQuality: FeedVideoQuality = .auto
    @Published private(set) var ambientEnabled = true
    @Published private(set) var danmakuEnabled = true
    @Published private(set) var danmakuDensity: FeedDanmakuDensity = .standard
    @Published private(set) var danmakuFontSize: FeedDanmakuFontSize = .standard
    @Published private(set) var danmakuWeight: FeedDanmakuWeight = .semibold
    @Published private(set) var danmakuTopMargin: FeedDanmakuTopMargin = .standard
    @Published private(set) var liveQualityKey: String?
    @Published private(set) var blockedKeywords: [String] = []
    @Published private(set) var showsAds = true
    @Published private(set) var cacheBytes: Int64 = 0

    let client: DouyinClient
    let playback: PlaybackController
    let login: DouyinLoginCoordinator
    let authorPlaybackUIState = TVFeedUIState()
    let playbackPageInstanceID = UUID()
    private(set) var playbackPageParentInstanceID: UUID?

    private let usesFixture: Bool
    private let lifecycle: FeedViewModelLifecycle
    private let recommendationSeenHistory: RecommendationSeenHistory
    private let startupCache: FeedStartupCache
    private let progressAutoHideDelay: Duration
    private var mediaPrefetchTask: Task<Void, Never>?
    private var mediaPrefetchGeneration = 0
    private var playbackPreloadOwner = ""
    private var playbackPreloadScope = "guest"
    private var liveMetadataPrewarmTask: Task<Void, Never>?
    private var liveNeighborPrefetchTask: Task<Void, Never>?
    private var messagePrewarmTask: Task<Void, Never>?
    private var cancellables = Set<AnyCancellable>()
    private var rootFeedReloadPendingAfterCover = false
    private var started = false
    private var hideControlsTask: Task<Void, Never>?
    private var progressAutoHideTask: Task<Void, Never>?
    private var progressAutoHideSuspended = false
    private var toastTask: Task<Void, Never>?
    private var danmakuWindowTask: Task<Void, Never>?
    private var watchReportTasks: [UUID: Task<Void, Never>] = [:]
    private var danmakuLoadGeneration = 0
    private var danmakuLoadingItemID: String?
    @Published private(set) var presentationCoverDepth = 0
    private var recommendationSequence: FeedSequencer?
    private var recommendationRequestGeneration = 0
    private var followingSequence: FeedSequencer?
    private var feedPlaybackCheckpoints = FeedPlaybackCheckpointStore()
    private var followCursor = "0"
    private var followHasMore = false
    private var followingPageLoading = false
    private var followRequestGeneration = 0
    private var followRecoveryItems: [FeedItem] = []
    private var followRecoveryCurrentID: String?
    private var followRecoveryScope = ""
    private var playbackRetryTask: Task<Void, Never>?
    private var liveRoomsLoaded = false
    private var fixturePlaybackStatusInjected = false
    private var preserveSequenceOnNextRecommendationSelection = false
    private var authorPlaybackSnapshot: AuthorPlaybackSnapshot?
    private var authorPlaybackSourceItem: FeedItem?
    private var authorPlaybackCursor = "0"
    private var authorPlaybackHasMore = false
    private var authorPlaybackPendingAdvance = false
    private var authorPlaybackGeneration = 0
    private var authorPlaybackTask: Task<Void, Never>?
    private var followAuthorPlaybackGeneration = 0
    private var followAuthorPlaybackInitialTask: Task<Void, Never>?
    private var queuePlaybackSnapshot: QueuePlaybackSnapshot?
    private var queuePlaybackTask: Task<Void, Never>?
    private var queuePlaybackPendingAdvance = false
    private var queuePlaybackGeneration = 0
    private var liveUpgradeTask: Task<Void, Never>?
    private var liveChatTask: Task<Void, Never>?
    private var liveChatRoomID: String?
    private var hotSearchLoaded = false
    private var searchRequestGeneration = 0
    private var searchRequestScope = "guest"
    private var loadedSearchScopes: Set<DouyinSearchScope> = []
    private var commentEmojisLoaded = false
    private var loadedDanmakuItemID: String?
    private var commentsItemID: String?
    private var commentCursor = 0
    private var commentRequestGeneration = 0
    private var commentMemory: [String: CommentMemoryEntry] = [:]
    private var commentMemoryOrder: [String] = []
    private var libraryCursors: [DouyinLibraryKind: String] = [:]
    private var libraryHasMore: [DouyinLibraryKind: Bool] = [:]
    @Published private(set) var cacheScope = "guest"
    private var accountIdentityScope: String?
    @Published private(set) var accountScopeChangeInvalidatesPresentation =
        false
    private var accountProfileLoading = false
    private var followedLiveLoaded = false
    private var sessionWarmupTask: Task<Void, Never>?
    private var feedPresentationActive = true

    private struct AuthorPlaybackSnapshot {
        let sequence: FeedSequencer
        let selectedChannel: FeedChannel
        let currentTime: Double
        let wasPlaying: Bool
        let scope: String
    }

    private struct QueuePlaybackSnapshot {
        let sequence: FeedSequencer
        let selectedChannel: FeedChannel
        let currentTime: Double
        let wasPlaying: Bool
        let scope: String
    }

    private struct CommentMemoryEntry {
        let items: [CommentItem]
        let cursor: Int
        let hasMore: Bool
    }

    init(
        usesFixture: Bool? = nil,
        recommendationSeenHistory: RecommendationSeenHistory? = nil,
        startupCache: FeedStartupCache? = nil,
        progressAutoHideDelay: Duration = .seconds(5),
        sharedClient: DouyinClient? = nil,
        sharedLogin: DouyinLoginCoordinator? = nil,
        lifecycle: FeedViewModelLifecycle = .root
    ) {
        let environment = ProcessInfo.processInfo.environment
        let resolvedUsesFixture = usesFixture
            ?? (environment["DOUTV_UI_FIXTURE"] == "1")
        self.usesFixture = resolvedUsesFixture
        self.lifecycle = lifecycle
        self.recommendationSeenHistory =
            recommendationSeenHistory ?? RecommendationSeenHistory()
        self.startupCache = startupCache ?? FeedStartupCache()
        self.progressAutoHideDelay = environment[
            "DOUTV_UI_PROGRESS_AUTO_HIDE_MS"
        ]
        .flatMap(Int.init)
        .map(Duration.milliseconds)
        ?? progressAutoHideDelay
        let client: DouyinClient
        if let sharedClient {
            client = sharedClient
        } else if self.usesFixture {
            client = DouyinClient(
                sessionCookies: DouyinCookieStore.volatile(),
                cookieStorage: nil,
                usesIsolatedSession: true
            )
            if environment["DOUTV_UI_AUTHENTICATED"] == "1" {
                client.sessionCookies.set("sessionid", "doutv-ui-fixture")
                client.sessionCookies.set("uid_tt", "doutv-ui-account")
            }
            client.refreshAuthState()
        } else {
            client = DouyinClient()
        }
        self.client = client
        let initialCacheScope = client.accountScope
        self.cacheScope = initialCacheScope
        self.accountIdentityScope =
            client.sessionCookies.accountIdentityScope
        let legacyHistoryScope =
            client.sessionCookies.legacyAccountCacheScope
        self.recommendationSeenHistory.activate(
            scope: initialCacheScope,
            migratingScopes: legacyHistoryScope == initialCacheScope
                ? []
                : [legacyHistoryScope]
        )
        self.playback = PlaybackController()
        self.login = sharedLogin ?? DouyinLoginCoordinator(
            client: client,
            usesFixture: resolvedUsesFixture
        )
        let defaults = UserDefaults.standard
        let startsMuted = defaults.bool(forKey: "doutv.starts_muted")
        self.startsMuted = startsMuted
        self.isMuted = defaults.bool(forKey: "doutv.muted")
            || startsMuted
        let autoNextMigrationKey = "doutv.auto_next.default_on_v1"
        if defaults.object(forKey: autoNextMigrationKey) == nil {
            defaults.set(true, forKey: "doutv.auto_next")
            defaults.set(true, forKey: autoNextMigrationKey)
        }
        self.autoNext = defaults.object(forKey: "doutv.auto_next")
            as? Bool ?? true
        let savedRate = defaults.float(forKey: "doutv.playback_rate")
        self.playbackRate = savedRate > 0 ? savedRate : 1
        self.videoQuality = defaults.string(
            forKey: "doutv.video_quality"
        ).flatMap(FeedVideoQuality.init(rawValue:)) ?? .auto
        self.ambientEnabled = defaults.object(
            forKey: "doutv.ambient_enabled"
        ) as? Bool ?? true
        self.danmakuEnabled = defaults.object(
            forKey: "doutv.danmaku_enabled"
        ) as? Bool ?? true
        self.danmakuDensity = defaults.string(
            forKey: "doutv.danmaku_density"
        ).flatMap(FeedDanmakuDensity.init(rawValue:)) ?? .standard
        self.danmakuFontSize = defaults.string(
            forKey: "doutv.danmaku_font_size"
        ).flatMap(FeedDanmakuFontSize.init(rawValue:)) ?? .standard
        self.danmakuWeight = defaults.string(
            forKey: "doutv.danmaku_weight"
        ).flatMap(FeedDanmakuWeight.init(rawValue:)) ?? .semibold
        self.danmakuTopMargin = defaults.string(
            forKey: "doutv.danmaku_top_margin"
        ).flatMap(FeedDanmakuTopMargin.init(rawValue:)) ?? .standard
        self.liveQualityKey = resolvedUsesFixture
            ? nil
            : defaults.string(
                forKey: "doutv.live_quality_key"
            ).flatMap { $0.isEmpty ? nil : $0 }
        self.blockedKeywords = defaults.stringArray(
            forKey: "doutv.blocked_keywords"
        ) ?? []
        self.showsAds = defaults.object(
            forKey: "doutv.shows_ads"
        ) as? Bool ?? true
        self.cacheBytes = Int64(URLCache.shared.currentDiskUsage)
        self.isLoggedIn = client.isLoggedIn
        self.searchHistory = defaults.stringArray(forKey: "doutv.search_history") ?? []
        playback.setMuted(isMuted)
        playback.$isPlaying
            .removeDuplicates()
            .receive(on: RunLoop.main)
            .sink { [weak self] isPlaying in
                guard
                    let self,
                    self.playerState.progressVisible
                else {
                    return
                }
                if isPlaying {
                    self.scheduleProgressAutoHide()
                } else {
                    self.progressAutoHideTask?.cancel()
                    self.progressAutoHideTask = nil
                }
            }
            .store(in: &cancellables)
        client.$isLoggedIn
            .removeDuplicates()
            .receive(on: RunLoop.main)
            .sink { [weak self] value in
                guard let self else { return }
                let nextScope = self.client.accountScope
                if nextScope != self.cacheScope {
                    self.applyAccountScopeChange(
                        nextScope,
                        isLoggedIn: value
                    )
                }
                self.isLoggedIn = value
                if self.lifecycle == .root, value {
                    self.scheduleMessagePrewarm(
                        delay: .milliseconds(600)
                    )
                }
                if self.lifecycle == .root, value {
                    self.restoreLibraryCache()
                    self.restoreAccountProfileCache()
                    Task { [weak self] in
                        await self?.loadAccountProfile()
                    }
                } else if !value {
                    self.clearProfileLibraryState()
                    self.accountProfile = nil
                    if self.lifecycle == .root,
                       self.selectedChannel == .following {
                        self.channelMessage = "关注流需要先登录抖音"
                        self.hidePlayerProgress()
                    }
                }
            }
            .store(in: &cancellables)
        client.$accountScope
            .removeDuplicates()
            .receive(on: RunLoop.main)
            .sink { [weak self] nextScope in
                guard
                    let self,
                    nextScope != self.cacheScope
                else {
                    return
                }
                self.applyAccountScopeChange(
                    nextScope,
                    isLoggedIn: self.client.isLoggedIn
                )
            }
            .store(in: &cancellables)
        playback.onEnded = { [weak self] in
            guard let self else { return }
            switch ShortCompletionPolicy.action(autoAdvanceEnabled: self.autoNext) {
            case .replayCurrent:
                self.playback.replay()
            case .advanceToNext:
                self.advance(.next)
            }
        }
        if lifecycle == .root, isLoggedIn {
            restoreLibraryCache()
            restoreAccountProfileCache()
        }
        if lifecycle == .root, !resolvedUsesFixture {
            sessionWarmupTask = Task { [weak client] in
                guard let client else { return }
                try? await client.prepare()
            }
        }
    }

    private func applyAccountScopeChange(
        _ nextScope: String,
        isLoggedIn: Bool
    ) {
        let previousScope = cacheScope
        let channelAtScopeChange = selectedChannel
        let previousIdentity = accountIdentityScope
        let nextIdentity = client.sessionCookies.accountIdentityScope
        let invalidatesPresentation =
            previousIdentity != nil
                && (
                    nextIdentity == nil
                        || nextIdentity != previousIdentity
                )
        accountIdentityScope = nextIdentity
        accountScopeChangeInvalidatesPresentation = invalidatesPresentation
        cacheScope = nextScope
        recommendationSequence = nil
        recommendationRequestGeneration &+= 1
        invalidateSearchForAccountChange()
        activateRecommendationSeenHistory()
        cancelUpcomingMediaPrefetch()
        cancelAccountScopedPlaybackPreloads()
        discardAccountScopedMessageCaches(scope: previousScope)
        if invalidatesPresentation {
            pausePlaybackForAccountScopeChange()
        } else {
            authorPlaybackUIState.authorPanelCache?
                .rebindAccountScope(nextScope)
        }
        accountProfileLoading = false

        if invalidatesPresentation, livePlaybackContext != nil {
            endLivePlayback()
        }
        if invalidatesPresentation,
           lifecycle == .detachedAuthorPlayback
            || authorPlaybackContext != nil
            || queuePlaybackContext != nil
            || detachedAuthorPlaybackSession != nil {
            invalidatePlaybackPresentationForAccountChange()
        }

        guard lifecycle == .root else { return }
        clearProfileLibraryState(removeCache: false)
        accountProfile = nil
        followedLiveRooms = []
        followedLiveLoaded = false
        if invalidatesPresentation {
            resetFollowingFeedState()
        }
        removeLibraryCache(scope: previousScope)
        removeAccountProfileCache(scope: previousScope)
        if isLoggedIn {
            restoreLibraryCache()
            restoreAccountProfileCache()
            scheduleMessagePrewarm(delay: .milliseconds(600))
            Task { [weak self] in
                await self?.loadAccountProfile()
            }
        }

        guard invalidatesPresentation else {
            return
        }

        let ownsRootFeedSurface =
            authorPlaybackContext == nil
            && queuePlaybackContext == nil
            && livePlaybackContext == nil
        guard ownsRootFeedSurface else { return }
        sequence = FeedSequencer()
        initialLoadFinished = false
        if detachedAuthorPlaybackSession != nil
            || presentationCoverDepth > 0 {
            rootFeedReloadPendingAfterCover = true
            return
        }
        guard feedPresentationActive else { return }

        if channelAtScopeChange == .following {
            if isLoggedIn {
                channelMessage = nil
                Task { [weak self] in
                    guard let self else { return }
                    while self.followingPageLoading {
                        do {
                            try await Task.sleep(
                                for: .milliseconds(50)
                            )
                        } catch {
                            return
                        }
                    }
                    guard
                        self.cacheScope == nextScope,
                        self.selectedChannel == .following,
                        self.client.isLoggedIn
                    else {
                        return
                    }
                    _ = await self.loadFollowing(reset: true)
                }
            } else {
                channelMessage = "关注流需要先登录抖音"
            }
        } else if channelAtScopeChange == .recommended {
            Task { [weak self] in
                guard let self else { return }
                while self.refreshing || self.loading {
                    do {
                        try await Task.sleep(
                            for: .milliseconds(50)
                        )
                    } catch {
                        return
                    }
                }
                guard
                    self.cacheScope == nextScope,
                    self.selectedChannel == .recommended
                else {
                    return
                }
                await self.refresh()
            }
        }
    }

    var current: FeedItem? { sequence.current }
    var currentIndex: Int? { sequence.currentIndex }
    var currentAccountCacheScope: String { cacheScope }
    var currentPreloadOwner: String { currentPlaybackPreloadOwner }
    var isPresentationCovered: Bool { presentationCoverDepth > 0 }
    var isRootFeedPresentationOwner: Bool {
        authorPlaybackContext == nil
            && queuePlaybackContext == nil
            && livePlaybackContext == nil
            && detachedAuthorPlaybackSession == nil
    }
    var progressVisible: Bool { playerState.progressVisible }
    var controlsVisible: Bool { playerState.controlsVisible }
    var activeRouteID: String? {
        routeFocusStack.activeNode?.routeID
    }

    var isFollowPageAuthorPlayback: Bool {
        guard let context = authorPlaybackContext else { return false }
        return context.ownsModelRoute == false
            && context.launchContext != nil
    }

    var activeRouteToken: TVRouteFocusToken? {
        routeFocusStack.activeToken
    }

    @discardableResult
    func resetFocusRoute(
        to routeID: String,
        focusScopeID: String,
        initialFocusControlID: String? = nil
    ) -> TVRouteFocusToken {
        routeFocusStack.reset(
            to: routeID,
            focusScopeID: focusScopeID,
            lastFocusedControlID: initialFocusControlID
        )
    }

    @discardableResult
    func pushFocusRoute(
        routeID: String,
        focusScopeID: String,
        initialFocusControlID: String? = nil
    ) -> TVRouteFocusToken {
        routeFocusStack.push(
            routeID: routeID,
            focusScopeID: focusScopeID,
            initialFocusControlID: initialFocusControlID
        )
    }

    @discardableResult
    func updateActiveRouteFocus(
        for token: TVRouteFocusToken,
        controlID: String?
    ) -> Bool {
        routeFocusStack.updateFocus(for: token, controlID: controlID)
    }

    @discardableResult
    func popFocusRoute(_ token: TVRouteFocusToken) -> TVRouteFocusPopResult? {
        routeFocusStack.pop(matching: token)
    }

    func isFocusRouteActive(_ token: TVRouteFocusToken) -> Bool {
        routeFocusStack.isActive(token)
    }

    func isFocusRouteInstanceActive(_ instanceID: UUID) -> Bool {
        routeFocusStack.activeNode?.instanceID == instanceID
    }

    func activeRouteToken(for instanceID: UUID) -> TVRouteFocusToken? {
        guard routeFocusStack.activeNode?.instanceID == instanceID else {
            return nil
        }
        return routeFocusStack.activeNode?.token
    }

    func activeRouteLastFocusedControlID(
        for instanceID: UUID
    ) -> String? {
        guard routeFocusStack.activeNode?.instanceID == instanceID else {
            return nil
        }
        return routeFocusStack.activeNode?.lastFocusedControlID
    }

    var authorPlaybackPanelSeed: AuthorPlaybackPanelSeed? {
        guard authorPlaybackContext?.isAuthorScoped == true else { return nil }
        return AuthorPlaybackPanelSeed(
            items: sequence.items,
            cursor: authorPlaybackCursor,
            hasMore: authorPlaybackHasMore
        )
    }

    func authorPanelSeed(for item: FeedItem) -> AuthorPlaybackPanelSeed? {
        var seeded = sequence.items.filter {
            Self.item($0, belongsTo: item.author)
        }
        if let current,
           Self.item(current, belongsTo: item.author),
           !seeded.contains(where: { $0.id == current.id }) {
            seeded.insert(current, at: 0)
        }
        guard !seeded.isEmpty else { return nil }
        if authorPlaybackContext?.isAuthorScoped == true {
            return AuthorPlaybackPanelSeed(
                items: seeded,
                cursor: authorPlaybackCursor,
                hasMore: authorPlaybackHasMore
            )
        }
        return AuthorPlaybackPanelSeed(
            items: seeded,
            cursor: "0",
            hasMore: false
        )
    }
    var isPlaying: Bool { playback.isPlaying }
    var isFeedContentVisible: Bool {
        guard current != nil else { return false }
        guard selectedChannel == .following else { return true }
        return !channelLoading && channelMessage == nil
    }
    var isWaitingForInitialFeed: Bool {
        current == nil && (!initialLoadFinished || loading)
    }
    var shouldRenderDanmakuOverlay: Bool {
        danmakuEnabled
            && (selectedChannel == .recommended
                || selectedChannel == .following)
            && current?.playbackURL != nil
            && playback.playbackError == nil
    }
    var requiresFollowingLogin: Bool {
        selectedChannel == .following
            && channelMessage != nil
            && !client.isLoggedIn
    }
    var currentLiveIndex: Int? {
        guard let currentLiveRoom else { return nil }
        return liveRooms.firstIndex(of: currentLiveRoom)
    }
    var progress: Double {
        guard playback.duration > 0 else { return 0 }
        return min(max(playback.currentTime / playback.duration, 0), 1)
    }

    var playbackRecoveryDebugValue: String {
        let itemID = current?.id
        let checkpoint = itemID.flatMap {
            feedPlaybackCheckpoints.checkpoint(
                for: selectedChannel,
                itemID: $0
            )
        }
        return [
            "item:\(itemID ?? "none")",
            "loaded:\(playback.currentVideoItemID ?? "none")",
            "time:\(String(format: "%.2f", playback.currentTime))",
            "display:\(String(format: "%.2f", playback.displayTime))",
            "checkpoint:\(checkpoint.map { String(format: "%.2f", $0.time) } ?? "none")",
            "checkpointPlay:\(checkpoint.map(\.wasPlaying).map(String.init) ?? "none")",
            "playing:\(playback.isPlaying)",
            "active:\(feedPresentationActive)"
        ].joined(separator: ",")
    }

    func start() async {
        guard !started else { return }
        started = true
        if usesFixture {
            if let rawDelay = ProcessInfo.processInfo.environment[
                "DOUTV_UI_STARTUP_DELAY_MS"
            ], let delay = Int(rawDelay), delay > 0 {
                try? await Task.sleep(
                    for: .milliseconds(delay)
                )
            }
            applyInitialItems(TVDemoData.items)
            comments = Self.fixtureComments
            initialLoadFinished = true
            hidePlayerProgress()
            if client.isLoggedIn {
                await loadAccountProfile()
            }
            return
        }

        if client.isLoggedIn {
            restoreStartupSnapshotIfAvailable()
            async let feed: Void = loadRemoteFeed(isRefresh: false)
            async let profile: Void = loadAccountProfile()
            _ = await (feed, profile)
        } else {
            restoreStartupSnapshotIfAvailable()
            await loadRemoteFeed(isRefresh: false)
        }
        scheduleLiveMetadataPrewarm()
        scheduleMessagePrewarm()
    }

    func retry() async {
        guard !usesFixture else {
            await start()
            return
        }
        errorMessage = nil
        await client.reload()
        await loadRemoteFeed(isRefresh: false)
    }

    func refresh() async {
        if queuePlaybackContext != nil {
            await refreshQueuePlaybackPage()
            return
        }
        if authorPlaybackContext != nil {
            await refreshAuthorPlaybackPage()
            return
        }
        guard livePlaybackContext == nil else { return }
        guard !refreshing else { return }
        refreshing = true
        defer { refreshing = false }
        selectedChannel = .recommended
        channelMessage = nil
        if usesFixture {
            try? await Task.sleep(for: .milliseconds(1_600))
            applyInitialItems(TVDemoData.items)
            showToast("推荐已刷新")
            return
        }
        while loading, !Task.isCancelled {
            try? await Task.sleep(for: .milliseconds(50))
        }
        guard !Task.isCancelled else { return }
        await loadRemoteFeed(isRefresh: true)
    }

    func refreshCurrentPlaybackPage() async {
        if queuePlaybackContext != nil {
            await refreshQueuePlaybackPage()
            return
        }
        if authorPlaybackContext != nil {
            await refreshAuthorPlaybackPage()
            return
        }
        guard selectedChannel == .following else {
            await refresh()
            return
        }
        guard !refreshing else { return }
        let refreshGeneration = followRequestGeneration
        refreshing = true
        defer { refreshing = false }
        while followingPageLoading {
            do {
                try await Task.sleep(for: .milliseconds(50))
            } catch {
                return
            }
            guard
                selectedChannel == .following,
                refreshGeneration == followRequestGeneration
            else {
                return
            }
        }
        if await loadFollowing(reset: true) {
            showToast("关注流已刷新")
        }
    }

    func reloadAfterLoginIfNeeded() async {
        client.refreshAuthState()
        guard client.isLoggedIn else { return }
        await client.reload()
        async let feed: Void = reloadFeedAfterLogin()
        async let profile: Void = loadAccountProfile()
        _ = await (feed, profile)
    }

    func logout() {
        let previousScope = cacheScope
        feedPlaybackCheckpoints.removeAll()
        login.logout()
        accountScopeChangeInvalidatesPresentation = true
        accountIdentityScope = nil
        discardAccountScopedMessageCaches(scope: previousScope)
        pausePlaybackForAccountScopeChange()
        accountProfileLoading = false
        if livePlaybackContext != nil {
            endLivePlayback()
        }
        if lifecycle == .detachedAuthorPlayback
            || authorPlaybackContext != nil
            || queuePlaybackContext != nil
            || detachedAuthorPlaybackSession != nil {
            invalidatePlaybackPresentationForAccountChange()
        }
        clearProfileLibraryState(removeCache: false)
        followedLiveRooms = []
        followedLiveLoaded = false
        accountProfile = nil
        removeLibraryCache(scope: previousScope)
        removeAccountProfileCache(scope: previousScope)
        recommendationSequence = nil
        recommendationRequestGeneration &+= 1
        resetFollowingFeedState()
        sequence = FeedSequencer()
        initialLoadFinished = false
        playback.cancelPreloading()
        cancelUpcomingMediaPrefetch()
        cacheScope = client.accountScope
        invalidateSearchForAccountChange()
        activateRecommendationSeenHistory()
        showToast("已退出抖音")
        Task {
            await client.reload()
            if feedPresentationActive {
                await refresh()
            }
        }
    }

    private func invalidatePlaybackPresentationForAccountChange() {
        feedPlaybackCheckpoints.removeAll()
        detachedAuthorPlaybackSession?
            .invalidatePlaybackPresentationForAccountChange()
        pausePlaybackForAccountScopeChange()
        initialLoadFinished = true
        channelMessage = "账号已切换，请返回来源页面"
        sequence = FeedSequencer()
        accountProfile = nil
        authorPlaybackInitialLoading = false
        authorPlaybackLoadingMore = false
        authorPlaybackUIState.reset()
    }

    private func pausePlaybackForAccountScopeChange() {
        playback.pause()
        playback.cancelPreloading()
        playerState.playingDidChange(false)
        hidePlayerProgress()
    }

    private func discardAccountScopedMessageCaches(scope: String) {
        TVMessagePrewarm.shared.invalidate(scope: scope)
        TVMessagesMemory.shared.removeAll(scope: scope)
        let commentPrefix = "\(scope)|"
        commentMemory = commentMemory.filter {
            !$0.key.hasPrefix(commentPrefix)
        }
        commentMemoryOrder.removeAll {
            $0.hasPrefix(commentPrefix)
        }
        comments = []
        commentsItemID = nil
        commentCursor = 0
        commentHasMore = false
        commentLoadError = nil
        translatedComments.removeAll()
        translationErrors.removeAll()
        commentActionLoading.removeAll()
        commentActionErrors.removeAll()
        commentLikeOverrides.removeAll()
        stopLiveChat()
    }

    private func invalidateSearchForAccountChange() {
        searchRequestGeneration &+= 1
        searchRequestScope = cacheScope
        searchLoading = false
        searchResults = []
        generalSearchUsers = []
        searchVideoResults = []
        searchUsers = []
        searchLiveRooms = []
        searchSuggestions = []
        searchSuggestionsLoading = false
        searchCursor = "0"
        searchVideoCursor = "0"
        searchUsersCursor = "0"
        searchLiveCursor = "0"
        searchHasMore = false
        searchVideoHasMore = false
        searchUsersHasMore = false
        searchLiveHasMore = false
        loadedSearchScopes.removeAll()
        searchError = nil
    }

    func selectChannel(_ channel: FeedChannel) {
        let previous = selectedChannel
        let channelChanged = channel != previous
        if channelChanged, previous != .live, feedPresentationActive {
            captureFeedPlaybackCheckpoint(for: previous)
        }
        if channel != .live {
            TVLiveWarmController.shared.release(reason: "leave-live")
        }
        if channelChanged {
            recommendationRequestGeneration &+= 1
        }
        if channelChanged, previous == .recommended {
            recommendationSequence = sequence
        }
        if channelChanged, previous == .following {
            followingSequence = sequence
        }
        if previous == .following, channel != .following {
            followRequestGeneration &+= 1
            followingPageLoading = false
            channelLoading = false
        }
        guard channelChanged else {
            if channel == .recommended,
               preserveSequenceOnNextRecommendationSelection {
                preserveSequenceOnNextRecommendationSelection = false
                return
            }
            if channel != .live,
               let item = current,
               feedPlaybackCheckpoints.checkpoint(
                    for: channel,
                    itemID: item.id
               ) != nil {
                activateFeedPlayback(item, channel: channel)
            } else if channel != .live {
                resumeIfNeeded()
            }
            return
        }
        selectedChannel = channel
        switch channel {
        case .recommended:
            channelMessage = nil
            currentLiveRoom = nil
            if let recommendationSequence {
                sequence = recommendationSequence
                if let item = sequence.current {
                    activateFeedPlayback(item, channel: .recommended)
                }
            } else if let item = current {
                activateFeedPlayback(item, channel: .recommended)
            } else {
                Task { await refresh() }
            }
        case .following:
            currentLiveRoom = nil
            pauseForChannelTransition()
            if client.isLoggedIn {
                channelMessage = nil
                if let followingSequence,
                   followingSequence.current != nil {
                    sequence = followingSequence
                    if let item = sequence.current {
                        activateFeedPlayback(item, channel: .following)
                    }
                    requestFollowingPageIfNeeded()
                } else {
                    Task { await loadFollowing(reset: true) }
                }
            } else {
                channelMessage = "关注流需要先登录抖音"
                hidePlayerProgress()
            }
        case .live:
            channelMessage = nil
            playback.pause()
            playback.cancelPreloading()
            cancelUpcomingMediaPrefetch()
            playerState.playingDidChange(false)
            clearLoadedDanmaku()
        }
    }

    func dismissChannelMessage() {
        channelMessage = nil
        selectedChannel = .recommended
        hidePlayerProgress()
    }

    func retryFollowing() async {
        guard selectedChannel == .following, client.isLoggedIn else { return }
        await loadFollowing(reset: true)
    }

    private func requestFollowingPageIfNeeded() {
        guard
            selectedChannel == .following,
            followHasMore,
            sequence.needsMore(
                threshold: FollowingFeedPolicy.prefetchThreshold
            )
        else {
            return
        }
        Task { [weak self] in
            _ = await self?.loadFollowing(reset: false)
        }
    }

    func advance(_ direction: FeedDirection) {
        if queuePlaybackContext != nil {
            advanceQueuePlayback(direction)
            return
        }
        if authorPlaybackContext != nil {
            advanceAuthorPlayback(direction)
            return
        }
        let previousItem = current
        let previousItemCompleted = currentPlaybackCompleted(previousItem)
        var next = sequence
        guard let item = next.move(direction) else { return }
        if item.id == current?.id {
            return
        }
        sequence = next
        loadPlayback(
            item,
            revealingControls: false,
            reusePreparedItem: true,
            restartPreparedItem: direction == .previous,
            previousItem: previousItem,
            previousItemCompleted: previousItemCompleted
        )
        persistLikeState()
        Task {
            if selectedChannel == .following {
                if sequence.needsMore(
                    threshold: FollowingFeedPolicy.prefetchThreshold
                ) {
                    await loadFollowing(reset: false)
                }
            } else if sequence.needsMore(
                threshold: RecommendationFeedPolicy.targetQueueAhead
            ) {
                await loadMore()
            }
        }
    }

    private func advanceAuthorPlayback(_ direction: FeedDirection) {
        let previousItem = current
        let previousItemCompleted = currentPlaybackCompleted(previousItem)
        var next = sequence
        guard let item = next.move(direction) else {
            if direction == .next, authorPlaybackHasMore {
                requestMoreAuthorWorks(autoAdvance: true)
            }
            return
        }
        guard item.id != current?.id else { return }
        sequence = next
        loadPlayback(
            item,
            revealingControls: false,
            reusePreparedItem: true,
            restartPreparedItem: direction == .previous,
            previousItem: previousItem,
            previousItemCompleted: previousItemCompleted
        )
        persistLikeState()
        if authorPlaybackHasMore, sequence.needsMore {
            requestMoreAuthorWorks(autoAdvance: false)
        }
    }

    private func requestMoreAuthorWorks(autoAdvance: Bool) {
        guard
            authorPlaybackContext?.isAuthorScoped == true,
            let sourceItem = authorPlaybackSourceItem,
            authorPlaybackHasMore
        else {
            return
        }
        if authorPlaybackLoadingMore {
            authorPlaybackPendingAdvance =
                authorPlaybackPendingAdvance || autoAdvance
            return
        }

        let requestedCursor = authorPlaybackCursor
        let requestedBoundaryID = current?.id
        let generation = authorPlaybackGeneration
        let requestedScope = cacheScope
        authorPlaybackLoadingMore = true
        authorPlaybackTask = Task { [weak self] in
            guard let self else { return }
            do {
                let fill = try await self.filledAuthorWorksPager(
                    for: sourceItem,
                    cursor: requestedCursor
                )
                guard
                    !Task.isCancelled,
                    generation == self.authorPlaybackGeneration,
                    self.authorPlaybackContext?.isAuthorScoped == true,
                    requestedScope == self.cacheScope
                else {
                    return
                }
                let scopedItems = fill.pager.items
                var next = self.sequence
                let freshCount = next.append(scopedItems)
                self.sequence = next
                self.liked.formUnion(
                    scopedItems
                        .filter { ($0.userDigged ?? 0) == 1 }
                        .map(\.id)
                )
                self.collected.formUnion(
                    scopedItems
                        .filter { ($0.isCollect ?? 0) == 1 }
                        .map(\.id)
                )

                self.authorPlaybackHasMore = fill.pager.hasMore
                self.authorPlaybackCursor = fill.pager.cursor
                if freshCount > 0 {
                    self.playback.updateUpcoming(
                        self.upcomingPlaybackSources()
                    )
                    self.prefetchUpcomingMedia()
                }

                let shouldAdvance =
                    freshCount > 0
                    && (autoAdvance || self.authorPlaybackPendingAdvance)
                    && self.current?.id == requestedBoundaryID
                self.authorPlaybackPendingAdvance = false
                if shouldAdvance {
                    self.advanceAuthorPlayback(.next)
                } else if fill.budgetExhausted {
                    self.showToast(
                        "连续 \(fill.pagesFetched) 页未找到可播放作品，可再次继续加载"
                    )
                }
            } catch {
                guard
                    !Task.isCancelled,
                    generation == self.authorPlaybackGeneration,
                    self.authorPlaybackContext != nil,
                    requestedScope == self.cacheScope
                else {
                    return
                }
                self.authorPlaybackPendingAdvance = false
                self.showToast("继续加载该作者作品失败")
            }
            if generation == self.authorPlaybackGeneration {
                self.authorPlaybackLoadingMore = false
                self.authorPlaybackTask = nil
            }
        }
    }

    private func refreshAuthorPlaybackPage() async {
        guard
            !refreshing,
            let sourceItem = authorPlaybackSourceItem,
            authorPlaybackContext?.isAuthorScoped == true
        else {
            return
        }
        refreshing = true
        defer { refreshing = false }
        authorPlaybackTask?.cancel()
        authorPlaybackTask = nil
        authorPlaybackPendingAdvance = false
        authorPlaybackLoadingMore = false
        let generation = authorPlaybackGeneration
        let requestedScope = cacheScope

        do {
            let fill = try await filledAuthorWorksPager(
                for: sourceItem,
                cursor: "0"
            )
            guard
                generation == authorPlaybackGeneration,
                authorPlaybackContext?.isAuthorScoped == true,
                requestedScope == cacheScope
            else {
                return
            }
            let scopedItems = fill.pager.items
            var next = sequence
            let freshCount = next.append(scopedItems)
            sequence = next
            liked.formUnion(
                scopedItems
                    .filter { ($0.userDigged ?? 0) == 1 }
                    .map(\.id)
            )
            collected.formUnion(
                scopedItems
                    .filter { ($0.isCollect ?? 0) == 1 }
                    .map(\.id)
            )
            authorPlaybackCursor = fill.pager.cursor
            authorPlaybackHasMore = fill.pager.hasMore
            if freshCount > 0 {
                playback.updateUpcoming(upcomingPlaybackSources())
                prefetchUpcomingMedia()
            } else if fill.budgetExhausted {
                showToast(
                    "连续 \(fill.pagesFetched) 页未找到可播放作品，可再次刷新"
                )
            }
            showToast("该作者作品已刷新")
        } catch {
            guard
                !Task.isCancelled,
                generation == authorPlaybackGeneration,
                requestedScope == cacheScope
            else {
                return
            }
            showToast("作者作品刷新失败")
        }
    }

    func select(id: String) {
        let previousItem = current
        let previousItemCompleted = currentPlaybackCompleted(previousItem)
        var next = sequence
        guard next.select(id: id), let item = next.current else { return }
        sequence = next
        loadPlayback(
            item,
            previousItem: previousItem,
            previousItemCompleted: previousItemCompleted
        )
        hidePlayerProgress()
    }

    func fetchAuthorWorks(
        for item: FeedItem,
        cursor: String = "0"
    ) async throws -> FeedPage {
        if usesFixture {
            let environment = ProcessInfo.processInfo.environment
            if let rawDelay = environment[
                "DOUTV_UI_AUTHOR_WORKS_DELAY_MS"
            ], let delay = Int(rawDelay), delay > 0 {
                try? await Task.sleep(for: .milliseconds(delay))
            }
            if environment["DOUTV_UI_AUTHOR_WORKS_ERROR"] == "1" {
                throw DouyinClientError.network("测试作者作品暂时不可用")
            }
            if environment["DOUTV_UI_EMPTY_AUTHOR_WORKS"] == "1" {
                return FeedPage(
                    status: 200,
                    items: [],
                    hasMore: false,
                    cursor: "0"
                )
            }
            return FeedPage(
                status: 200,
                items: Self.fixtureAuthorWorks(startingWith: item),
                hasMore: false
            )
        }
        let secUid = item.author.secUid?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let uid = item.author.uid?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let authorIdentifier = !secUid.isEmpty ? secUid : uid
        guard !authorIdentifier.isEmpty else {
            throw DouyinClientError.actionDenied("没有找到该作者的作品信息")
        }
        return try await client.fetchAuthorPosts(
            secUid: authorIdentifier,
            cursor: cursor
        )
    }

    private func filledAuthorWorksPager(
        for sourceItem: FeedItem,
        cursor: String
    ) async throws -> AuthorWorksFillResult {
        var pager = AuthorWorksPager(cursor: cursor)
        var requestedCursor = cursor
        var pagesFetched = 0
        var lastNextCursor = cursor
        var lastPageHasMore = false

        while true {
            let page = try await fetchAuthorWorks(
                for: sourceItem,
                cursor: requestedCursor
            )
            pagesFetched += 1
            let scopedPage = FeedPage(
                status: page.status,
                items: page.items.filter {
                    Self.item($0, belongsTo: sourceItem.author)
                },
                hasMore: page.hasMore,
                message: page.message,
                cursor: page.cursor
            )
            let accepted = pager.accept(scopedPage)
            let nextCursor = scopedPage.cursor ?? requestedCursor
            lastNextCursor = nextCursor
            lastPageHasMore = scopedPage.hasMore
            guard PlayablePageFillPolicy.shouldContinue(
                pagesFetched: pagesFetched,
                freshPlayableCount: accepted,
                pageHasMore: scopedPage.hasMore,
                requestedCursor: requestedCursor,
                nextCursor: nextCursor
            ) else {
                break
            }
            requestedCursor = nextCursor
        }

        return AuthorWorksFillResult(
            pager: pager,
            pagesFetched: pagesFetched,
            budgetExhausted: PlayablePageFillPolicy
                .reachedBudgetWithoutPlayableContent(
                    pagesFetched: pagesFetched,
                    freshPlayableCount: pager.items.count,
                    pageHasMore: lastPageHasMore,
                    requestedCursor: requestedCursor,
                    nextCursor: lastNextCursor
                )
        )
    }

    func fetchRelatedVideos(for item: FeedItem) async throws -> FeedPage {
        if usesFixture {
            let items = TVDemoData.items
                .filter { $0.id != item.id }
                .prefix(4)
            return FeedPage(
                status: 200,
                items: Array(items),
                hasMore: false
            )
        }
        return try await client.fetchRelatedVideos(for: item)
    }

    func fetchNotices(
        group: DouyinNoticeGroup = .all,
        maxTime: Double = 0,
        markRead: Bool = false
    ) async throws -> DouyinNoticePage {
        if usesFixture {
            if ProcessInfo.processInfo.environment[
                "DOUTV_UI_NOTICES_ERROR"
            ] == "1" {
                throw DouyinClientError.network("测试消息暂时不可用")
            }
            let item = current ?? TVDemoData.items[0]
            let fixtures = [
                DouyinNoticeItem(
                    id: "notice-fixture-comment",
                    type: 31,
                    name: "晚风收藏家",
                    avatar: item.author.avatar,
                    action: "评论了你",
                    detail: "这个镜头在大屏上很好看",
                    cover: item.cover,
                    images: nil,
                    awemeID: item.id,
                    time: 1_765_000_000,
                    hasRead: false
                ),
                DouyinNoticeItem(
                    id: "notice-fixture-digg",
                    type: 41,
                    name: "海边散步",
                    avatar: nil,
                    action: "赞了你的作品",
                    detail: item.desc,
                    cover: item.cover,
                    images: nil,
                    awemeID: item.id,
                    time: 1_765_003_600,
                    hasRead: true
                )
            ]
            let visible = fixtures.filter { group.includes($0.type) }
            return DouyinNoticePage(
                status: 200,
                items: markRead
                    ? visible.map { $0.settingRead() }
                    : visible,
                maxTime: maxTime > 0 ? 0 : 1_765_003_600,
                hasMore: false,
                message: nil
            )
        }
        return try await client.fetchNotices(
            group: group,
            maxTime: maxTime,
            markRead: markRead
        )
    }

    func fetchNoticeVideo(_ notice: DouyinNoticeItem) async throws -> FeedItem {
        guard let awemeID = notice.awemeID, !awemeID.isEmpty else {
            throw DouyinClientError.actionDenied("这条消息没有关联作品")
        }
        if usesFixture, let item = TVDemoData.items.first(where: { $0.id == awemeID })
            ?? TVDemoData.items.first {
            return item
        }
        return try await client.fetchVideoDetail(id: awemeID)
    }

    func playSingleNoticeVideo(_ item: FeedItem) {
        guard item.isPlayable else { return }
        selectedChannel = .recommended
        currentLiveRoom = nil
        sequence = FeedSequencer(items: [item])
        preserveSequenceOnNextRecommendationSelection = true
        loadPlayback(item)
        hidePlayerProgress()
    }

    func fetchAuthorProfile(for item: FeedItem) async throws -> FeedUserProfile {
        if usesFixture {
            if ProcessInfo.processInfo.environment[
                "DOUTV_UI_AUTHOR_PROFILE_ERROR"
            ] == "1" {
                throw DouyinClientError.network("测试作者资料暂时不可用")
            }
            return FeedUserProfile(
                name: item.author.name,
                avatar: item.author.avatar,
                signature: "记录城市、海岸与日常光影。",
                secUid: item.author.secUid ?? "fixture-author",
                uid: item.author.uid ?? "fixture-author-uid",
                followers: 186_000,
                following: 128,
                likes: max(item.stats.digg, 1_280_000),
                works: 6,
                ip: "上海",
                cover: item.cover,
                followStatus: 0
            )
        }
        guard let secUid = item.author.secUid, !secUid.isEmpty else {
            throw DouyinClientError.actionDenied("没有找到该作者的资料")
        }
        do {
            let profile = try await client.fetchAuthorProfile(secUid: secUid)
            return profile.mergingFallback(item.author)
        } catch {
            guard item.author.hasExtendedProfile else { throw error }
            return item.author.profile()
        }
    }

    func fetchRelationUsers(
        _ kind: FeedRelationKind,
        for profile: FeedUserProfile,
        cursor: FeedRelationCursor = FeedRelationCursor()
    ) async throws -> FeedRelationPage {
        if usesFixture {
            if let rawDelay = ProcessInfo.processInfo.environment[
                "DOUTV_UI_RELATION_DELAY_MS"
            ], let delay = Int(rawDelay), delay > 0 {
                try? await Task.sleep(for: .milliseconds(delay))
            }
            let users: [FeedRelationUser] = ProcessInfo.processInfo
                .environment["DOUTV_UI_EMPTY_RELATIONS"] == "1"
                ? []
                : TVDemoData.items.enumerated().map { index, item in
                    FeedRelationUser(
                        uid: item.author.uid ?? "fixture-relation-\(index)",
                        secUid: item.author.secUid ?? "fixture-sec-\(index)",
                        name: item.author.name,
                        avatar: item.author.avatar,
                        signature: item.author.signature
                    )
                }
            return FeedRelationPage(
                status: 200,
                items: cursor.offset == 0 ? users : [],
                cursor: FeedRelationCursor(
                    offset: cursor.offset + users.count,
                    maxTime: 1,
                    minTime: 0
                ),
                hasMore: false,
                total: users.count
            )
        }
        guard !profile.secUid.isEmpty else {
            throw DouyinClientError.actionDenied("没有找到该账号的关注关系")
        }
        return try await client.fetchRelationUsers(
            kind,
            uid: profile.uid,
            secUid: profile.secUid,
            cursor: cursor
        )
    }

    func removeFollower(secUid: String) async throws {
        guard client.isLoggedIn else {
            throw DouyinClientError.actionDenied("请先登录抖音再管理粉丝")
        }
        if usesFixture {
            showToast("已移除粉丝")
            return
        }
        try await client.removeFollower(secUid: secUid)
        showToast("已移除粉丝")
    }

    func setAuthorFollowed(
        _ user: FeedUserProfile,
        followed: Bool
    ) async throws {
        guard !usesFixture else { return }
        try await client.setFollowed(
            uid: user.uid,
            secUid: user.secUid,
            followed: followed
        )
    }

    func isFollowAuthorPlaybackLaunch(for item: FeedItem) -> Bool {
        guard
            let context = authorPlaybackContext,
            let launch = context.launchContext,
            launch.opensAuthorPanel
        else {
            return false
        }
        return launch.sourceItem.id == item.id
            && launch.author.matchesAuthor(of: item)
    }

    @discardableResult
    func beginAuthorPlaybackFromFollowPage(
        _ user: FeedRelationUser,
        returnState: FeedRelationListReturnState,
        externalRouteToken: TVRouteFocusToken? = nil
    ) -> Task<Void, Never>? {
        let identityItem = followAuthorIdentityItem(user)
        let launch = AuthorPlaybackLaunchContext(
            author: user.author,
            sourceItem: identityItem,
            relationKind: returnState.kind,
            relationUserID: user.id,
            relationReturnState: returnState
        )
        prepareFollowAuthorPlayback(
            identityItem: identityItem,
            launch: launch,
            externalRouteToken: externalRouteToken
        )
        guard authorPlaybackContext != nil else { return nil }
        let generation = followAuthorPlaybackGeneration
        let task = Task { @MainActor [weak self] in
            guard let self else { return }
            await self.loadFollowAuthorPlaybackInitialPage(
                identityItem: identityItem,
                launch: launch,
                generation: generation
            )
            if self.followAuthorPlaybackGeneration == generation {
                self.followAuthorPlaybackInitialTask = nil
            }
        }
        followAuthorPlaybackInitialTask = task
        return task
    }

    func openAuthorPlaybackFromFollowPage(
        _ user: FeedRelationUser,
        returnState: FeedRelationListReturnState,
        externalRouteToken: TVRouteFocusToken? = nil
    ) async {
        await beginAuthorPlaybackFromFollowPage(
            user,
            returnState: returnState,
            externalRouteToken: externalRouteToken
        )?.value
    }

    func retryFollowAuthorPlaybackInitialPage() async {
        guard
            let context = authorPlaybackContext,
            let launch = context.launchContext
        else {
            return
        }
        followAuthorPlaybackGeneration &+= 1
        let generation = followAuthorPlaybackGeneration
        authorPlaybackInitialLoading = true
        if let cache = authorPlaybackUIState.authorPanelCache {
            cache.initialPlaybackLoading = true
            cache.errorMessage = nil
            cache.notifyChanged()
        }
        await loadFollowAuthorPlaybackInitialPage(
            identityItem: launch.sourceItem,
            launch: launch,
            generation: generation
        )
    }

    private func followAuthorIdentityItem(
        _ user: FeedRelationUser
    ) -> FeedItem {
        FeedItem(
            id: "relation-author-launch-\(user.id)",
            desc: "",
            width: 0,
            height: 0,
            duration: 0,
            cover: user.avatar,
            author: user.author,
            stats: FeedStats()
        )
    }

    private func prepareFollowAuthorPlayback(
        identityItem: FeedItem,
        launch: AuthorPlaybackLaunchContext,
        externalRouteToken: TVRouteFocusToken?
    ) {
        authorPlaybackTask?.cancel()
        authorPlaybackTask = nil
        followAuthorPlaybackInitialTask?.cancel()
        followAuthorPlaybackInitialTask = nil
        authorPlaybackGeneration &+= 1
        followAuthorPlaybackGeneration &+= 1
        if authorPlaybackSnapshot == nil {
            authorPlaybackSnapshot = AuthorPlaybackSnapshot(
                sequence: sequence,
                selectedChannel: selectedChannel,
                currentTime: playback.currentTime,
                wasPlaying: playback.isPlaying,
                scope: cacheScope
            )
        }
        sequence = FeedSequencer(items: [])
        authorPlaybackSourceItem = identityItem
        authorPlaybackCursor = "0"
        authorPlaybackHasMore = false
        authorPlaybackPendingAdvance = false
        authorPlaybackLoadingMore = false
        authorPlaybackInitialLoading = true
        authorPlaybackQueueInstanceID = UUID()
        let routeToken = externalRouteToken ?? pushFocusRoute(
            routeID: "route.author.playback.page",
            focusScopeID: "author.playback.page.focus",
            initialFocusControlID: "author.panel.loading"
        )
        authorPlaybackContext = AuthorPlaybackContext(
            authorName: launch.author.name,
            originItemID: authorPlaybackSnapshot?.sequence.current?.id
                ?? identityItem.id,
            isAuthorScoped: true,
            launchContext: launch,
            routeToken: routeToken,
            ownsModelRoute: externalRouteToken == nil
        )
        hidePlayerProgress()

        authorPlaybackUIState.reset()
        let cache = TVAuthorPanelCache(
            item: identityItem,
            initialWorks: [],
            initialCursor: "0",
            initialHasMore: false,
            profile: launch.author.profile(),
            accountScope: cacheScope
        )
        // The model owns this first request. Marking the cache as loaded keeps
        // TVAuthorPanel from issuing a duplicate page request while the route
        // is already displaying its existing loading state.
        cache.worksLoaded = true
        cache.initialPlaybackLoading = true
        authorPlaybackUIState.showAuthor = launch.opensAuthorPanel
        authorPlaybackUIState.authorPanelItem = identityItem
        authorPlaybackUIState.authorPanelCache = cache
        authorPlaybackUIState.authorPanelActivation &+= 1
    }

    private func loadFollowAuthorPlaybackInitialPage(
        identityItem: FeedItem,
        launch: AuthorPlaybackLaunchContext,
        generation: Int
    ) async {
        let requestedScope = cacheScope
        async let profileRequest: FeedUserProfile? =
            try? fetchAuthorProfile(for: identityItem)

        do {
            let fill = try await filledAuthorWorksPager(
                for: identityItem,
                cursor: "0"
            )
            let profile = await profileRequest
            guard isCurrentFollowAuthorPlaybackLaunch(
                launch,
                generation: generation
            ), requestedScope == cacheScope else {
                return
            }
            guard !fill.budgetExhausted else {
                throw DouyinClientError.emptyFeed(
                    "连续 \(fill.pagesFetched) 页未找到可播放作品"
                )
            }
            let page = FeedPage(
                status: 200,
                items: fill.pager.items,
                hasMore: fill.pager.hasMore,
                cursor: fill.pager.cursor
            )
            applyFollowAuthorPlaybackFirstPage(
                page,
                identityItem: identityItem,
                launch: launch,
                profile: profile
            )
        } catch {
            let profile = await profileRequest
            guard isCurrentFollowAuthorPlaybackLaunch(
                launch,
                generation: generation
            ), requestedScope == cacheScope else {
                return
            }
            failFollowAuthorPlaybackInitialPage(
                with: error,
                launch: launch,
                profile: profile
            )
        }
    }

    private func isCurrentFollowAuthorPlaybackLaunch(
        _ launch: AuthorPlaybackLaunchContext,
        generation: Int
    ) -> Bool {
        guard
            !Task.isCancelled,
            generation == followAuthorPlaybackGeneration,
            let context = authorPlaybackContext,
            let currentLaunch = context.launchContext,
            (
                !context.ownsModelRoute
                    || isFocusRouteInstanceActive(
                        context.routeToken.instanceID
                    )
            )
        else {
            return false
        }
        return currentLaunch.relationUserID == launch.relationUserID
            && currentLaunch.relationKind == launch.relationKind
    }

    private func applyFollowAuthorPlaybackFirstPage(
        _ page: FeedPage,
        identityItem: FeedItem,
        launch: AuthorPlaybackLaunchContext,
        profile: FeedUserProfile?
    ) {
        let scopedItems = page.items.filter {
            launch.author.matchesAuthor(of: $0)
        }
        let scopedPage = FeedPage(
            status: page.status,
            items: scopedItems,
            hasMore: page.hasMore,
            message: page.message,
            cursor: page.cursor
        )
        var pager = AuthorWorksPager()
        pager.accept(scopedPage)

        let cache = authorPlaybackUIState.authorPanelCache
        if let profile {
            cache?.profile = profile.mergingFallback(launch.author)
            cache?.profileLoaded = true
            cache?.profileError = nil
        } else if cache?.profile == nil {
            cache?.profile = launch.author.profile()
        }
        cache?.pager = pager
        cache?.worksLoaded = true
        cache?.errorMessage = nil
        cache?.initialPlaybackLoading = false
        cache?.notifyChanged()
        authorPlaybackInitialLoading = false

        guard let first = pager.items.first else {
            sequence = FeedSequencer(items: [])
            authorPlaybackCursor = pager.cursor
            authorPlaybackHasMore = false
            cache?.errorMessage = "该作者暂时没有可播放作品"
            cache?.notifyChanged()
            authorPlaybackUIState.authorPanelItem = identityItem
            authorPlaybackUIState.authorPanelActivation &+= 1
            return
        }

        sequence = FeedSequencer(items: pager.items, currentID: first.id)
        authorPlaybackSourceItem = identityItem
        authorPlaybackCursor = pager.cursor
        authorPlaybackHasMore = pager.hasMore
        authorPlaybackPendingAdvance = false
        authorPlaybackLoadingMore = false
        liked.formUnion(
            pager.items.filter { ($0.userDigged ?? 0) == 1 }.map(\.id)
        )
        collected.formUnion(
            pager.items.filter { ($0.isCollect ?? 0) == 1 }.map(\.id)
        )
        loadPlayback(
            first,
            autoplay: !authorPlaybackUIState.showAuthor
        )
        hidePlayerProgress()
        authorPlaybackUIState.showAuthor = launch.opensAuthorPanel
        authorPlaybackUIState.authorPanelItem = first
        authorPlaybackUIState.authorPanelActivation &+= 1
        if authorPlaybackHasMore, sequence.needsMore {
            requestMoreAuthorWorks(autoAdvance: false)
        }
    }

    private func failFollowAuthorPlaybackInitialPage(
        with error: Error,
        launch: AuthorPlaybackLaunchContext,
        profile: FeedUserProfile?
    ) {
        let cache = authorPlaybackUIState.authorPanelCache
        if let profile {
            cache?.profile = profile.mergingFallback(launch.author)
            cache?.profileLoaded = true
        }
        cache?.initialPlaybackLoading = false
        cache?.worksLoaded = true
        cache?.errorMessage = error.localizedDescription
        cache?.notifyChanged()
        authorPlaybackInitialLoading = false
        authorPlaybackUIState.showAuthor = launch.opensAuthorPanel
        authorPlaybackUIState.authorPanelItem = launch.sourceItem
    }

    @discardableResult
    func presentDetachedAuthorPlayback(
        works: [FeedItem],
        startID: String,
        authorName: String,
        sourceItem: FeedItem,
        profile: FeedUserProfile?,
        cursor: String,
        hasMore: Bool
    ) -> Bool {
        presentDetachedAuthorPlayback(
            seed: TVPlaybackPageSeed(
                sourcePageInstanceID: playbackPageInstanceID,
                author: sourceItem.author,
                authorName: authorName,
                sourceItem: sourceItem,
                works: works,
                currentWorkID: startID,
                profile: profile,
                cursor: cursor,
                hasMore: hasMore,
                selectedChannel: selectedChannel,
                accountProfile: accountProfile,
                accountScope: cacheScope
            )
        )
    }

    @discardableResult
    func presentDetachedAuthorPlayback(
        seed: TVPlaybackPageSeed
    ) -> Bool {
        guard
            detachedAuthorPlaybackSession == nil,
            livePlaybackContext == nil
        else {
            return false
        }
        let session = FeedViewModel(
            usesFixture: usesFixture,
            sharedClient: client,
            sharedLogin: login,
            lifecycle: .detachedAuthorPlayback
        )
        beginCover()
        guard session.seedDetachedAuthorPlayback(seed) else {
            endCover()
            return false
        }
        detachedAuthorPlaybackPresentationID =
            session.authorPlaybackQueueInstanceID
        detachedAuthorPlaybackSession = session
        return true
    }

    func endDetachedAuthorPlayback() {
        guard let session = detachedAuthorPlaybackSession else { return }
        session.pauseForInactivity()
        detachedAuthorPlaybackSession = nil
        detachedAuthorPlaybackPresentationID = nil
        endCover()
    }

    func noteAuthorPanelDismissed() {
        authorPanelDismissedAt = ProcessInfo.processInfo.systemUptime
    }

    var canDismissAuthorPlaybackPage: Bool {
        ProcessInfo.processInfo.systemUptime
            - authorPanelDismissedAt
            >= TVDesign.authorPanelMenuGuardDuration
    }

    private func seedDetachedAuthorPlayback(
        _ seed: TVPlaybackPageSeed
    ) -> Bool {
        guard seed.accountScope == nil || seed.accountScope == cacheScope else {
            return false
        }
        let scopedWorks = seed.eligibleWorks
        let next = FeedSequencer(
            items: scopedWorks,
            currentID: seed.resolvedCurrentWorkID
        )
        guard let first = next.current else { return false }

        self.selectedChannel = seed.selectedChannel
        self.accountProfile = seed.accountProfile
        playbackPageParentInstanceID = seed.sourcePageInstanceID
        sequence = next
        initialLoadFinished = true
        authorPlaybackSourceItem = seed.sourceItem
        authorPlaybackCursor = seed.cursor
        authorPlaybackHasMore = seed.hasMore
        authorPlaybackPendingAdvance = false
        authorPlaybackLoadingMore = false
        authorPlaybackInitialLoading = false
        authorPlaybackQueueInstanceID = UUID()
        liked = Set(
            scopedWorks.filter { ($0.userDigged ?? 0) == 1 }.map(\.id)
        )
        collected = Set(
            scopedWorks.filter { ($0.isCollect ?? 0) == 1 }.map(\.id)
        )

        let routeToken = pushFocusRoute(
            routeID: "route.author.playback.page",
            focusScopeID: "author.playback.page.focus",
            initialFocusControlID: "video"
        )
        authorPlaybackContext = AuthorPlaybackContext(
            authorName: seed.authorName,
            originItemID: first.id,
            isAuthorScoped: true,
            launchContext: nil,
            routeToken: routeToken,
            ownsModelRoute: true
        )

        authorPlaybackUIState.reset()
        let cache = TVAuthorPanelCache(
            item: seed.sourceItem,
            initialWorks: scopedWorks,
            initialCursor: seed.cursor,
            initialHasMore: seed.hasMore,
            profile: seed.profile ?? seed.author.profile(),
            accountScope: cacheScope,
            initialWorksComplete: true
        )
        cache.profileLoaded = seed.profile != nil
            || seed.author.hasExtendedProfile
        cache.worksLoaded = true
        authorPlaybackUIState.authorPanelItem = first
        authorPlaybackUIState.authorPanelCache = cache
        authorPlaybackUIState.authorPanelActivation &+= 1

        loadPlayback(first, autoplay: seed.autoplay)
        if seed.initialPlaybackTime > 0 {
            playback.seek(to: seed.initialPlaybackTime)
        }
        hidePlayerProgress()
        if authorPlaybackHasMore, sequence.needsMore {
            requestMoreAuthorWorks(autoAdvance: false)
        }
        return true
    }

    func endAuthorPlayback() {
        if isFollowPageAuthorPlayback,
           !canDismissAuthorPlaybackPage {
            return
        }
        let ownsModelRoute = authorPlaybackContext?.ownsModelRoute ?? true
        let routeToken = authorPlaybackContext.flatMap {
            activeRouteToken(for: $0.routeToken.instanceID)
                ?? $0.routeToken
        }
        authorPlaybackTask?.cancel()
        authorPlaybackTask = nil
        followAuthorPlaybackInitialTask?.cancel()
        followAuthorPlaybackInitialTask = nil
        authorPlaybackGeneration &+= 1
        followAuthorPlaybackGeneration &+= 1
        authorPlaybackSourceItem = nil
        authorPlaybackCursor = "0"
        authorPlaybackHasMore = false
        authorPlaybackPendingAdvance = false
        authorPlaybackLoadingMore = false
        authorPlaybackInitialLoading = false
        authorPlaybackQueueInstanceID = nil
        guard let snapshot = authorPlaybackSnapshot else {
            authorPlaybackContext = nil
            if let routeToken, ownsModelRoute {
                popFocusRoute(routeToken)
            }
            return
        }
        authorPlaybackContext = nil
        if let routeToken, ownsModelRoute {
            popFocusRoute(routeToken)
        }
        authorPlaybackSnapshot = nil
        guard snapshot.scope == cacheScope else {
            selectedChannel = .recommended
            currentLiveRoom = nil
            sequence = FeedSequencer()
            playback.pause()
            playerState.playingDidChange(false)
            hidePlayerProgress()
            rebuildRecommendationAfterScopeLoss()
            return
        }
        selectedChannel = snapshot.selectedChannel
        currentLiveRoom = nil
        sequence = snapshot.sequence
        guard let item = sequence.current else { return }
        loadPlayback(item, autoplay: false)
        if snapshot.currentTime > 0 {
            playback.seek(to: snapshot.currentTime)
        }
        playback.pause()
        playerState.playingDidChange(false)
        hidePlayerProgress()
    }

    func togglePlayback() {
        playback.togglePlayback()
        playerState.playingDidChange(playback.isPlaying)
        if playback.isPlaying {
            scheduleProgressAutoHide()
        } else {
            progressAutoHideTask?.cancel()
            progressAutoHideTask = nil
        }
    }

    func toggleLivePlayback() {
        playback.togglePlayback()
        playerState.playingDidChange(
            playback.isPlaying,
            revealingControls: false
        )
        if playerState.controlsVisible {
            scheduleControlHide()
        }
    }

    func primaryPlaybackAction() {
        if playback.playbackError != nil {
            retryCurrentPlayback()
            hidePlayerProgress()
        } else {
            togglePlayback()
        }
    }

    func retryCurrentPlayback() {
        guard let target = current else { return }
        playbackRetryTask?.cancel()
        playbackRetryTask = Task { [weak self] in
            guard let self else { return }
            var refreshed = target
            if !self.usesFixture, self.client.isLoggedIn {
                if let detail = try? await self.client.fetchVideoDetail(
                    id: target.id
                ) {
                    refreshed = detail
                }
            }
            guard
                !Task.isCancelled,
                self.current?.id == target.id
            else {
                return
            }
            if refreshed != target {
                self.sequence.append([refreshed])
            }
            self.loadPlayback(
                refreshed,
                restartPreparedItem: true
            )
            self.hidePlayerProgress()
            self.playbackRetryTask = nil
        }
    }

    func seek(by seconds: Double) {
        playback.seek(by: seconds)
    }

    var progressSeekStep: Double {
        playback.tapSeekStep
    }

    func setPlaybackRate(_ rate: Float) {
        playbackRate = rate
        UserDefaults.standard.set(rate, forKey: "doutv.playback_rate")
        playback.setRate(rate)
        playerState.playingDidChange(rate > 0)
        showToast(rate == 1 ? "正常速度" : String(format: "%g 倍速", rate))
    }

    func toggleMuted() {
        isMuted.toggle()
        UserDefaults.standard.set(isMuted, forKey: "doutv.muted")
        playback.setMuted(isMuted)
        showToast(isMuted ? "已静音" : "已恢复声音")
    }

    func toggleStartsMuted() {
        startsMuted.toggle()
        UserDefaults.standard.set(
            startsMuted,
            forKey: "doutv.starts_muted"
        )
        showToast(
            startsMuted ? "下次打开时默认静音" : "下次打开时恢复声音"
        )
    }

    func toggleAutoNext() {
        autoNext.toggle()
        UserDefaults.standard.set(autoNext, forKey: "doutv.auto_next")
        showToast(autoNext ? "自动连播已开启" : "自动连播已关闭")
    }

    func resetPlaybackSettings() {
        playbackRate = 1
        isMuted = false
        startsMuted = false
        autoNext = true
        videoQuality = .auto
        ambientEnabled = true
        danmakuEnabled = true
        danmakuDensity = .standard
        danmakuFontSize = .standard
        danmakuWeight = .semibold
        danmakuTopMargin = .standard
        showsAds = true
        let defaults = UserDefaults.standard
        defaults.set(playbackRate, forKey: "doutv.playback_rate")
        defaults.set(isMuted, forKey: "doutv.muted")
        defaults.set(startsMuted, forKey: "doutv.starts_muted")
        defaults.set(autoNext, forKey: "doutv.auto_next")
        defaults.set(videoQuality.rawValue, forKey: "doutv.video_quality")
        defaults.set(ambientEnabled, forKey: "doutv.ambient_enabled")
        defaults.set(danmakuEnabled, forKey: "doutv.danmaku_enabled")
        defaults.set(danmakuDensity.rawValue, forKey: "doutv.danmaku_density")
        defaults.set(
            danmakuFontSize.rawValue,
            forKey: "doutv.danmaku_font_size"
        )
        defaults.set(danmakuWeight.rawValue, forKey: "doutv.danmaku_weight")
        defaults.set(
            danmakuTopMargin.rawValue,
            forKey: "doutv.danmaku_top_margin"
        )
        defaults.set(showsAds, forKey: "doutv.shows_ads")
        playback.setRate(playbackRate)
        playback.setMuted(isMuted)
        if selectedChannel != .live, let item = current {
            loadPlayback(item)
        }
        showToast("播放设置已恢复默认")
    }

    func setVideoQuality(_ quality: FeedVideoQuality) {
        guard videoQuality != quality else { return }
        let wasPlaying = playback.isPlaying
        let position = playback.currentTime
        videoQuality = quality
        UserDefaults.standard.set(
            quality.rawValue,
            forKey: "doutv.video_quality"
        )
        guard
            selectedChannel != .live,
            let item = current
        else {
            showToast("清晰度已设为\(quality.title)")
            return
        }
        loadPlayback(item)
        if position > 0 {
            playback.seek(to: position)
        }
        if !wasPlaying {
            playback.pause()
            playerState.playingDidChange(false)
        }
        showToast("清晰度已设为\(quality.title)")
    }

    func toggleAmbient() {
        ambientEnabled.toggle()
        UserDefaults.standard.set(
            ambientEnabled,
            forKey: "doutv.ambient_enabled"
        )
        showToast(ambientEnabled ? "环境光已开启" : "环境光已关闭")
    }

    func setDanmakuDensity(_ density: FeedDanmakuDensity) {
        danmakuDensity = density
        UserDefaults.standard.set(
            density.rawValue,
            forKey: "doutv.danmaku_density"
        )
        showToast("弹幕显示已设为\(density.title)")
    }

    func setDanmakuFontSize(_ fontSize: FeedDanmakuFontSize) {
        guard danmakuFontSize != fontSize else { return }
        danmakuFontSize = fontSize
        UserDefaults.standard.set(
            fontSize.rawValue,
            forKey: "doutv.danmaku_font_size"
        )
        showToast("弹幕字号已设为\(fontSize.title)")
    }

    func setDanmakuWeight(_ weight: FeedDanmakuWeight) {
        guard danmakuWeight != weight else { return }
        danmakuWeight = weight
        UserDefaults.standard.set(
            weight.rawValue,
            forKey: "doutv.danmaku_weight"
        )
        showToast("弹幕字重已设为\(weight.title)")
    }

    func setDanmakuTopMargin(_ topMargin: FeedDanmakuTopMargin) {
        guard danmakuTopMargin != topMargin else { return }
        danmakuTopMargin = topMargin
        UserDefaults.standard.set(
            topMargin.rawValue,
            forKey: "doutv.danmaku_top_margin"
        )
        showToast("弹幕顶部距离已设为\(topMargin.title)")
    }

    func toggleDanmaku() {
        danmakuEnabled.toggle()
        UserDefaults.standard.set(
            danmakuEnabled,
            forKey: "doutv.danmaku_enabled"
        )
        if danmakuEnabled {
            Task { await loadDanmaku() }
        } else {
            danmakuWindowTask?.cancel()
            danmakuWindowTask = nil
        }
        showToast(danmakuEnabled ? "弹幕已开启" : "弹幕已关闭")
    }

    func liveQualityTitle(for room: DouyinLiveRoom) -> String {
        guard let liveQualityKey else { return "自动" }
        guard room.qualityOptions.contains(where: {
            $0.key == liveQualityKey
        }) else {
            return "自动"
        }
        return DouyinLiveQualityOption.title(for: liveQualityKey)
    }

    func setLiveQuality(_ key: String?) {
        let normalized = key?.isEmpty == true ? nil : key
        liveQualityKey = normalized
        UserDefaults.standard.set(
            normalized ?? "",
            forKey: "doutv.live_quality_key"
        )
        guard let room = currentLiveRoom else {
            showToast("直播清晰度已设为\(normalized.map(DouyinLiveQualityOption.title(for:)) ?? "自动")")
            return
        }
        let wasPlaying = playback.isPlaying
        playback.loadLive(
            room,
            autoplay: wasPlaying,
            preferredQualityKey: normalized
        )
        playback.setMuted(isMuted)
        playback.setRate(1)
        playerState.playingDidChange(
            wasPlaying,
            revealingControls: false
        )
        playerState.apply(.hideControls)
        scheduleLiveNeighborPrefetch(after: room)
        showToast("直播清晰度已设为\(liveQualityTitle(for: room))")
    }

    func toggleShowsAds() {
        showsAds.toggle()
        UserDefaults.standard.set(showsAds, forKey: "doutv.shows_ads")
        applyRecommendationFiltersImmediately()
        showToast(showsAds ? "将显示广告内容" : "已隐藏广告内容")
    }

    func addBlockedKeyword(_ raw: String) {
        let keyword = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !keyword.isEmpty else { return }
        guard !blockedKeywords.contains(where: {
            $0.caseInsensitiveCompare(keyword) == .orderedSame
        }) else {
            showToast("这个关键词已经屏蔽")
            return
        }
        blockedKeywords.append(keyword)
        saveBlockedKeywords()
        applyRecommendationFiltersImmediately()
        showToast("已屏蔽关键词：\(keyword)")
    }

    func removeBlockedKeyword(_ keyword: String) {
        blockedKeywords.removeAll { $0 == keyword }
        saveBlockedKeywords()
        applyRecommendationFiltersImmediately()
        showToast("已取消屏蔽：\(keyword)")
    }

    func refreshCacheUsage() {
        cacheBytes = Int64(URLCache.shared.currentDiskUsage)
    }

    func clearMediaCache() {
        cancelUpcomingMediaPrefetch()
        playback.cancelPreloading()
        URLCache.shared.removeAllCachedResponses()
        TVImageCache.shared.clear()
        cacheBytes = 0
        showToast("媒体缓存已清除")
    }

    func dislikeCurrent() {
        guard selectedChannel == .recommended, let item = current else {
            showToast("只有推荐流支持不感兴趣")
            return
        }
        let oldItems = sequence.items
        guard let index = oldItems.firstIndex(where: { $0.id == item.id }) else {
            return
        }
        let nextID = oldItems.indices.contains(index + 1)
            ? oldItems[index + 1].id
            : (index > 0 ? oldItems[index - 1].id : nil)
        let remaining = oldItems.filter { $0.id != item.id }
        sequence = FeedSequencer(items: remaining, currentID: nextID)
        liked.remove(item.id)
        collected.remove(item.id)
        if let next = sequence.current {
            loadPlayback(next)
        } else {
            playback.load(
                FeedItem(
                    id: "",
                    desc: "",
                    width: 0,
                    height: 0,
                    duration: 0,
                    author: FeedAuthor(name: "")
                )
            )
        }
        hidePlayerProgress()
        showToast("将减少此类推荐")
        Task {
            if sequence.needsMore {
                await loadMore()
            }
            guard client.isLoggedIn, !usesFixture else { return }
            do {
                try await client.markNotInterested(item)
            } catch {
                showToast(
                    "不感兴趣已在本地生效，账号同步失败：\(error.localizedDescription)"
                )
            }
        }
    }

    func toggleLiveHostFollow() async {
        guard let room = currentLiveRoom else { return }
        guard client.isLoggedIn else {
            showToast("请先登录抖音再关注主播")
            return
        }
        guard let uid = room.ownerUID, !uid.isEmpty else {
            showToast("暂时没有找到主播账号信息")
            return
        }
        let next = !room.isFollowing
        if !usesFixture {
            do {
                try await client.setFollowed(
                    uid: uid,
                    secUid: room.ownerSec ?? "",
                    followed: next
                )
            } catch {
                showToast("关注主播失败：\(error.localizedDescription)")
                return
            }
        }
        let updated = room.updatingFollowing(next)
        currentLiveRoom = updated
        liveRooms = liveRooms.map { $0.id == updated.id ? updated : $0 }
        followedLiveRooms = followedLiveRooms.map {
            $0.id == updated.id ? updated : $0
        }
        showToast(next ? "已关注主播" : "已取消关注")
    }

    private func saveBlockedKeywords() {
        UserDefaults.standard.set(
            blockedKeywords,
            forKey: "doutv.blocked_keywords"
        )
    }

    func toggleLike() {
        guard let item = current else { return }
        let wanted = !liked.contains(item.id)
        if wanted {
            liked.insert(item.id)
        } else {
            liked.remove(item.id)
        }
        guard !usesFixture else { return }
        Task {
            do {
                try await client.setLiked(item, liked: wanted)
            } catch {
                if wanted {
                    liked.remove(item.id)
                } else {
                    liked.insert(item.id)
                }
                showToast("点赞同步失败：\(error.localizedDescription)")
            }
        }
    }

    func toggleCollect() {
        guard let item = current else { return }
        let wanted = !collected.contains(item.id)
        if wanted {
            collected.insert(item.id)
        } else {
            collected.remove(item.id)
        }
        guard !usesFixture else { return }
        Task {
            do {
                try await client.setCollected(item, collected: wanted)
            } catch {
                if wanted {
                    collected.remove(item.id)
                } else {
                    collected.insert(item.id)
                }
                showToast("收藏同步失败：\(error.localizedDescription)")
            }
        }
    }

    var currentIsInWatchLater: Bool {
        guard let item = current else { return false }
        return libraryItems(for: .watchLater).contains { $0.id == item.id }
    }

    func toggleCurrentWatchLater() async {
        guard let item = current, watchLaterMutatingItemID == nil else { return }
        guard client.isLoggedIn else {
            showToast("请先登录抖音再使用稍后再看")
            return
        }
        let included = !currentIsInWatchLater
        watchLaterMutatingItemID = item.id
        defer { watchLaterMutatingItemID = nil }
        do {
            if !usesFixture {
                try await client.setWatchLater(item, included: included)
            }
            if included {
                var items = libraryItems(for: .watchLater)
                items.removeAll { $0.id == item.id }
                items.insert(item, at: 0)
                libraryItems[.watchLater] = items
                persistLibraryRecord(
                    .watchLater,
                    items: items,
                    cursor: libraryCursors[.watchLater] ?? "0",
                    hasMore: libraryHasMore[.watchLater] ?? false
                )
                showToast("已加入稍后再看")
            } else {
                let items = libraryItems(for: .watchLater).filter {
                    $0.id != item.id
                }
                libraryItems[.watchLater] = items
                persistLibraryRecord(
                    .watchLater,
                    items: items,
                    cursor: libraryCursors[.watchLater] ?? "0",
                    hasMore: libraryHasMore[.watchLater] ?? false
                )
                showToast("已移出稍后再看")
            }
        } catch {
            showToast("稍后再看同步失败：\(error.localizedDescription)")
        }
    }

    func loadComments(reset: Bool = true) async {
        guard let item = current else { return }
        let itemID = item.id
        let requestedScope = cacheScope
        let cacheKey = commentMemoryKey(itemID)
        if commentsLoading, commentsItemID == cacheKey {
            return
        }
        if commentsItemID != cacheKey {
            guard reset else { return }
            commentsItemID = cacheKey
            comments = []
            commentCursor = 0
            commentHasMore = false
            commentLoadError = nil
            translatedComments.removeAll()
            translationErrors.removeAll()
            commentActionErrors.removeAll()
            commentLikeOverrides.removeAll()
        }
        let cached = commentMemory[cacheKey]
        if reset, let cached {
            comments = cached.items
            commentCursor = cached.cursor
            commentHasMore = cached.hasMore
            commentLoadError = nil
        } else if !reset {
            guard commentsItemID == cacheKey, commentHasMore else {
                return
            }
        } else {
            commentLoadError = nil
        }
        if usesFixture {
            if reset {
                comments = Self.fixtureComments
            }
            commentCursor = 0
            commentHasMore = false
            commentLoadError = nil
            rememberComments(cacheKey)
            return
        }
        commentRequestGeneration &+= 1
        let generation = commentRequestGeneration
        commentsLoading = true
        defer {
            if generation == commentRequestGeneration {
                commentsLoading = false
            }
        }
        do {
            let requestedCursor = reset ? 0 : commentCursor
            let page = try await client.fetchComments(
                item,
                cursor: requestedCursor
            )
            guard
                generation == commentRequestGeneration,
                current?.id == itemID,
                requestedScope == cacheScope
            else {
                return
            }
            if reset {
                comments = page.items
            } else {
                var seen = Set(comments.map(\.id))
                comments.append(
                    contentsOf: page.items.filter {
                        seen.insert($0.id).inserted
                    }
                )
            }
            commentCursor = page.cursor
            commentHasMore = page.hasMore
                && !page.items.isEmpty
                && page.cursor != requestedCursor
            commentLoadError = nil
            rememberComments(cacheKey)
        } catch {
            guard
                generation == commentRequestGeneration,
                current?.id == itemID,
                requestedScope == cacheScope
            else {
                return
            }
            commentLoadError = error.localizedDescription
            if cached == nil {
                if reset {
                    comments = []
                }
            }
            showToast(
                comments.isEmpty
                    ? "评论加载失败：\(error.localizedDescription)"
                    : "评论刷新失败，继续显示上次内容"
            )
        }
    }

    private func commentMemoryKey(_ itemID: String) -> String {
        "\(cacheScope)|\(itemID)"
    }

    private func rememberComments(_ cacheKey: String) {
        guard !comments.isEmpty else {
            commentMemory[cacheKey] = nil
            commentMemoryOrder.removeAll { $0 == cacheKey }
            return
        }
        commentMemory[cacheKey] = CommentMemoryEntry(
            items: comments,
            cursor: commentCursor,
            hasMore: commentHasMore
        )
        commentMemoryOrder.removeAll { $0 == cacheKey }
        commentMemoryOrder.append(cacheKey)
        while commentMemoryOrder.count > 20 {
            commentMemory[commentMemoryOrder.removeFirst()] = nil
        }
    }

    func displayedComment(_ comment: CommentItem) -> CommentItem {
        commentLikeOverrides[comment.id] ?? comment
    }

    func isCommentActionLoading(_ commentID: String) -> Bool {
        commentActionLoading.contains(commentID)
    }

    func commentActionError(for commentID: String) -> String? {
        commentActionErrors[commentID]
    }

    func canDeleteComment(_ comment: CommentItem) -> Bool {
        guard let mine = accountProfile?.uid, !mine.isEmpty else {
            return false
        }
        return comment.uid == mine
    }

    func toggleCommentLike(_ comment: CommentItem) async {
        guard !commentActionLoading.contains(comment.id) else { return }
        guard client.isLoggedIn else {
            showToast("请先登录抖音再点赞评论")
            return
        }
        guard let item = current else { return }
        let displayed = displayedComment(comment)
        let nextLiked = !displayed.likedByViewer
        let optimistic = displayed.updatingLiked(nextLiked)
        commentLikeOverrides[comment.id] = optimistic
        commentActionLoading.insert(comment.id)
        commentActionErrors[comment.id] = nil
        defer { commentActionLoading.remove(comment.id) }
        if usesFixture {
            return
        }
        do {
            try await client.setCommentLiked(
                displayed,
                on: item,
                liked: nextLiked
            )
        } catch {
            commentLikeOverrides[comment.id] = displayed
            commentActionErrors[comment.id] = error.localizedDescription
        }
    }

    @discardableResult
    func deleteComment(_ comment: CommentItem) async -> Bool {
        guard !commentActionLoading.contains(comment.id) else { return false }
        guard client.isLoggedIn else {
            showToast("请先登录抖音再删除评论")
            return false
        }
        guard let item = current else { return false }
        commentActionLoading.insert(comment.id)
        commentActionErrors[comment.id] = nil
        defer { commentActionLoading.remove(comment.id) }
        if usesFixture {
            comments.removeAll { $0.id == comment.id }
            commentLikeOverrides[comment.id] = nil
            if let current {
                rememberComments(commentMemoryKey(current.id))
            }
            showToast("评论已删除")
            return true
        }
        do {
            try await client.deleteComment(comment, on: item)
            comments.removeAll { $0.id == comment.id }
            commentLikeOverrides[comment.id] = nil
            rememberComments(commentMemoryKey(item.id))
            showToast("评论已删除")
            return true
        } catch {
            commentActionErrors[comment.id] = error.localizedDescription
            return false
        }
    }

    func fetchCommentReplies(
        thread: CommentItem,
        cursor: Int = 0
    ) async throws -> CommentPage {
        guard let item = current else {
            throw DouyinClientError.actionDenied("当前没有正在播放的作品")
        }
        if usesFixture {
            let replies = [
                CommentItem(
                    id: "\(thread.id)-reply-1",
                    text: "同感，大屏看这段氛围更好。",
                    name: "客厅观影派",
                    digg: 94,
                    time: thread.time + 90,
                    ip: "北京",
                    replyToName: thread.name
                ),
                CommentItem(
                    id: "\(thread.id)-reply-2",
                    text: "音乐和画面确实配合得很舒服。",
                    name: "山海之间",
                    digg: 61,
                    time: thread.time + 180,
                    ip: "浙江",
                    replyToName: thread.name
                ),
                CommentItem(
                    id: "\(thread.id)-reply-3",
                    text: "遥控器暂停看细节也很方便。",
                    name: "海边散步",
                    digg: 38,
                    time: thread.time + 260,
                    ip: "福建",
                    replyToName: "客厅观影派"
                )
            ]
            return CommentPage(
                status: 200,
                items: cursor == 0 ? replies : [],
                cursor: cursor == 0 ? replies.count : 0,
                hasMore: false,
                total: replies.count
            )
        }
        return try await client.fetchCommentReplies(
            item,
            commentID: thread.id,
            cursor: cursor
        )
    }

    func translatedComment(_ commentID: String) -> String? {
        translatedComments[commentID]
    }

    func isTranslatingComment(_ commentID: String) -> Bool {
        translationLoading.contains(commentID)
    }

    func translationError(for commentID: String) -> String? {
        translationErrors[commentID]
    }

    func translateComment(_ comment: CommentItem) async {
        guard !translationLoading.contains(comment.id) else { return }
        if translatedComments[comment.id] != nil {
            translatedComments.removeValue(forKey: comment.id)
            return
        }
        guard let item = current else { return }
        translationLoading.insert(comment.id)
        translationErrors.removeValue(forKey: comment.id)
        defer { translationLoading.remove(comment.id) }
        if usesFixture {
            translatedComments[comment.id] =
                "（网络翻译）\(comment.text.reversed())"
            return
        }
        do {
            translatedComments[comment.id] = try await client.translateComment(
                comment,
                on: item
            )
        } catch {
            translationErrors[comment.id] = error.localizedDescription
        }
    }

    func loadCommentEmojis() async {
        guard !commentEmojisLoaded, !commentEmojisLoading else { return }
        commentEmojisLoading = true
        defer { commentEmojisLoading = false }
        if usesFixture {
            commentEmojis = ["[微笑]", "[笑哭]", "[赞]", "[玫瑰]", "[比心]", "[鼓掌]"]
                .map { DouyinCommentEmoji(displayName: $0, url: nil) }
            commentEmojisLoaded = true
            return
        }
        guard
            let fetched = try? await client.fetchCommentEmojis(),
            !fetched.isEmpty
        else {
            return
        }
        commentEmojis = fetched
        commentEmojisLoaded = true
    }

    func loadDanmaku(force: Bool = false) async {
        guard let item = current else { return }
        if !force, danmakuLoading, danmakuLoadingItemID == item.id {
            return
        }
        guard force || loadedDanmakuItemID != item.id else { return }
        danmakuLoadGeneration &+= 1
        let generation = danmakuLoadGeneration
        danmakuWindowTask?.cancel()
        danmakuWindowTask = nil
        if loadedDanmakuItemID != item.id || force {
            danmakuItems = []
        }
        danmakuLoading = true
        danmakuLoadingItemID = item.id
        danmakuError = nil
        defer {
            if generation == danmakuLoadGeneration {
                danmakuLoading = false
                danmakuLoadingItemID = nil
            }
        }
        if usesFixture {
            danmakuItems = [
                DouyinDanmakuItem(id: "danmaku-1", text: "这个镜头太舒服了", offset: 4),
                DouyinDanmakuItem(id: "danmaku-2", text: "晚风真的有画面感", offset: 12),
                DouyinDanmakuItem(id: "danmaku-3", text: "电视上看细节很清楚", offset: 25),
                DouyinDanmakuItem(id: "danmaku-4", text: "收藏了，慢慢看", offset: 41)
            ]
            loadedDanmakuItemID = item.id
            return
        }
        let total = Int(max(item.duration, 15) * 1_000)
        let window = 30_000
        do {
            let first = try await client.fetchDanmaku(
                for: item,
                durationMilliseconds: total,
                startMilliseconds: 0,
                endMilliseconds: min(window, total)
            )
            guard
                generation == danmakuLoadGeneration,
                current?.id == item.id
            else {
                return
            }
            danmakuItems = first.sorted { $0.offset < $1.offset }
            loadedDanmakuItemID = item.id
            startDanmakuWindowLoad(
                itemID: item.id,
                totalMilliseconds: total,
                initialEndMilliseconds: min(window, total)
            )
        } catch {
            guard
                generation == danmakuLoadGeneration,
                current?.id == item.id
            else {
                return
            }
            danmakuError = error.localizedDescription
        }
    }

    private func startDanmakuWindowLoad(
        itemID: String,
        totalMilliseconds: Int,
        initialEndMilliseconds: Int
    ) {
        guard initialEndMilliseconds < totalMilliseconds else { return }
        danmakuWindowTask = Task { [weak self] in
            guard let self else { return }
            var start = initialEndMilliseconds
            var rounds = 0
            while start < totalMilliseconds,
                  rounds < 40,
                  !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(600))
                guard !Task.isCancelled else { return }
                guard
                    let currentItem = self.current,
                    currentItem.id == itemID
                else {
                    return
                }
                let end = min(start + 30_000, totalMilliseconds)
                do {
                    let batch = try await self.client.fetchDanmaku(
                        for: currentItem,
                        durationMilliseconds: totalMilliseconds,
                        startMilliseconds: start,
                        endMilliseconds: end
                    )
                    guard self.current?.id == itemID else { return }
                    self.mergeDanmaku(batch)
                    start = self.nextDanmakuWindowStart(
                        batch,
                        previousStart: start,
                        end: end
                    )
                    rounds += 1
                } catch {
                    return
                }
            }
        }
    }

    private func mergeDanmaku(_ batch: [DouyinDanmakuItem]) {
        guard !batch.isEmpty else { return }
        var seen = Set(danmakuItems.map(\.id))
        danmakuItems.append(
            contentsOf: batch.filter { seen.insert($0.id).inserted }
        )
        danmakuItems.sort { $0.offset < $1.offset }
    }

    private func clearLoadedDanmaku() {
        danmakuLoadGeneration &+= 1
        danmakuWindowTask?.cancel()
        danmakuWindowTask = nil
        danmakuItems = []
        danmakuError = nil
        danmakuLoading = false
        danmakuLoadingItemID = nil
        loadedDanmakuItemID = nil
    }

    private func nextDanmakuWindowStart(
        _ batch: [DouyinDanmakuItem],
        previousStart: Int,
        end: Int
    ) -> Int {
        guard let lastOffset = batch.map(\.offset).max() else {
            return end
        }
        let covered = Int(lastOffset * 1_000)
        return max(
            previousStart + 5_000,
            min(end, covered + 500)
        )
    }

    @discardableResult
    func publishDanmaku(_ text: String, offset: Double) async -> Bool {
        guard let item = current, !danmakuPosting else { return false }
        guard client.isLoggedIn else {
            danmakuError = "请先登录抖音再发送弹幕"
            return false
        }
        danmakuPosting = true
        danmakuError = nil
        defer { danmakuPosting = false }
        do {
            let posted = try await client.publishDanmaku(
                text,
                on: item,
                offset: offset
            )
            danmakuItems.append(posted)
            danmakuItems.sort { $0.offset < $1.offset }
            loadedDanmakuItemID = item.id
            showToast("弹幕已发送")
            return true
        } catch {
            danmakuError = error.localizedDescription
            return false
        }
    }

    @discardableResult
    func publishComment(
        _ text: String,
        replyTo: String? = nil,
        replyToReplyID: String? = nil,
        insertAsTopLevel: Bool = true
    ) async -> Bool {
        guard let item = current, !commentsPosting else { return false }
        guard client.isLoggedIn else {
            commentError = "请先登录抖音再发表评论"
            return false
        }
        commentsPosting = true
        commentError = nil
        defer { commentsPosting = false }
        do {
            if let posted = try await client.publishComment(
                text,
                on: item,
                replyTo: replyTo,
                replyToReplyID: replyToReplyID
            ) {
                if insertAsTopLevel {
                    comments.insert(posted, at: 0)
                    rememberComments(commentMemoryKey(item.id))
                }
            } else {
                await loadComments()
            }
            showToast("评论已发表")
            return true
        } catch {
            commentError = error.localizedDescription
            return false
        }
    }

    func selectSearchScope(_ scope: DouyinSearchScope) {
        guard searchScope != scope else { return }
        searchScope = scope
        searchError = nil
    }

    func loadSelectedSearchScope() async {
        guard !searchKeyword.isEmpty else { return }
        guard !loadedSearchScopes.contains(searchScope) else { return }
        switch searchScope {
        case .general:
            await searchGeneral(searchKeyword)
        case .videos:
            await search(searchKeyword)
        case .users:
            await searchUsers(searchKeyword)
        case .live:
            await searchLive(searchKeyword)
        }
    }

    func searchGeneral(_ keyword: String) async {
        let keyword = keyword.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !keyword.isEmpty else { return }
        guard !(
            searchLoading
                && searchKeyword == keyword
                && searchScope == .general
        ) else {
            return
        }
        let generation = beginSearchRequest(keyword: keyword, scope: .general)
        defer { finishSearchRequest(generation) }
        if usesFixture {
            let users = TVDemoData.items.prefix(2).enumerated().map {
                index, item in
                DouyinSearchUser(
                    uid: item.author.uid ?? "fixture-general-\(index)",
                    secUid: item.author.secUid ?? "fixture-general-sec-\(index)",
                    name: item.author.name,
                    avatar: item.author.avatar,
                    signature: item.author.signature,
                    followers: item.author.followers,
                    ip: item.author.ip,
                    liveRoomID: nil
                )
            }
            var results = TVDemoData.items.filter {
                $0.desc.localizedCaseInsensitiveContains(keyword)
                    || $0.author.name.localizedCaseInsensitiveContains(keyword)
            }
            if results.isEmpty {
                results = Array(TVDemoData.items.prefix(3))
            }
            guard isCurrentSearchRequest(generation) else { return }
            generalSearchUsers = users
            searchResults = results
            loadedSearchScopes.insert(.general)
            rememberSearch(keyword)
            return
        }
        guard client.isLoggedIn else {
            searchError = "请先登录抖音再搜索"
            return
        }
        do {
            let page = try await client.search(keyword)
            guard isCurrentSearchRequest(generation) else { return }
            searchResults = page.items
            generalSearchUsers = page.users ?? []
            searchCursor = page.cursor
            searchHasMore = page.hasMore
            loadedSearchScopes.insert(.general)
            rememberSearch(keyword)
        } catch {
            guard isCurrentSearchRequest(generation) else { return }
            searchError = error.localizedDescription
        }
    }

    func search(_ keyword: String) async {
        let keyword = keyword.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !keyword.isEmpty else { return }
        guard !(
            searchLoading
                && searchKeyword == keyword
                && searchScope == .videos
        ) else {
            return
        }
        let generation = beginSearchRequest(keyword: keyword, scope: .videos)
        defer { finishSearchRequest(generation) }
        if usesFixture {
            var results = TVDemoData.items.filter {
                $0.desc.localizedCaseInsensitiveContains(keyword)
                    || $0.author.name.localizedCaseInsensitiveContains(keyword)
            }
            if results.isEmpty {
                results = Array(TVDemoData.items.prefix(3))
            }
            guard isCurrentSearchRequest(generation) else { return }
            searchVideoResults = results
            searchVideoHasMore = false
            loadedSearchScopes.insert(.videos)
            rememberSearch(keyword)
            return
        }
        guard client.isLoggedIn else {
            searchError = "请先登录抖音再搜索"
            return
        }
        do {
            let page = try await client.search(keyword)
            guard isCurrentSearchRequest(generation) else { return }
            searchVideoResults = page.items
            searchVideoCursor = page.cursor
            searchVideoHasMore = page.hasMore
            loadedSearchScopes.insert(.videos)
            rememberSearch(keyword)
        } catch {
            guard isCurrentSearchRequest(generation) else { return }
            searchError = error.localizedDescription
        }
    }

    func searchCurrentScope() async {
        guard !searchKeyword.isEmpty else { return }
        switch searchScope {
        case .general:
            await searchGeneral(searchKeyword)
        case .videos:
            await search(searchKeyword)
        case .users:
            await searchUsers(searchKeyword)
        case .live:
            await searchLive(searchKeyword)
        }
    }

    func searchUsers(_ keyword: String) async {
        let keyword = keyword.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !keyword.isEmpty else { return }
        guard !(
            searchLoading
                && searchKeyword == keyword
                && searchScope == .users
        ) else {
            return
        }
        let generation = beginSearchRequest(keyword: keyword, scope: .users)
        defer { finishSearchRequest(generation) }
        if usesFixture {
            let users = TVDemoData.items.map { item in
                DouyinSearchUser(
                    uid: item.author.uid ?? "fixture-user-\(item.id)",
                    secUid: item.author.secUid ?? "fixture-sec-\(item.id)",
                    name: item.author.name,
                    avatar: item.author.avatar,
                    signature: item.author.signature,
                    followers: item.author.followers,
                    ip: item.author.ip,
                    liveRoomID: nil
                )
            }
            guard isCurrentSearchRequest(generation) else { return }
            searchUsers = users
            loadedSearchScopes.insert(.users)
            rememberSearch(keyword)
            return
        }
        guard client.isLoggedIn else {
            searchError = "请先登录抖音再搜索"
            return
        }
        do {
            let page = try await client.searchUsers(keyword)
            guard isCurrentSearchRequest(generation) else { return }
            searchUsers = page.items
            searchUsersCursor = page.cursor
            searchUsersHasMore = page.hasMore
            loadedSearchScopes.insert(.users)
            rememberSearch(keyword)
        } catch {
            guard isCurrentSearchRequest(generation) else { return }
            searchError = error.localizedDescription
        }
    }

    func searchLive(_ keyword: String) async {
        let keyword = keyword.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !keyword.isEmpty else { return }
        guard !(
            searchLoading
                && searchKeyword == keyword
                && searchScope == .live
        ) else {
            return
        }
        let generation = beginSearchRequest(keyword: keyword, scope: .live)
        defer { finishSearchRequest(generation) }
        if usesFixture {
            guard isCurrentSearchRequest(generation) else { return }
            searchLiveRooms = Self.fixtureLiveRooms
            loadedSearchScopes.insert(.live)
            rememberSearch(keyword)
            return
        }
        guard client.isLoggedIn else {
            searchError = "请先登录抖音再搜索"
            return
        }
        do {
            let page = try await client.searchLive(keyword)
            guard isCurrentSearchRequest(generation) else { return }
            searchLiveRooms = page.items
            searchLiveCursor = page.cursor
            searchLiveHasMore = page.hasMore
            loadedSearchScopes.insert(.live)
            rememberSearch(keyword)
        } catch {
            guard isCurrentSearchRequest(generation) else { return }
            searchError = error.localizedDescription
        }
    }

    private func beginSearchRequest(
        keyword: String,
        scope: DouyinSearchScope
    ) -> Int {
        let startsNewQuery = searchKeyword != keyword
        searchRequestGeneration &+= 1
        searchRequestScope = cacheScope
        searchLoading = true
        searchError = nil
        searchKeyword = keyword
        searchScope = scope
        if startsNewQuery {
            loadedSearchScopes.removeAll()
            searchResults = []
            generalSearchUsers = []
            searchVideoResults = []
            searchUsers = []
            searchLiveRooms = []
        }
        switch scope {
        case .general:
            searchResults = []
            generalSearchUsers = []
            searchCursor = "0"
            searchHasMore = false
        case .videos:
            searchVideoResults = []
            searchVideoCursor = "0"
            searchVideoHasMore = false
        case .users:
            searchUsers = []
            searchUsersCursor = "0"
            searchUsersHasMore = false
        case .live:
            searchLiveRooms = []
            searchLiveCursor = "0"
            searchLiveHasMore = false
        }
        return searchRequestGeneration
    }

    private func finishSearchRequest(_ generation: Int) {
        guard
            generation == searchRequestGeneration,
            searchRequestScope == cacheScope
        else {
            return
        }
        searchLoading = false
    }

    private func isCurrentSearchRequest(_ generation: Int) -> Bool {
        generation == searchRequestGeneration
            && searchRequestScope == cacheScope
    }

    func loadMoreSearch() async {
        guard !usesFixture, !searchLoading, !searchKeyword.isEmpty else {
            return
        }
        let generation = searchRequestGeneration
        let scope = searchScope
        let keyword = searchKeyword
        searchLoading = true
        defer {
            if isCurrentSearchRequest(generation) {
                searchLoading = false
            }
        }
        do {
            switch scope {
            case .general:
                guard searchHasMore else { return }
                let requestedCursor = searchCursor
                let page = try await client.search(
                    keyword,
                    cursor: requestedCursor
                )
                guard isCurrentSearchRequest(generation) else { return }
                var existingItems = Set(searchResults.map(\.id))
                searchResults.append(
                    contentsOf: page.items.filter {
                        existingItems.insert($0.id).inserted
                    }
                )
                var existingUsers = Set(generalSearchUsers.map(\.id))
                generalSearchUsers.append(
                    contentsOf: (page.users ?? []).filter {
                        existingUsers.insert($0.id).inserted
                    }
                )
                searchCursor = page.cursor
                searchHasMore = page.hasMore
                    && page.cursor != requestedCursor
                    && (!page.items.isEmpty || page.users?.isEmpty == false)
            case .videos:
                guard searchVideoHasMore else { return }
                let requestedCursor = searchVideoCursor
                let page = try await client.search(
                    keyword,
                    cursor: requestedCursor
                )
                guard isCurrentSearchRequest(generation) else { return }
                var existing = Set(searchVideoResults.map(\.id))
                searchVideoResults.append(
                    contentsOf: page.items.filter {
                        existing.insert($0.id).inserted
                    }
                )
                searchVideoCursor = page.cursor
                searchVideoHasMore = page.hasMore
                    && page.cursor != requestedCursor
                    && !page.items.isEmpty
            case .users:
                guard searchUsersHasMore else { return }
                let requestedCursor = searchUsersCursor
                let page = try await client.searchUsers(
                    keyword,
                    cursor: requestedCursor
                )
                guard isCurrentSearchRequest(generation) else { return }
                var existing = Set(searchUsers.map(\.id))
                searchUsers.append(
                    contentsOf: page.items.filter {
                        existing.insert($0.id).inserted
                    }
                )
                searchUsersCursor = page.cursor
                searchUsersHasMore = page.hasMore
                    && page.cursor != requestedCursor
                    && !page.items.isEmpty
            case .live:
                guard searchLiveHasMore else { return }
                let requestedCursor = searchLiveCursor
                let page = try await client.searchLive(
                    keyword,
                    cursor: requestedCursor
                )
                guard isCurrentSearchRequest(generation) else { return }
                var existing = Set(searchLiveRooms.map(\.id))
                searchLiveRooms.append(
                    contentsOf: page.items.filter {
                        existing.insert($0.id).inserted
                    }
                )
                searchLiveCursor = page.cursor
                searchLiveHasMore = page.hasMore
                    && page.cursor != requestedCursor
                    && !page.items.isEmpty
            }
        } catch {
            guard isCurrentSearchRequest(generation), scope == searchScope else {
                return
            }
            searchError = error.localizedDescription
        }
    }

    func loadHotSearch(force: Bool = false) async {
        guard force || !hotSearchLoaded, !hotSearchLoading else { return }
        hotSearchLoading = true
        hotSearchError = nil
        defer {
            hotSearchLoading = false
            hotSearchLoaded = true
        }
        if usesFixture {
            let featuredWords = ["城市夜景", "海边日落", "深夜食堂", "工作室日常"]
            hotSearchWords = (1...40).map { position in
                DouyinHotSearchWord(
                    word: featuredWords.indices.contains(position - 1)
                        ? featuredWords[position - 1]
                        : "测试热榜话题 \(position)",
                    hot: max(120_000, 11_103_000 - position * 184_000),
                    position: position
                )
            }
            return
        }
        do {
            hotSearchWords = try await client.fetchHotSearch()
        } catch {
            hotSearchError = error.localizedDescription
        }
    }

    func loadSearchSuggestions(_ keyword: String) async {
        let keyword = keyword.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !keyword.isEmpty else {
            searchSuggestions = []
            searchSuggestionsLoading = false
            return
        }
        do {
            try await Task.sleep(for: .milliseconds(300))
        } catch {
            return
        }
        guard !Task.isCancelled else { return }
        searchSuggestionsLoading = true
        defer { searchSuggestionsLoading = false }
        if usesFixture {
            searchSuggestions = [keyword, "\(keyword) 风景", "\(keyword) 现场"]
            return
        }
        do {
            let suggestions = try await client.fetchSearchSuggestions(
                keyword
            )
            guard !Task.isCancelled else { return }
            searchSuggestions = suggestions
        } catch is CancellationError {
            return
        } catch {
            guard !Task.isCancelled else { return }
            searchSuggestions = []
        }
    }

    func playSearchResult(_ item: FeedItem) {
        let previousItem = current
        let previousItemCompleted = currentPlaybackCompleted(previousItem)
        selectedChannel = .recommended
        currentLiveRoom = nil
        let items = searchScope == .videos
            ? searchVideoResults
            : searchResults
        sequence = FeedSequencer(items: items, currentID: item.id)
        preserveSequenceOnNextRecommendationSelection = true
        loadPlayback(
            item,
            previousItem: previousItem,
            previousItemCompleted: previousItemCompleted
        )
        hidePlayerProgress()
    }

    func libraryItems(for kind: DouyinLibraryKind) -> [FeedItem] {
        libraryItems[kind] ?? []
    }

    func isLibraryLoading(_ kind: DouyinLibraryKind) -> Bool {
        libraryLoading.contains(kind)
    }

    func libraryError(for kind: DouyinLibraryKind) -> String? {
        libraryErrors[kind]
    }

    func libraryHasMore(_ kind: DouyinLibraryKind) -> Bool {
        libraryHasMore[kind] ?? false
    }

    func loadProfileLibraries(force: Bool = false) async {
        guard client.isLoggedIn else { return }
        if !force {
            restoreLibraryCache()
        }
        let kinds = DouyinLibraryKind.allCases
        var nextKind = 0
        await withTaskGroup(of: Void.self) { group in
            for _ in 0..<min(3, kinds.count) {
                let kind = kinds[nextKind]
                nextKind += 1
                group.addTask { @MainActor [weak self] in
                    await self?.loadLibrary(kind, reset: true)
                }
            }
            while await group.next() != nil, nextKind < kinds.count {
                let kind = kinds[nextKind]
                nextKind += 1
                group.addTask { @MainActor [weak self] in
                    await self?.loadLibrary(kind, reset: true)
                }
            }
        }
    }

    func loadAccountProfile() async {
        guard client.isLoggedIn, !accountProfileLoading else { return }
        let requestedScope = cacheScope
        accountProfileLoading = true
        defer { accountProfileLoading = false }
        if usesFixture {
            let profile = FeedUserProfile(
                name: "DouTV 测试账号",
                avatar: TVDemoData.items.first?.author.avatar,
                signature: "用于验证账号库、消息和收藏专题",
                secUid: "doutv-fixture-self-sec",
                uid: "doutv-fixture-self-uid",
                followers: 1_280,
                following: 96,
                likes: 35_600,
                works: 42,
                ip: "上海",
                cover: TVDemoData.items.first?.cover
            )
            accountProfile = profile
            persistAccountProfile(profile)
            return
        }
        do {
            let profile = try await client.fetchSelfProfile()
            guard
                requestedScope == cacheScope,
                client.isLoggedIn
            else {
                return
            }
            accountProfile = profile
            persistAccountProfile(profile)
        } catch {
            guard requestedScope == cacheScope else { return }
            if accountProfile == nil {
                showToast("账号资料更新失败：\(error.localizedDescription)")
            }
        }
    }

    func loadLibrary(
        _ kind: DouyinLibraryKind,
        reset: Bool = false
    ) async {
        guard client.isLoggedIn, !libraryLoading.contains(kind) else { return }
        if !reset,
           libraryCursors[kind] != nil,
           !libraryHasMore(kind) {
            return
        }
        libraryLoadCounts[kind, default: 0] += 1
        let requestedScope = cacheScope

        let cursor = reset ? "0" : (libraryCursors[kind] ?? "0")
        libraryLoading.insert(kind)
        libraryErrors[kind] = nil
        defer { libraryLoading.remove(kind) }

        if usesFixture {
            let all = FeedSequencer.uniquePlayable(TVDemoData.items)
            let offset = kind.rawValue.count % max(all.count, 1)
            let items = (0..<12).map { index -> FeedItem in
                let source = all[(index + offset) % all.count]
                return FeedItem(
                    id: "\(source.id)-\(kind.rawValue)-fixture-\(index)",
                    desc: source.desc,
                    width: source.width,
                    height: source.height,
                    duration: source.duration,
                    play: source.play,
                    cover: source.cover,
                    author: source.author,
                    stats: source.stats,
                    music: source.music,
                    isAd: source.isAd,
                    publishedAt: source.publishedAt,
                    userDigged: source.userDigged,
                    isCollect: source.isCollect,
                    gears: source.gears,
                    hashtags: source.hashtags
                )
            }
            let seeded = reset ? [] : libraryItems(for: kind)
            let merged = FeedSequencer.uniquePlayable(seeded + items)
            libraryItems[kind] = merged
            libraryCursors[kind] = "0"
            libraryHasMore[kind] = false
            persistLibraryRecord(
                kind,
                items: merged,
                cursor: "0",
                hasMore: false
            )
            return
        }

        do {
            var merged = reset ? [] : libraryItems(for: kind)
            var requestedCursor = cursor
            var lastNextCursor = cursor
            var lastPageHasMore = false
            var pagesFetched = 0
            var freshPlayableCount = 0

            while true {
                let page = try await client.fetchLibraryPage(
                    kind,
                    cursor: requestedCursor
                )
                guard
                    requestedScope == cacheScope,
                    client.isLoggedIn
                else {
                    return
                }
                pagesFetched += 1
                let playablePageItems = FeedSequencer.uniquePlayable(
                    page.items
                )
                let existingIDs = Set(merged.map(\.id))
                let freshOnPage = playablePageItems.filter {
                    !existingIDs.contains($0.id)
                }
                merged = FeedSequencer.uniquePlayable(
                    merged + playablePageItems
                )
                freshPlayableCount += freshOnPage.count

                let nextCursor = page.cursor ?? requestedCursor
                lastNextCursor = nextCursor
                lastPageHasMore = page.hasMore
                guard PlayablePageFillPolicy.shouldContinue(
                    pagesFetched: pagesFetched,
                    freshPlayableCount: freshOnPage.count,
                    pageHasMore: page.hasMore,
                    requestedCursor: requestedCursor,
                    nextCursor: nextCursor
                ) else {
                    break
                }
                requestedCursor = nextCursor
            }

            let hasMore = lastPageHasMore
                && lastNextCursor != requestedCursor
            libraryItems[kind] = merged
            libraryCursors[kind] = lastNextCursor
            libraryHasMore[kind] = hasMore
            if PlayablePageFillPolicy
                .reachedBudgetWithoutPlayableContent(
                    pagesFetched: pagesFetched,
                    freshPlayableCount: freshPlayableCount,
                    pageHasMore: lastPageHasMore,
                    requestedCursor: requestedCursor,
                    nextCursor: lastNextCursor
                ) {
                libraryErrors[kind] =
                    "连续 \(pagesFetched) 页未找到可播放作品，可继续重新加载"
            } else {
                libraryErrors[kind] = nil
            }
            persistLibraryRecord(
                kind,
                items: merged,
                cursor: lastNextCursor,
                hasMore: hasMore
            )
        } catch {
            guard requestedScope == cacheScope else { return }
            libraryErrors[kind] = error.localizedDescription
        }
    }

    @discardableResult
    func beginLibraryPlayback(
        _ item: FeedItem,
        kind: DouyinLibraryKind,
        externalRouteToken: TVRouteFocusToken? = nil
    ) -> Bool {
        let items = FeedSequencer.uniquePlayable(libraryItems(for: kind))
        return beginQueuePlayback(
            items: items,
            startID: item.id,
            source: .library(kind),
            externalRouteToken: externalRouteToken
        )
    }

    @discardableResult
    func beginCollectionPlayback(
        _ items: [FeedItem],
        startID: String,
        kind: DouyinCollectionKind,
        topicID: String,
        externalRouteToken: TVRouteFocusToken? = nil
    ) -> Bool {
        beginQueuePlayback(
            items: FeedSequencer.uniquePlayable(items),
            startID: startID,
            source: .collection(kind: kind, topicID: topicID),
            externalRouteToken: externalRouteToken
        )
    }

    @discardableResult
    private func beginQueuePlayback(
        items: [FeedItem],
        startID: String,
        source: QueuePlaybackSource,
        externalRouteToken: TVRouteFocusToken?
    ) -> Bool {
        guard
            let item = items.first(where: { $0.id == startID }),
            item.isPlayable,
            livePlaybackContext == nil,
            authorPlaybackContext == nil,
            detachedAuthorPlaybackSession == nil,
            queuePlaybackContext == nil
                || queuePlaybackContext?.source == source
        else {
            return false
        }
        let previousItem = current
        let previousItemCompleted = currentPlaybackCompleted(previousItem)
        if queuePlaybackSnapshot == nil {
            queuePlaybackSnapshot = QueuePlaybackSnapshot(
                sequence: sequence,
                selectedChannel: selectedChannel,
                currentTime: playback.currentTime,
                wasPlaying: playback.isPlaying,
                scope: cacheScope
            )
        }

        let next = FeedSequencer(items: items, currentID: startID)
        guard let selected = next.current else { return false }
        queuePlaybackTask?.cancel()
        queuePlaybackTask = nil
        queuePlaybackGeneration &+= 1
        queuePlaybackPendingAdvance = false
        queuePlaybackLoadingMore = false
        sequence = next
        selectedChannel = .recommended
        currentLiveRoom = nil
        preserveSequenceOnNextRecommendationSelection = false
        let existingContext = queuePlaybackContext
        let routeToken: TVRouteFocusToken
        let ownsModelRoute: Bool
        if let existingContext {
            routeToken = existingContext.routeToken
            ownsModelRoute = existingContext.ownsModelRoute
        } else if let externalRouteToken {
            routeToken = externalRouteToken
            ownsModelRoute = false
        } else {
            routeToken = pushFocusRoute(
                routeID: source.routeID,
                focusScopeID: source.focusScopeID,
                initialFocusControlID: "video"
            )
            ownsModelRoute = true
        }
        queuePlaybackContext = QueuePlaybackContext(
            source: source,
            sourceItemID: item.id,
            accountScope: cacheScope,
            routeToken: routeToken,
            ownsModelRoute: ownsModelRoute
        )
        liked.formUnion(
            next.items.filter { ($0.userDigged ?? 0) == 1 }.map(\.id)
        )
        collected.formUnion(
            next.items.filter { ($0.isCollect ?? 0) == 1 }.map(\.id)
        )
        feedPresentationActive = true
        loadPlayback(
            selected,
            previousItem: previousItem,
            previousItemCompleted: previousItemCompleted
        )
        hidePlayerProgress()
        requestMoreQueuePlayback(autoAdvance: false)
        return true
    }

    func endQueuePlayback() {
        guard let context = queuePlaybackContext else { return }
        let routeToken = activeRouteToken(for: context.routeToken.instanceID)
            ?? context.routeToken
        queuePlaybackTask?.cancel()
        queuePlaybackTask = nil
        queuePlaybackGeneration &+= 1
        queuePlaybackPendingAdvance = false
        queuePlaybackLoadingMore = false
        queuePlaybackContext = nil
        feedPresentationActive = false
        playback.cancelPreloading()
        if context.ownsModelRoute {
            popFocusRoute(routeToken)
        }

        guard let snapshot = queuePlaybackSnapshot else {
            hidePlayerProgress()
            return
        }
        queuePlaybackSnapshot = nil
        guard snapshot.scope == cacheScope else {
            selectedChannel = .recommended
            currentLiveRoom = nil
            sequence = FeedSequencer()
            playback.pause()
            playerState.playingDidChange(false)
            hidePlayerProgress()
            rebuildRecommendationAfterScopeLoss()
            return
        }
        selectedChannel = snapshot.selectedChannel
        currentLiveRoom = nil
        sequence = snapshot.sequence
        guard let item = sequence.current else {
            playback.pause()
            playerState.playingDidChange(false)
            hidePlayerProgress()
            return
        }
        loadPlayback(item, autoplay: false)
        if snapshot.currentTime > 0 {
            playback.seek(to: snapshot.currentTime)
        }
        playerState.playingDidChange(false)
        hidePlayerProgress()
    }

    private func advanceQueuePlayback(_ direction: FeedDirection) {
        guard let context = queuePlaybackContext else { return }
        guard context.accountScope == cacheScope else {
            showToast("账号已切换，请退出当前作品队列")
            return
        }
        let previousItem = current
        let previousItemCompleted = currentPlaybackCompleted(previousItem)
        var next = sequence
        guard let item = next.move(direction) else {
            if direction == .next,
               let libraryKind = context.source.libraryKind,
               libraryHasMore(libraryKind) {
                requestMoreQueuePlayback(autoAdvance: true)
            }
            return
        }
        guard item.id != current?.id else { return }
        sequence = next
        loadPlayback(
            item,
            revealingControls: false,
            reusePreparedItem: true,
            restartPreparedItem: direction == .previous,
            previousItem: previousItem,
            previousItemCompleted: previousItemCompleted
        )
        persistLikeState()
        if sequence.needsMore {
            requestMoreQueuePlayback(autoAdvance: false)
        }
    }

    private func requestMoreQueuePlayback(autoAdvance: Bool) {
        guard
            let context = queuePlaybackContext,
            let libraryKind = context.source.libraryKind,
            context.accountScope == cacheScope
        else {
            return
        }
        guard
            !queuePlaybackLoadingMore,
            libraryHasMore(libraryKind)
        else {
            if autoAdvance {
                queuePlaybackPendingAdvance = true
            }
            return
        }

        let generation = queuePlaybackGeneration
        let requestedBoundaryID = current?.id
        let requestedScope = cacheScope
        queuePlaybackPendingAdvance =
            queuePlaybackPendingAdvance || autoAdvance
        queuePlaybackLoadingMore = true
        queuePlaybackTask = Task { [weak self] in
            guard let self else { return }
            await self.loadLibrary(libraryKind)
            guard
                !Task.isCancelled,
                generation == self.queuePlaybackGeneration,
                self.queuePlaybackContext?.source == context.source,
                requestedScope == self.cacheScope
            else {
                return
            }

            var next = self.sequence
            let freshCount = next.append(
                self.libraryItems(for: libraryKind)
            )
            self.sequence = next
            let shouldAdvance =
                freshCount > 0
                && self.queuePlaybackPendingAdvance
                && self.current?.id == requestedBoundaryID
            self.queuePlaybackPendingAdvance = false
            self.queuePlaybackLoadingMore = false
            self.queuePlaybackTask = nil
            if shouldAdvance {
                self.advanceQueuePlayback(.next)
            } else if freshCount > 0 {
                self.playback.updateUpcoming(
                    self.upcomingPlaybackSources()
                )
                self.prefetchUpcomingMedia()
            } else if freshCount == 0,
                      self.libraryHasMore(libraryKind) {
                self.showToast(
                    "暂未找到新的可播放作品，可再次按向下键继续加载"
                )
            }
        }
    }

    private func refreshQueuePlaybackPage() async {
        guard
            let context = queuePlaybackContext,
            context.accountScope == cacheScope,
            !refreshing
        else {
            return
        }
        refreshing = true
        defer { refreshing = false }
        let currentID = current?.id
        switch context.source {
        case .library(let kind):
            await loadLibrary(kind, reset: true)
            guard
                queuePlaybackContext?.source == context.source
            else {
                return
            }
            var next = sequence
            next.append(libraryItems(for: kind))
            if let currentID {
                _ = next.select(id: currentID)
            }
            sequence = next
            playback.updateUpcoming(upcomingPlaybackSources())
            prefetchUpcomingMedia()
            requestMoreQueuePlayback(autoAdvance: false)
            showToast("内容库队列已刷新")
        case .collection(let kind, let topicID):
            do {
                let page = try await fetchCollectionVideos(
                    kind,
                    topicID: topicID
                )
                guard
                    queuePlaybackContext?.source == context.source
                else {
                    return
                }
                let items = FeedSequencer.uniquePlayable(page.items)
                guard let first = items.first else {
                    showToast("这个收藏\(kind.title)暂时没有可播放作品")
                    return
                }
                sequence = FeedSequencer(
                    items: items,
                    currentID: currentID ?? first.id
                )
                playback.updateUpcoming(upcomingPlaybackSources())
                prefetchUpcomingMedia()
                showToast("收藏队列已刷新")
            } catch {
                showToast(error.localizedDescription)
            }
        }
    }

    func fetchCollectionTopics(
        _ kind: DouyinCollectionKind,
        cursor: String = "0"
    ) async throws -> DouyinCollectionTopicPage {
        if usesFixture {
            let topics = TVDemoData.items.prefix(4).enumerated().map { index, item in
                DouyinCollectionTopic(
                    id: "\(kind.rawValue)-fixture-\(index)",
                    name: kind == .series
                        ? "短剧 \(index + 1)"
                        : (kind == .mix ? "合集 \(index + 1)" : "音乐 \(index + 1)"),
                    cover: item.cover,
                    author: item.author.name,
                    episodes: kind == .music ? 0 : index + 3,
                    duration: kind == .music ? 30 : 0
                )
            }
            return DouyinCollectionTopicPage(
                status: 200,
                items: topics,
                cursor: "0",
                hasMore: false,
                message: nil
            )
        }
        return try await client.fetchCollectionTopics(kind, cursor: cursor)
    }

    func fetchCollectionVideos(
        _ kind: DouyinCollectionKind,
        topicID: String,
        cursor: String = "0"
    ) async throws -> FeedPage {
        if usesFixture {
            return FeedPage(
                status: 200,
                items: TVDemoData.items,
                hasMore: false,
                cursor: "0"
            )
        }
        return try await client.fetchCollectionVideos(
            kind,
            topicID: topicID,
            cursor: cursor
        )
    }

    func clearSearchHistory() {
        searchHistory = []
        UserDefaults.standard.removeObject(forKey: "doutv.search_history")
    }

    @discardableResult
    private func loadFollowing(reset: Bool) async -> Bool {
        guard
            selectedChannel == .following,
            authorPlaybackContext == nil,
            queuePlaybackContext == nil,
            livePlaybackContext == nil
        else {
            return false
        }
        if !reset, !followHasMore {
            return false
        }
        guard !followingPageLoading else { return false }
        followRequestGeneration &+= 1
        let generation = followRequestGeneration
        let hadFollowingQueue = followingSequence?.current != nil
        let requestedCursor = reset ? "0" : followCursor

        let showsInitialLoading = reset && !hadFollowingQueue
        followingPageLoading = true
        channelLoading = showsInitialLoading
        channelMessage = nil
        defer {
            if generation == followRequestGeneration {
                followingPageLoading = false
                channelLoading = false
            }
        }

        do {
            let page = try await client.fetchFollowing(
                cursor: requestedCursor
            )
            guard
                generation == followRequestGeneration,
                selectedChannel == .following,
                authorPlaybackContext == nil,
                queuePlaybackContext == nil,
                livePlaybackContext == nil
            else {
                return false
            }
            let currentIDBeforeMerge = sequence.currentID
            var next = reset ? FeedSequencer() : sequence
            let freshCount = next.append(
                FeedSequencer.uniquePlayable(page.items)
            )
            let nextCursor = page.cursor
            let pageHasMore = FollowingFeedPolicy.hasMore(
                requestedCursor: requestedCursor,
                nextCursor: page.cursor,
                pageItemCount: page.items.count,
                serverHasMore: page.hasMore
            )
            if reset,
               let currentIDBeforeMerge,
               next.select(id: currentIDBeforeMerge) {
                // Keep the current followed work when it survives refresh.
            }
            guard next.current != nil else {
                channelMessage = "关注的人暂时没有新作品"
                followHasMore = false
                return false
            }
            sequence = next
            followingSequence = next
            liked.formUnion(
                next.items
                    .filter { ($0.userDigged ?? 0) == 1 }
                    .map(\.id)
            )
            collected.formUnion(
                next.items
                    .filter { ($0.isCollect ?? 0) == 1 }
                    .map(\.id)
            )
            followRecoveryItems = next.items
            followRecoveryCurrentID = next.currentID
            followRecoveryScope = cacheScope
            followCursor = nextCursor
            followHasMore = pageHasMore
            if next.currentID != currentIDBeforeMerge {
                if let item = sequence.current {
                    loadPlayback(item)
                }
                hidePlayerProgress()
            } else if freshCount > 0 {
                playback.updateUpcoming(upcomingPlaybackSources())
                prefetchUpcomingMedia()
            }
            if showsInitialLoading, pageHasMore {
                Task { [weak self] in
                    _ = await self?.loadFollowing(reset: false)
                }
            }
            return true
        } catch {
            guard
                generation == followRequestGeneration,
                selectedChannel == .following,
                authorPlaybackContext == nil,
                queuePlaybackContext == nil,
                livePlaybackContext == nil
            else {
                return false
            }
            if !reset || hadFollowingQueue {
                if !reset {
                    followHasMore = false
                }
                channelMessage = nil
                showToast(
                    reset
                        ? "关注流刷新失败，继续显示当前作品"
                        : "关注流分页失败，继续显示当前作品"
                )
                return false
            }
            if followRecoveryScope == cacheScope,
               let recoveredID = followRecoveryCurrentID,
               followRecoveryItems.contains(where: {
                   $0.id == recoveredID
               }) {
                var recovered = FeedSequencer(
                    items: followRecoveryItems,
                    currentID: recoveredID
                )
                recovered.select(id: recoveredID)
                sequence = recovered
                followingSequence = recovered
                channelMessage = nil
                if let item = recovered.current {
                    loadPlayback(item)
                }
                hidePlayerProgress()
                showToast("关注流刷新失败，继续显示上次内容")
                return false
            }
            channelMessage = error.localizedDescription
            hidePlayerProgress()
            return false
        }
    }

    private func resetFollowingFeedState() {
        followingSequence = nil
        followCursor = "0"
        followHasMore = false
        followRecoveryItems = []
        followRecoveryCurrentID = nil
        followRecoveryScope = ""
        followRequestGeneration &+= 1
        followingPageLoading = false
        channelLoading = false
    }

    private func fetchLiveWithRecovery() async throws -> DouyinLivePage {
        do {
            return try await client.fetchLive()
        } catch {
            guard !Task.isCancelled else { throw error }
            await client.reload()
            return try await client.fetchLive()
        }
    }

    func loadLiveRooms(reset: Bool = false) async {
        guard !liveRoomsLoading else { return }
        if liveRoomsLoaded, !reset { return }
        liveRoomsLoading = true
        channelMessage = nil
        async let followedLoad: Void = loadFollowedLiveRooms(reset: reset)
        if usesFixture,
           let rawDelay = ProcessInfo.processInfo.environment[
               "DOUTV_UI_LIVE_LOAD_DELAY_MS"
           ],
           let delay = UInt64(rawDelay) {
            try? await Task.sleep(for: .milliseconds(delay))
        }
        if reset {
            liveRoomsLoaded = false
        }
        defer { liveRoomsLoading = false }
        if usesFixture {
            liveRooms = Self.fixtureLiveRooms
            liveRoomsLoaded = true
            _ = await followedLoad
            if let currentLiveRoom, !liveRooms.contains(currentLiveRoom) {
                self.currentLiveRoom = nil
            }
            return
        }
        do {
            let page = try await fetchLiveWithRecovery()
            liveRooms = page.items
            liveRoomsLoaded = true
            if let currentLiveRoom, !liveRooms.contains(currentLiveRoom) {
                self.currentLiveRoom = nil
            }
            _ = await followedLoad
            guard liveRooms.contains(where: { $0.bestHLS != nil }) else {
                channelMessage = "暂时没有可播放的直播"
                return
            }
        } catch {
            _ = await followedLoad
            channelMessage = error.localizedDescription
        }
    }

    private func loadFollowedLiveRooms(reset: Bool) async {
        guard client.isLoggedIn else {
            followedLiveRooms = []
            followedLiveLoaded = false
            return
        }
        let requestedScope = cacheScope
        guard reset || !followedLiveLoaded else { return }
        guard !followedLiveLoading else { return }
        followedLiveLoading = true
        defer { followedLiveLoading = false }
        if usesFixture {
            followedLiveRooms = Array(Self.fixtureLiveRooms.prefix(2))
            followedLiveLoaded = true
            return
        }
        do {
            let rooms = try await client.fetchFollowedLiveRooms().items
            guard
                requestedScope == cacheScope,
                client.isLoggedIn
            else {
                return
            }
            followedLiveRooms = rooms
            followedLiveLoaded = true
        } catch {
            guard requestedScope == cacheScope else { return }
            followedLiveLoaded = !followedLiveRooms.isEmpty
        }
    }

    @discardableResult
    func playLive(
        _ room: DouyinLiveRoom,
        externalRouteToken: TVRouteFocusToken? = nil
    ) -> Bool {
        guard room.bestHLS != nil else { return false }
        if livePlaybackContext == nil {
            guard
                queuePlaybackContext == nil,
                authorPlaybackContext == nil,
                detachedAuthorPlaybackSession == nil
            else {
                return false
            }
            let routeToken: TVRouteFocusToken
            let ownsModelRoute: Bool
            if let externalRouteToken {
                routeToken = externalRouteToken
                ownsModelRoute = false
            } else {
                routeToken = pushFocusRoute(
                    routeID: "route.live.playback.page",
                    focusScopeID: "live.playback.page.focus",
                    initialFocusControlID: "player"
                )
                ownsModelRoute = true
            }
            livePlaybackContext = LivePlaybackContext(
                initialRoom: room,
                routeToken: routeToken,
                ownsModelRoute: ownsModelRoute
            )
        }
        selectedChannel = .live
        currentLiveRoom = room
        prepareLiveChat(for: room)
        playback.loadLive(
            room,
            preferredQualityKey: liveQualityKey
        )
        playback.setMuted(isMuted)
        playback.setRate(1)
        playerState.playingDidChange(true, revealingControls: false)
        playerState.apply(.hideControls)
        liveUpgradeTask?.cancel()
        scheduleLiveNeighborPrefetch(after: room)
        if usesFixture,
           ProcessInfo.processInfo.environment[
               "DOUTV_UI_LIVE_PLAYBACK_ERROR"
           ] == "1" {
            playback.presentSimulatedPlaybackFailureForUITests(
                "测试直播暂时无法播放"
            )
            return true
        }
        if usesFixture,
           ProcessInfo.processInfo.environment[
               "DOUTV_UI_LIVE_READY_BUFFERING"
           ] == "1" {
            playback.presentSimulatedBufferingForUITests()
        }
        liveUpgradeTask = Task { [weak self] in
            guard let self,
                  let upgraded = await DouyinLiveStreamResolver.shared.resolve(room) else {
                return
            }
            guard !Task.isCancelled, self.currentLiveRoom?.id == room.id else { return }
            self.currentLiveRoom = upgraded
            self.liveRooms = self.liveRooms.map {
                $0.id == upgraded.id ? upgraded : $0
            }
            self.followedLiveRooms = self.followedLiveRooms.map {
                $0.id == upgraded.id ? upgraded : $0
            }
            guard
                !self.playback.hasPlaybackProgress
                    || self.playback.playbackError != nil,
                upgraded.bestHLS != room.bestHLS
                    || self.playback.playbackError != nil
            else {
                return
            }
            let shouldPlay = self.playback.isPlaying
            self.playback.loadLive(
                upgraded,
                autoplay: shouldPlay,
                preferredQualityKey: self.liveQualityKey
            )
            self.playback.setMuted(self.isMuted)
            self.playback.setRate(1)
            self.playerState.playingDidChange(
                shouldPlay,
                revealingControls: false
            )
        }
        return true
    }

    func endLivePlayback() {
        guard let context = livePlaybackContext else { return }
        stopLiveForBrowser()
        livePlaybackContext = nil
        if context.ownsModelRoute {
            let routeToken =
                activeRouteToken(for: context.routeToken.instanceID)
                ?? context.routeToken
            popFocusRoute(routeToken)
        }
    }

    func stopLiveForBrowser() {
        TVLiveWarmController.shared.release(reason: "leave-player")
        liveNeighborPrefetchTask?.cancel()
        liveNeighborPrefetchTask = nil
        liveUpgradeTask?.cancel()
        liveUpgradeTask = nil
        stopLiveChat()
        playback.pause()
        playerState.playingDidChange(false, revealingControls: false)
        hideControlsTask?.cancel()
        playerState.dismissControls()
    }

    private func scheduleLiveNeighborPrefetch(after room: DouyinLiveRoom) {
        liveNeighborPrefetchTask?.cancel()
        liveNeighborPrefetchTask = nil
        guard
            !usesFixture,
            let nextIndex = LivePreloadWindow.nextRoomIndex(
                currentID: room.id,
                roomIDs: liveRooms.map(\.id)
            )
        else {
            TVLiveWarmController.shared.release(reason: "no-neighbor")
            return
        }
        let next = liveRooms[nextIndex]
        guard !next.webRID.isEmpty else {
            TVLiveWarmController.shared.release(reason: "no-web-rid")
            return
        }
        updateLiveWarmWindow(after: room)
        liveNeighborPrefetchTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(650))
            guard !Task.isCancelled, let self else { return }
            guard
                self.currentLiveRoom?.id == room.id,
                let upgraded = await DouyinLiveStreamResolver.shared.resolve(next)
            else {
                return
            }
            guard
                !Task.isCancelled,
                self.currentLiveRoom?.id == room.id
            else {
                return
            }
            self.liveRooms = self.liveRooms.map {
                $0.id == upgraded.id ? upgraded : $0
            }
            self.followedLiveRooms = self.followedLiveRooms.map {
                $0.id == upgraded.id ? upgraded : $0
            }
            self.updateLiveWarmWindow(after: room)
            self.liveNeighborPrefetchTask = nil
        }
    }

    private func updateLiveWarmWindow(after room: DouyinLiveRoom) {
        guard
            currentLiveRoom?.id == room.id,
            let nextIndex = LivePreloadWindow.nextRoomIndex(
                currentID: room.id,
                roomIDs: liveRooms.map(\.id)
            )
        else {
            TVLiveWarmController.shared.release(reason: "no-neighbor")
            return
        }
        let current = room
        let next = liveRooms[nextIndex]
        guard current.bestHLS != nil, next.bestHLS != nil else {
            TVLiveWarmController.shared.release(
                reason: "neighbor-unresolved"
            )
            return
        }
        TVLiveWarmController.shared.update(
            current: current,
            next: next,
            preferredQualityKey: liveQualityKey
        )
    }

    func seekToLiveEdge() {
        playback.seekToLiveEdge()
        playerState.apply(.revealControls)
    }

    func beginInteractiveProgressScrub() {
        playback.beginInteractiveScrub()
    }

    func previewProgressSeek(to targetTime: Double) {
        playback.previewSeek(to: targetTime)
    }

    func commitInteractiveProgressScrub(to targetTime: Double) {
        playback.commitInteractiveScrub(to: targetTime)
    }

    func cancelInteractiveProgressScrub() {
        playback.cancelInteractiveScrub()
    }

    func prepareLiveChat(for room: DouyinLiveRoom, force: Bool = false) {
        let roomID = room.id
        if !force,
           liveChatRoomID == roomID,
           liveChatTask != nil || liveChatLoading || !liveChatMessages.isEmpty {
            return
        }
        liveChatTask?.cancel()
        liveChatTask = nil
        liveChatRoomID = roomID
        liveChatError = nil
        if usesFixture {
            liveChatMessages = Self.fixtureLiveMessages
            liveChatLoading = false
            return
        }

        liveChatMessages = []
        liveChatLoading = true
        liveChatTask = Task { [weak self] in
            guard let self else { return }
            while !Task.isCancelled {
                do {
                    let batch = try await self.client.fetchLiveChatMessages(
                        in: room
                    )
                    guard
                        !Task.isCancelled,
                        self.liveChatRoomID == roomID
                    else {
                        return
                    }
                    self.mergeLiveChat(batch)
                    self.liveChatLoading = false
                    self.liveChatError = nil
                    try await Task.sleep(for: .seconds(1))
                } catch {
                    guard
                        !Task.isCancelled,
                        self.liveChatRoomID == roomID
                    else {
                        return
                    }
                    if self.liveChatMessages.isEmpty {
                        self.liveChatLoading = false
                        self.liveChatError = error.localizedDescription
                    }
                    try? await Task.sleep(for: .seconds(2))
                }
            }
        }
    }

    func stopLiveChat(clear: Bool = true) {
        liveChatTask?.cancel()
        liveChatTask = nil
        liveChatRoomID = nil
        liveChatLoading = false
        guard clear else { return }
        liveChatMessages = []
        liveChatError = nil
    }

    private func mergeLiveChat(_ batch: [DouyinLiveChatSeed]) {
        guard !batch.isEmpty else { return }
        var seen = Set(liveChatMessages.map(\.id))
        liveChatMessages.append(
            contentsOf: batch.compactMap { seed in
                let id = "live-\(seed.id)"
                guard seen.insert(id).inserted else { return nil }
                return LiveChatMessage(
                    id: id,
                    author: seed.author.isEmpty ? "直播" : seed.author,
                    text: seed.text
                )
            }
        )
        if liveChatMessages.count > 200 {
            liveChatMessages.removeFirst(liveChatMessages.count - 200)
        }
    }

    @discardableResult
    func sendLiveChatMessage(_ text: String, in room: DouyinLiveRoom) async -> Bool {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, !liveChatPosting else { return false }
        guard isLoggedIn else {
            liveChatError = "直播发言需要先登录抖音"
            return false
        }
        liveChatPosting = true
        liveChatError = nil
        defer { liveChatPosting = false }
        if !usesFixture {
            do {
                try await client.publishLiveChat(text, in: room)
            } catch {
                liveChatError = error.localizedDescription
                return false
            }
        }
        liveChatMessages.append(
            LiveChatMessage(
                id: "local-\(UUID().uuidString)",
                author: isLoggedIn ? "我" : "客厅观众",
                text: text,
                isOwn: true
            )
        )
        if liveChatMessages.count > 200 {
            liveChatMessages.removeFirst(liveChatMessages.count - 200)
        }
        showToast("已发送到直播间")
        return true
    }

    func advanceLive(_ direction: FeedDirection) {
        guard liveRooms.count > 1, let room = currentLiveRoom,
              let index = liveRooms.firstIndex(of: room) else { return }
        let delta = direction == .next ? 1 : -1
        let next = (index + delta + liveRooms.count) % liveRooms.count
        playLive(liveRooms[next])
    }

    func showPlayerProgress(
        autoHide: Bool = true,
        pausingPlayback: Bool = false
    ) {
        progressAutoHideSuspended = false
        if pausingPlayback {
            if feedPresentationActive {
                captureFeedPlaybackCheckpoint(
                    for: selectedChannel,
                    wasPlayingOverride: false
                )
            }
            playback.pause()
            playerState.apply(.revealControlsPausingPlayback)
        } else {
            playerState.apply(.revealControls)
        }
        playback.showTransport()
        scheduleProgressAutoHide(autoHide: autoHide)
    }

    func hidePlayerProgress() {
        progressAutoHideTask?.cancel()
        progressAutoHideTask = nil
        progressAutoHideSuspended = false
        playback.hideTransport()
        playerState.dismissControls()
    }

    func playerProgressInteractionDidBegin() {
        progressAutoHideSuspended = true
        progressAutoHideTask?.cancel()
        progressAutoHideTask = nil
    }

    func playerProgressInteractionDidEnd() {
        progressAutoHideSuspended = false
        scheduleProgressAutoHide()
    }

    func playerProgressUserInteracted() {
        guard
            playerState.progressVisible,
            !playback.isTransportBusy
        else {
            return
        }
        scheduleProgressAutoHide()
    }

    private func scheduleProgressAutoHide(autoHide: Bool = true) {
        progressAutoHideTask?.cancel()
        progressAutoHideTask = nil
        guard
            autoHide,
            playerState.progressVisible,
            playback.isPlaying,
            !playback.isTransportBusy,
            !progressAutoHideSuspended
        else {
            return
        }
        let delay = progressAutoHideDelay
        progressAutoHideTask = Task { [weak self] in
            try? await Task.sleep(for: delay)
            guard
                let self,
                !Task.isCancelled,
                ShortsProgressTiming.shouldAutoHide(
                    isPlaying: self.playback.isPlaying,
                    isInteracting: self.progressAutoHideSuspended,
                    hasPresentedOverlay: false
                ),
                self.playerState.progressVisible
            else {
                return
            }
            self.progressAutoHideRequest &+= 1
        }
    }

    func revealControls(autoHide: Bool = true) {
        playerState.apply(.revealControls)
        scheduleControlHide(autoHide: autoHide)
    }

    func userInteracted() {
        guard playerState.controlsVisible else { return }
        scheduleControlHide()
    }

    func registerPlaybackInteraction() {
        guard playerState.controlsVisible else { return }
        scheduleControlHide()
    }

    private func scheduleControlHide(autoHide: Bool = true) {
        hideControlsTask?.cancel()
        guard autoHide, playback.isPlaying else { return }
        hideControlsTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(5))
            guard !Task.isCancelled else { return }
            self?.playerState.apply(.hideControls)
        }
    }

    func hideControls() {
        hideControlsTask?.cancel()
        playerState.apply(.hideControls)
    }

    func dismissControls() {
        hideControlsTask?.cancel()
        progressAutoHideTask?.cancel()
        progressAutoHideTask = nil
        progressAutoHideSuspended = false
        playerState.dismissControls()
    }

    func pauseForInactivity() {
        if let detachedAuthorPlaybackSession {
            detachedAuthorPlaybackSession.pauseForInactivity()
            return
        }
        if feedPresentationActive {
            captureFeedPlaybackCheckpoint(for: selectedChannel)
        }
        recommendationSeenHistory.flush()
        cancelUpcomingMediaPrefetch()
        playback.pause()
        playback.cancelPreloading()
        playerState.playingDidChange(false)
        hidePlayerProgress()
    }

    func beginCover() {
        presentationCoverDepth += 1
        cancelUpcomingMediaPrefetch()
        playback.pause()
        playback.cancelPreloading()
        playerState.playingDidChange(false)
        hidePlayerProgress()
    }

    func endCover() {
        guard presentationCoverDepth > 0 else { return }
        presentationCoverDepth -= 1
        let needsRootFeedReload =
            presentationCoverDepth == 0
            && detachedAuthorPlaybackSession == nil
            && rootFeedReloadPendingAfterCover
        if needsRootFeedReload {
            rootFeedReloadPendingAfterCover = false
            playback.pause()
            playerState.playingDidChange(false)
        }
        if presentationCoverDepth == 0 {
            resumeIfNeeded()
        }
        if needsRootFeedReload {
            if selectedChannel == .following,
               !client.isLoggedIn {
                channelMessage = "关注流需要先登录抖音"
            } else {
                Task { [weak self] in
                    await self?.reloadFeedAfterLogin()
                }
            }
        }
    }

    func resumeIfNeeded() {
        if let detachedAuthorPlaybackSession {
            detachedAuthorPlaybackSession.resumeIfNeeded()
            return
        }
        guard
            feedPresentationActive,
            selectedChannel == .recommended
                || selectedChannel == .following,
            channelMessage == nil
        else {
            return
        }
        playback.updateUpcoming(upcomingPlaybackSources())
        prefetchUpcomingMedia()
    }

    func setFeedPresentationActive(_ active: Bool) {
        if feedPresentationActive, !active {
            captureFeedPlaybackCheckpoint(
                for: selectedChannel,
                wasPlayingOverride: false
            )
        }
        feedPresentationActive = active
        if active {
            scheduleLiveMetadataPrewarm()
        } else {
            playback.pause()
            playback.cancelPreloading()
            cancelUpcomingMediaPrefetch()
            playerState.playingDidChange(false)
            hidePlayerProgress()
            liveMetadataPrewarmTask?.cancel()
            liveMetadataPrewarmTask = nil
        }
    }

    func showToast(_ message: String) {
        toastTask?.cancel()
        toast = message
        toastTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(2.4))
            guard !Task.isCancelled else { return }
            if self?.toast == message {
                self?.toast = nil
            }
        }
    }

    private func loadRemoteFeed(
        isRefresh: Bool,
        autoplay: Bool = true
    ) async {
        guard !loading else { return }
        recommendationRequestGeneration &+= 1
        let generation = recommendationRequestGeneration
        let requestedScope = cacheScope
        loading = true
        errorMessage = nil
        defer {
            loading = false
            initialLoadFinished = true
        }
        do {
            let hadCurrentItem = sequence.current != nil
            let excludedIDs = Set(sequence.items.map(\.id))
            var appliedProgressively = false
            let items = try await freshRecommendationBatch(
                targetCount: RecommendationFeedPolicy.targetQueueAhead,
                excluding: excludedIDs,
                generation: generation,
                onFreshItems: isRefresh || hadCurrentItem
                    ? nil
                    : { [weak self] fresh in
                        guard
                            let self,
                            generation == self.recommendationRequestGeneration,
                            self.selectedChannel == .recommended,
                            requestedScope == self.cacheScope,
                            self.authorPlaybackContext == nil,
                            self.queuePlaybackContext == nil,
                            self.livePlaybackContext == nil
                        else {
                            return
                        }
                        var next = self.sequence
                        guard next.append(fresh) > 0 else { return }
                        self.sequence = next
                        self.liked.formUnion(
                            fresh
                                .filter { ($0.userDigged ?? 0) == 1 }
                                .map(\.id)
                        )
                        self.collected.formUnion(
                            fresh
                                .filter { ($0.isCollect ?? 0) == 1 }
                                .map(\.id)
                        )
                        self.initialLoadFinished = true
                        if !appliedProgressively,
                           let item = next.current {
                            appliedProgressively = true
                            self.loadPlayback(
                                item,
                                autoplay: autoplay,
                                revealingControls: false
                            )
                            self.hidePlayerProgress()
                        }
                    }
            )
            guard
                generation == recommendationRequestGeneration,
                selectedChannel == .recommended,
                requestedScope == cacheScope,
                authorPlaybackContext == nil,
                queuePlaybackContext == nil,
                livePlaybackContext == nil
            else {
                return
            }
            if appliedProgressively {
                var next = sequence
                next.append(items)
                sequence = next
            } else if isRefresh || !hadCurrentItem {
                applyInitialItems(items, autoplay: autoplay)
            } else {
                var next = sequence
                let freshCount = next.append(items)
                sequence = next
                if freshCount > 0 {
                    playback.updateUpcoming(upcomingPlaybackSources())
                    prefetchUpcomingMedia()
                }
            }
            persistStartupSnapshot()
            if isRefresh { showToast("推荐已刷新") }
        } catch is CancellationError {
            return
        } catch {
            guard
                generation == recommendationRequestGeneration,
                selectedChannel == .recommended,
                requestedScope == cacheScope,
                authorPlaybackContext == nil,
                queuePlaybackContext == nil,
                livePlaybackContext == nil
            else {
                return
            }
            if sequence.current == nil {
                errorMessage = error.localizedDescription
            } else {
                errorMessage = nil
                showToast(
                    isRefresh
                        ? error.localizedDescription
                        : "推荐补载失败，继续显示最近内容"
                )
            }
        }
    }

    private func loadMore() async {
        guard
            selectedChannel == .recommended,
            authorPlaybackContext == nil,
            queuePlaybackContext == nil,
            livePlaybackContext == nil,
            !usesFixture,
            !loading,
            sequence.needsMore(
                threshold: RecommendationFeedPolicy.targetQueueAhead
            )
        else {
            return
        }
        let generation = recommendationRequestGeneration
        let requestedScope = cacheScope
        loading = true
        defer { loading = false }
        do {
            let excludedIDs = Set(sequence.items.map(\.id))
            let items = try await freshRecommendationBatch(
                targetCount: RecommendationFeedPolicy.targetQueueAhead,
                excluding: excludedIDs,
                generation: generation
            )
            guard
                generation == recommendationRequestGeneration,
                selectedChannel == .recommended,
                requestedScope == cacheScope,
                authorPlaybackContext == nil,
                queuePlaybackContext == nil,
                livePlaybackContext == nil
            else {
                return
            }
            var next = sequence
            let freshCount = next.append(items)
            guard freshCount > 0 else {
                showToast("暂时没有新的推荐")
                return
            }
            sequence = next
            playback.updateUpcoming(upcomingPlaybackSources())
            prefetchUpcomingMedia()
        } catch is CancellationError {
            return
        } catch {
            guard
                generation == recommendationRequestGeneration,
                selectedChannel == .recommended,
                requestedScope == cacheScope,
                authorPlaybackContext == nil,
                queuePlaybackContext == nil,
                livePlaybackContext == nil
            else {
                return
            }
            showToast(error.localizedDescription)
        }
    }

    private func freshRecommendationBatch(
        targetCount: Int,
        excluding excludedIDs: Set<String>,
        generation: Int,
        onFreshItems: (([FeedItem]) -> Void)? = nil
    ) async throws -> [FeedItem] {
        var excludedIDs = excludedIDs
        var collected: [FeedItem] = []
        var pagesFetched = 0
        var consecutivePagesWithoutFreshItems = 0

        while true {
            guard
                !Task.isCancelled,
                generation == recommendationRequestGeneration,
                selectedChannel == .recommended,
                authorPlaybackContext == nil,
                queuePlaybackContext == nil,
                livePlaybackContext == nil
            else {
                throw CancellationError()
            }
            let page = try await client.fetchFeed()
            guard
                !Task.isCancelled,
                generation == recommendationRequestGeneration,
                selectedChannel == .recommended,
                authorPlaybackContext == nil,
                queuePlaybackContext == nil,
                livePlaybackContext == nil
            else {
                throw CancellationError()
            }
            pagesFetched += 1
            let eligible = RecommendationFeedPolicy.eligible(
                preferredFeedItems(page.items),
                excluding: excludedIDs
            )
            var freshOnPage: [FeedItem] = []
            for item in eligible
            where !recommendationSeenHistory.contains(item.id) {
                excludedIDs.insert(item.id)
                freshOnPage.append(item)
            }
            collected.append(contentsOf: freshOnPage)
            if !freshOnPage.isEmpty {
                onFreshItems?(freshOnPage)
            }
            consecutivePagesWithoutFreshItems =
                freshOnPage.isEmpty
                ? consecutivePagesWithoutFreshItems + 1
                : 0

            guard RecommendationFeedPolicy.shouldContinueFetching(
                pagesFetched: pagesFetched,
                collectedCount: collected.count,
                targetCount: targetCount,
                pageItemCount: page.items.count,
                pageHasMore: page.hasMore,
                consecutivePagesWithoutFreshItems:
                    consecutivePagesWithoutFreshItems
            ) else {
                break
            }
        }

        guard !collected.isEmpty else {
            throw DouyinClientError.emptyFeed("暂时没有新的推荐")
        }
        return collected
    }

    private static func item(
        _ item: FeedItem,
        belongsTo author: FeedAuthor
    ) -> Bool {
        if let expected = author.secUid, !expected.isEmpty {
            return item.author.secUid == expected
        }
        if let expected = author.uid, !expected.isEmpty {
            return item.author.uid == expected
        }
        return item.author.name == author.name
    }

    private func reloadFeedAfterLogin() async {
        guard
            feedPresentationActive,
            presentationCoverDepth == 0,
            authorPlaybackContext == nil,
            queuePlaybackContext == nil,
            livePlaybackContext == nil
        else {
            return
        }
        if selectedChannel == .following {
            await loadFollowing(reset: true)
        } else if selectedChannel == .recommended {
            await refresh()
        }
    }

    private func rebuildRecommendationAfterScopeLoss() {
        Task { [weak self] in
            guard let self else { return }
            guard
                self.selectedChannel == .recommended,
                self.authorPlaybackContext == nil,
                self.queuePlaybackContext == nil,
                self.livePlaybackContext == nil
            else {
                return
            }
            while self.loading || self.refreshing {
                do {
                    try await Task.sleep(for: .milliseconds(50))
                } catch {
                    return
                }
            }
            guard
                self.selectedChannel == .recommended,
                self.authorPlaybackContext == nil,
                self.queuePlaybackContext == nil,
                self.livePlaybackContext == nil
            else {
                return
            }
            await self.client.reload()
            await self.loadRemoteFeed(
                isRefresh: false,
                autoplay: false
            )
        }
    }

    private func applyInitialItems(
        _ items: [FeedItem],
        autoplay: Bool = true
    ) {
        let filteredItems = preferredFeedItems(items)
        sequence = FeedSequencer(items: filteredItems)
        liked = Set(filteredItems.filter { ($0.userDigged ?? 0) == 1 }.map(\.id))
        collected = Set(filteredItems.filter { ($0.isCollect ?? 0) == 1 }.map(\.id))
        guard let item = sequence.current else {
            playback.load(
                FeedItem(id: "", desc: "", width: 0, height: 0, duration: 0, author: FeedAuthor(name: ""))
            )
            return
        }
        loadPlayback(item, autoplay: autoplay)
        hidePlayerProgress()
    }

    func restoreStartupSnapshotIfAvailable() {
        guard
            sequence.current == nil,
            let snapshot = startupCache.load(scope: cacheScope),
            snapshot.sequence != nil
        else {
            return
        }
        let filteredItems = preferredFeedItems(
            snapshot.unseenItems(
                seenIDs: recommendationSeenHistory.identifiers
            )
        )
        let next = FeedSequencer(items: filteredItems)
        guard let item = next.current else { return }
        sequence = next
        liked = Set(filteredItems.filter { ($0.userDigged ?? 0) == 1 }.map(\.id))
        collected = Set(filteredItems.filter { ($0.isCollect ?? 0) == 1 }.map(\.id))
        loadPlayback(item)
        hidePlayerProgress()
    }

    private func activateRecommendationSeenHistory() {
        let legacyScope =
            client.sessionCookies.legacyAccountCacheScope
        recommendationSeenHistory.activate(
            scope: cacheScope,
            migratingScopes: legacyScope == cacheScope
                ? []
                : [legacyScope]
        )
    }

    private func persistStartupSnapshot() {
        guard !usesFixture, let item = current else { return }
        var snapshotItems = Array(sequence.items.prefix(18))
        if !snapshotItems.contains(where: { $0.id == item.id }) {
            snapshotItems.insert(item, at: 0)
            if snapshotItems.count > 18 {
                snapshotItems.removeLast()
            }
        }
        startupCache.saveInBackground(
            FeedStartupSnapshot(
                items: snapshotItems,
                currentID: item.id,
                watchedIDs: snapshotItems
                    .map(\.id)
                    .filter(recommendationSeenHistory.contains),
                cachedAt: Date()
            ),
            scope: cacheScope
        )
    }

    private func persistLikeState() {
        guard let item = current else { return }
        if (item.userDigged ?? 0) == 1 { liked.insert(item.id) }
        if (item.isCollect ?? 0) == 1 { collected.insert(item.id) }
    }

    private func loadPlayback(
        _ item: FeedItem,
        autoplay: Bool = true,
        revealingControls: Bool = false,
        reusePreparedItem: Bool = false,
        restartPreparedItem: Bool = false,
        previousItem: FeedItem? = nil,
        previousItemCompleted: Bool = false
    ) {
        if selectedChannel == .recommended,
           authorPlaybackContext == nil,
           queuePlaybackContext == nil,
           !usesFixture {
            recommendationSeenHistory.mark(item.id)
        }
        if loadedDanmakuItemID != item.id {
            danmakuLoadGeneration &+= 1
            danmakuWindowTask?.cancel()
            danmakuWindowTask = nil
            danmakuItems = []
            danmakuError = nil
            danmakuLoading = false
            danmakuLoadingItemID = nil
            loadedDanmakuItemID = nil
        }
        if danmakuEnabled {
            Task { [weak self] in
                await self?.loadDanmaku()
            }
        }
        let playbackURLs = item.playbackURLs(
            maxResolution: videoQuality.maxResolution
        )
        let sourceURL = playbackURLs.first
        let upcomingSources = upcomingPlaybackSources()
        let preloadOwner = currentPlaybackPreloadOwner
        let preloadOwnerChanged = playbackPreloadOwner != preloadOwner
        let preloadScopeChanged = playbackPreloadScope != cacheScope
        if preloadOwnerChanged || preloadScopeChanged {
            playback.cancelPreloading()
        }
        prefetchUpcomingMedia()
        playback.load(
            item,
            playbackURL: sourceURL,
            autoplay: autoplay,
            upcomingSources: upcomingSources,
            fallbackPlaybackURLs: Array(playbackURLs.dropFirst()),
            reusePreparedItem: reusePreparedItem,
            restartPreparedItem: restartPreparedItem
        )
        if preloadOwnerChanged || preloadScopeChanged {
            playback.cancelPreloading()
            playback.updateUpcoming(upcomingSources)
            playbackPreloadOwner = preloadOwner
            playbackPreloadScope = cacheScope
        }
        playback.setMuted(isMuted)
        if autoplay {
            playback.setRate(playbackRate)
        } else {
            playback.setPreferredRate(playbackRate)
        }
        playerState.playingDidChange(
            autoplay ? playbackRate > 0 : false,
            revealingControls: revealingControls
        )
        if !revealingControls {
            playerState.dismissControls()
        }
        revealFixturePlaybackStatusIfNeeded()
        let requestedScope = cacheScope
        let requestedOwner = currentPlaybackPreloadOwner
        let reportID = UUID()
        watchReportTasks[reportID] = Task { [weak self] in
            guard
                let self,
                !Task.isCancelled,
                requestedScope == self.cacheScope,
                requestedOwner == self.currentPlaybackPreloadOwner
            else {
                if let self {
                    self.watchReportTasks[reportID] = nil
                }
                return
            }
            defer {
                self.watchReportTasks[reportID] = nil
            }
            await self.client.reportWatch(
                item,
                previousItem: previousItem,
                previousItemCompleted: previousItemCompleted
            )
        }
    }

    private func currentPlaybackCompleted(_ item: FeedItem?) -> Bool {
        guard let item else { return false }
        return PlaybackCompletionPolicy.didComplete(
            currentTime: playback.currentTime,
            duration: playback.duration,
            fallbackDuration: item.duration
        )
    }

    private var currentPlaybackPreloadOwner: String {
        if let context = queuePlaybackContext {
            return "queue:\(context.routeToken.instanceID.uuidString)"
        }
        if let context = authorPlaybackContext {
            return "author:\(context.routeToken.instanceID.uuidString)"
        }
        if let context = livePlaybackContext {
            return "live:\(context.routeToken.instanceID.uuidString)"
        }
        return "feed:\(selectedChannel.rawValue):\(playbackPageInstanceID.uuidString)"
    }

    private func upcomingPlaybackSources(
        limit: Int = 3
    ) -> [PlaybackSource] {
        upcomingItems(limit: limit)
            .compactMap { item in
                guard let url = item.playbackURL(
                    maxResolution: videoQuality.maxResolution
                ) else {
                    return nil
                }
                return PlaybackSource(itemID: item.id, url: url)
            }
    }

    private func upcomingItems(limit: Int) -> [FeedItem] {
        guard let index = sequence.currentIndex else { return [] }
        return Array(
            sequence.items.dropFirst(index + 1)
                .prefix(max(0, limit))
        )
    }

    private func prefetchUpcomingMedia() {
        cancelUpcomingMediaPrefetch()
        let items = upcomingItems(limit: 3)
        guard !items.isEmpty else { return }
        let generation = mediaPrefetchGeneration
        let requestedScope = cacheScope
        let requestedChannel = selectedChannel
        let requestedOwner = currentPlaybackPreloadOwner
        let requestedCurrentID = sequence.currentID
        mediaPrefetchTask = Task { [weak self] in
            for item in items {
                guard
                    let self,
                    await self.waitForMediaPrefetchSlot(
                        generation: generation,
                        scope: requestedScope,
                        channel: requestedChannel,
                        owner: requestedOwner,
                        currentID: requestedCurrentID
                    )
                else {
                    return
                }
                if let cover = item.coverURL {
                    _ = await TVImageCache.shared.load(
                        cover,
                        maxPixel: 1_600
                    )
                }
                guard
                    await self.waitForMediaPrefetchSlot(
                        generation: generation,
                        scope: requestedScope,
                        channel: requestedChannel,
                        owner: requestedOwner,
                        currentID: requestedCurrentID
                    )
                else {
                    return
                }
                if let avatar = item.author.avatar.flatMap(URL.init(string:)),
                   ["http", "https"].contains(
                       avatar.scheme?.lowercased() ?? ""
                   ) {
                    _ = await TVImageCache.shared.load(
                        avatar,
                        maxPixel: 480
                    )
                }
            }
            if let self,
               self.mediaPrefetchContextIsCurrent(
                   generation: generation,
                   scope: requestedScope,
                   channel: requestedChannel,
                   owner: requestedOwner,
                   currentID: requestedCurrentID
               ) {
                self.mediaPrefetchTask = nil
            }
        }
    }

    private func cancelUpcomingMediaPrefetch() {
        mediaPrefetchGeneration &+= 1
        mediaPrefetchTask?.cancel()
        mediaPrefetchTask = nil
    }

    private func waitForMediaPrefetchSlot(
        generation: Int,
        scope: String,
        channel: FeedChannel,
        owner: String,
        currentID: String?
    ) async -> Bool {
        while playback.isPlaying,
              (!playback.hasReadyMedia || playback.isBuffering),
              playback.playbackError == nil {
            guard
                mediaPrefetchContextIsCurrent(
                    generation: generation,
                    scope: scope,
                    channel: channel,
                    owner: owner,
                    currentID: currentID
                )
            else {
                return false
            }
            do {
                try await Task.sleep(for: .milliseconds(100))
            } catch {
                return false
            }
        }
        return mediaPrefetchContextIsCurrent(
            generation: generation,
            scope: scope,
            channel: channel,
            owner: owner,
            currentID: currentID
        )
    }

    private func cancelAccountScopedPlaybackPreloads() {
        playback.cancelPreloading()
        for task in watchReportTasks.values {
            task.cancel()
        }
        watchReportTasks.removeAll()

        authorPlaybackTask?.cancel()
        authorPlaybackTask = nil
        authorPlaybackGeneration &+= 1
        authorPlaybackLoadingMore = false
        authorPlaybackPendingAdvance = false

        followAuthorPlaybackInitialTask?.cancel()
        followAuthorPlaybackInitialTask = nil
        followAuthorPlaybackGeneration &+= 1
        authorPlaybackInitialLoading = false
        if let cache = authorPlaybackUIState.authorPanelCache {
            cache.worksPrefetchTask?.cancel()
            cache.profilePrefetchTask?.cancel()
            cache.imagePrefetchTask?.cancel()
            cache.worksPrefetchGeneration &+= 1
            cache.profilePrefetchGeneration &+= 1
            cache.imagePrefetchGeneration &+= 1
            cache.worksPrefetchTask = nil
            cache.profilePrefetchTask = nil
            cache.imagePrefetchTask = nil
            cache.initialPlaybackLoading = false
            if cache.pager.items.isEmpty {
                cache.errorMessage = "账号已切换，请重新进入作者主页"
            }
            cache.notifyChanged()
        }

        queuePlaybackTask?.cancel()
        queuePlaybackTask = nil
        queuePlaybackGeneration &+= 1
        queuePlaybackLoadingMore = false
        queuePlaybackPendingAdvance = false
    }

    private func mediaPrefetchContextIsCurrent(
        generation: Int,
        scope: String,
        channel: FeedChannel,
        owner: String,
        currentID: String?
    ) -> Bool {
        !Task.isCancelled
            && generation == mediaPrefetchGeneration
            && scope == cacheScope
            && channel == selectedChannel
            && owner == currentPlaybackPreloadOwner
            && currentID == sequence.currentID
    }

    private func scheduleLiveMetadataPrewarm() {
        guard !usesFixture, !liveRoomsLoaded else { return }
        liveMetadataPrewarmTask?.cancel()
        liveMetadataPrewarmTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(1_500))
            guard !Task.isCancelled, let self else { return }
            guard !self.liveRoomsLoaded, !self.liveRoomsLoading else {
                return
            }
            await self.loadLiveRooms()
        }
    }

    private func scheduleMessagePrewarm(
        delay: Duration = .milliseconds(3_200)
    ) {
        guard !usesFixture else { return }
        messagePrewarmTask?.cancel()
        messagePrewarmTask = Task { [weak self] in
            try? await Task.sleep(for: delay)
            guard
                !Task.isCancelled,
                let self,
                UIApplication.shared.applicationState == .active
            else {
                return
            }
            await TVMessagePrewarm.shared.prefetch(model: self)
        }
    }

    private func preferredFeedItems(_ items: [FeedItem]) -> [FeedItem] {
        items.filter { item in
            if !showsAds, item.isAd == true {
                return false
            }
            guard !blockedKeywords.isEmpty else { return true }
            let searchable = [
                item.desc,
                item.music,
                item.author.name,
                item.author.signature,
                (item.hashtags ?? []).joined(separator: "\n")
            ].joined(separator: "\n")
            return !blockedKeywords.contains {
                searchable.localizedCaseInsensitiveContains($0)
            }
        }
    }

    private func applyRecommendationFiltersImmediately() {
        guard selectedChannel == .recommended else { return }
        let oldItems = sequence.items
        let oldCurrent = current
        let oldIndex = sequence.currentIndex ?? 0
        let filtered = preferredFeedItems(oldItems)
        let survivingIDs = Set(filtered.map(\.id))
        var next = FeedSequencer(items: filtered)

        if let oldCurrent, survivingIDs.contains(oldCurrent.id) {
            next.select(id: oldCurrent.id)
        } else if let successor = oldItems.dropFirst(oldIndex + 1)
            .first(where: { survivingIDs.contains($0.id) }) {
            next.select(id: successor.id)
        } else if let fallback = oldItems.reversed()
            .first(where: { survivingIDs.contains($0.id) }) {
            next.select(id: fallback.id)
        }

        sequence = next
        if let item = next.current, item.id != oldCurrent?.id {
            loadPlayback(
                item,
                previousItem: oldCurrent,
                previousItemCompleted: currentPlaybackCompleted(oldCurrent)
            )
            hidePlayerProgress()
        } else if next.current == nil {
            playback.cancelPreloading()
            Task { await refresh() }
        }
    }

    private func revealFixturePlaybackStatusIfNeeded() {
        guard usesFixture, !fixturePlaybackStatusInjected else { return }
        let environment = ProcessInfo.processInfo.environment
        if environment["DOUTV_UI_PLAYBACK_ERROR"] == "1" {
            fixturePlaybackStatusInjected = true
            playback.presentSimulatedPlaybackFailureForUITests(
                "测试视频暂时无法播放"
            )
        } else if environment["DOUTV_UI_BUFFERING"] == "1" {
            fixturePlaybackStatusInjected = true
            playback.presentSimulatedBufferingForUITests()
        }
    }

    private func captureFeedPlaybackCheckpoint(
        for channel: FeedChannel,
        wasPlayingOverride: Bool? = nil
    ) {
        guard
            channel == .recommended || channel == .following,
            selectedChannel == channel,
            let item = current,
            playback.currentVideoItemID == item.id
        else {
            return
        }
        feedPlaybackCheckpoints.save(
            channel: channel,
            itemID: item.id,
            time: playback.currentTime,
            wasPlaying: wasPlayingOverride ?? playback.isPlaying
        )
    }

    private func pauseForChannelTransition() {
        hideControlsTask?.cancel()
        playback.pause()
        playback.cancelPreloading()
        cancelUpcomingMediaPrefetch()
        playerState.playingDidChange(false)
    }

    private func activateFeedPlayback(
        _ item: FeedItem,
        channel: FeedChannel
    ) {
        let checkpoint = feedPlaybackCheckpoints.checkpoint(
            for: channel,
            itemID: item.id
        )
        if playback.currentVideoItemID == item.id {
            if let checkpoint {
                if abs(playback.currentTime - checkpoint.time) > 0.2 {
                    playback.seek(to: checkpoint.time)
                }
                if checkpoint.wasPlaying {
                    playback.resume()
                } else {
                    playback.pause()
                }
                feedPlaybackCheckpoints.remove(channel: channel)
            }
            playerState.playingDidChange(playback.isPlaying)
            hidePlayerProgress()
            return
        }

        loadPlayback(
            item,
            autoplay: checkpoint?.wasPlaying ?? true
        )
        if let checkpoint, checkpoint.time > 0 {
            playback.seek(to: checkpoint.time)
        }
        feedPlaybackCheckpoints.remove(channel: channel)
        hidePlayerProgress()
    }

    private func restoreLibraryCache() {
        guard client.isLoggedIn else { return }
        for kind in DouyinLibraryKind.allCases where libraryItems[kind] == nil {
            guard
                let data = UserDefaults.standard.data(forKey: libraryCacheKey(kind)),
                let record = try? JSONDecoder().decode(CachedLibraryRecord.self, from: data),
                record.version == Self.libraryCacheVersion
            else {
                continue
            }
            libraryItems[kind] = record.items
            libraryCursors[kind] = record.cursor
            libraryHasMore[kind] = record.hasMore
        }
    }

    private func restoreAccountProfileCache() {
        guard
            accountProfile == nil,
            let data = UserDefaults.standard.data(
                forKey: accountProfileCacheKey(scope: cacheScope)
            ),
            let profile = try? JSONDecoder().decode(FeedUserProfile.self, from: data)
        else {
            return
        }
        accountProfile = profile
    }

    private func persistAccountProfile(_ profile: FeedUserProfile) {
        guard let data = try? JSONEncoder().encode(profile) else { return }
        UserDefaults.standard.set(
            data,
            forKey: accountProfileCacheKey(scope: cacheScope)
        )
    }

    private func persistLibraryRecord(
        _ kind: DouyinLibraryKind,
        items: [FeedItem],
        cursor: String,
        hasMore: Bool
    ) {
        let record = CachedLibraryRecord(
            version: Self.libraryCacheVersion,
            items: items,
            cursor: cursor,
            hasMore: hasMore,
            cachedAt: Date()
        )
        guard let data = try? JSONEncoder().encode(record) else { return }
        UserDefaults.standard.set(data, forKey: libraryCacheKey(kind))
    }

    private func clearProfileLibraryState(removeCache: Bool = true) {
        libraryItems.removeAll()
        libraryLoading.removeAll()
        libraryErrors.removeAll()
        libraryLoadCounts.removeAll()
        libraryCursors.removeAll()
        libraryHasMore.removeAll()
        guard removeCache else { return }
        removeLibraryCache(scope: cacheScope)
    }

    private func libraryCacheKey(_ kind: DouyinLibraryKind) -> String {
        "doutv.library_cache.\(cacheScope).\(kind.rawValue).v\(Self.libraryCacheVersion)"
    }

    private static let libraryCacheVersion = 1

    private func accountProfileCacheKey(scope: String) -> String {
        "doutv.account_profile_cache.\(scope).v1"
    }

    private func removeLibraryCache(scope: String) {
        for kind in DouyinLibraryKind.allCases {
            UserDefaults.standard.removeObject(
                forKey: "doutv.library_cache.\(scope).\(kind.rawValue).v\(Self.libraryCacheVersion)"
            )
        }
    }

    private func removeAccountProfileCache(scope: String) {
        UserDefaults.standard.removeObject(
            forKey: accountProfileCacheKey(scope: scope)
        )
    }

    private func rememberSearch(_ keyword: String) {
        searchHistory.removeAll { $0 == keyword }
        searchHistory.insert(keyword, at: 0)
        searchHistory = Array(searchHistory.prefix(8))
        UserDefaults.standard.set(searchHistory, forKey: "doutv.search_history")
    }

    private static let fixtureComments: [CommentItem] = [
        CommentItem(
            id: "comment-1",
            text: "这个氛围感太舒服了，适合晚饭后慢慢看。",
            name: "晚风收藏家",
            digg: 2_381,
            time: 1_765_000_000,
            replies: 18,
            ip: "上海",
            uid: "doutv-fixture-self-uid",
            isDigged: 0
        ),
        CommentItem(
            id: "comment-2",
            text: "镜头和音乐配得刚刚好，遥控器都舍不得按快进。",
            name: "海边散步",
            digg: 861,
            time: 1_765_003_600,
            ip: "福建"
        ),
        CommentItem(
            id: "comment-3",
            text: "Apple TV 上的大屏效果应该很适合这种内容。",
            name: "客厅观影派",
            digg: 406,
            time: 1_765_007_200,
            replies: 6,
            ip: "北京"
        )
    ]

    private static var fixtureLiveRooms: [DouyinLiveRoom] {
        let base = [
            DouyinLiveRoom(
                id: "live-fixture-1",
                webRID: "fixture-1",
                title: "海边的落日直播",
                owner: "山海之间",
                avatar: nil,
                cover: nil,
                viewers: "2.4万",
                likes: "18.6万",
                hls: [
                    "ORIGION": "https://example.invalid/live-1-origin.m3u8",
                    "FULL_HD1": "https://example.invalid/live-1-blu-ray.m3u8",
                    "HD1": "https://example.invalid/live-1.m3u8",
                    "SD1": "https://example.invalid/live-1-sd.m3u8"
                ],
                ownerSec: "fixture-sec-1",
                ownerUID: "fixture-owner-1",
                isFollowing: true
            ),
            DouyinLiveRoom(
                id: "live-fixture-2",
                webRID: "fixture-2",
                title: "夜间城市漫步",
                owner: "城市漫游",
                avatar: nil,
                cover: nil,
                viewers: "8,600",
                likes: "4.2万",
                hls: [
                    "FULL_HD1": "https://example.invalid/live-2-blu-ray.m3u8",
                    "HD1": "https://example.invalid/live-2.m3u8",
                    "SD1": "https://example.invalid/live-2-sd.m3u8"
                ],
                ownerSec: "fixture-sec-2",
                ownerUID: "fixture-owner-2"
            )
        ]
        guard ProcessInfo.processInfo.environment[
            "DOUTV_UI_LIVE_LONG_LIST"
        ] == "1" else {
            return base
        }
        return base + (3...18).map { index in
            DouyinLiveRoom(
                id: "live-fixture-\(index)",
                webRID: "fixture-\(index)",
                title: "长列表直播频道 \(index)",
                owner: "主播 \(index)",
                avatar: nil,
                cover: nil,
                viewers: "\(index * 1_000)",
                likes: "\(index * 2_000)",
                hls: [
                    "HD1": "https://example.invalid/live-\(index).m3u8"
                ],
                ownerSec: "fixture-sec-\(index)",
                ownerUID: "fixture-owner-\(index)"
            )
        }
    }

    private static let fixtureLiveMessages: [LiveChatMessage] = [
        LiveChatMessage(id: "live-chat-1", author: "山海之间", text: "今天的晚霞刚刚好。"),
        LiveChatMessage(id: "live-chat-2", author: "晚风收藏家", text: "在 Apple TV 上看细节很清楚。"),
        LiveChatMessage(id: "live-chat-3", author: "客厅观影派", text: "直播也能切换到别的频道吗？")
    ]

    private static func fixtureAuthorWorks(startingWith item: FeedItem) -> [FeedItem] {
        let source = [item] + TVDemoData.items.filter { $0.id != item.id }
        let works = source.prefix(6).enumerated().map { index, work in
            FeedItem(
                id: index == 0 ? item.id : "\(item.id)-author-\(work.id)",
                desc: work.desc,
                width: work.width,
                height: work.height,
                duration: work.duration,
                play: work.play ?? item.play,
                cover: work.cover ?? item.cover,
                author: item.author,
                stats: work.stats,
                music: work.music,
                isAd: nil,
                publishedAt: work.publishedAt,
                userDigged: work.userDigged,
                isCollect: work.isCollect
            )
        }
        let environment = ProcessInfo.processInfo.environment
        let extraWorkCount = environment[
            "DOUTV_UI_AUTHOR_VERY_LONG_WORKS"
        ] == "1"
            ? 8
            : (environment["DOUTV_UI_AUTHOR_LONG_WORKS"] == "1" ? 2 : 0)
        guard extraWorkCount > 0 else {
            return works
        }
        return works + (1...extraWorkCount).map { index in
            let sourceWork = source[(index - 1) % source.count]
            return FeedItem(
                id: "\(item.id)-author-more-\(index)",
                desc: "长列表测试作品 \(index)",
                width: sourceWork.width,
                height: sourceWork.height,
                duration: sourceWork.duration,
                play: sourceWork.play ?? item.play,
                cover: sourceWork.cover ?? item.cover,
                author: item.author,
                stats: sourceWork.stats,
                music: sourceWork.music,
                isAd: nil,
                publishedAt: sourceWork.publishedAt,
                userDigged: sourceWork.userDigged,
                isCollect: sourceWork.isCollect
            )
        }
    }
}

struct LiveChatMessage: Identifiable, Equatable {
    let id: String
    let author: String
    let text: String
    var isOwn = false
}
