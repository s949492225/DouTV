import Combine
import DouTVCore
import Foundation

struct AuthorPlaybackContext: Equatable {
    let authorName: String
    let originItemID: String
}

@MainActor
final class FeedViewModel: ObservableObject {
    @Published private(set) var sequence = FeedSequencer()
    @Published private(set) var playerState = PlayerState()
    @Published private(set) var loading = false
    @Published private(set) var initialLoadFinished = false
    @Published private(set) var errorMessage: String?
    @Published private(set) var liked: Set<String> = []
    @Published private(set) var collected: Set<String> = []
    @Published private(set) var comments: [CommentItem] = []
    @Published private(set) var commentsLoading = false
    @Published private(set) var commentsPosting = false
    @Published private(set) var commentError: String?
    @Published private(set) var searchResults: [FeedItem] = []
    @Published private(set) var searchLoading = false
    @Published private(set) var searchError: String?
    @Published private(set) var searchCursor = "0"
    @Published private(set) var searchHasMore = false
    @Published private(set) var searchKeyword = ""
    @Published private(set) var searchHistory: [String]
    @Published private(set) var channelLoading = false
    @Published private(set) var liveRoomsLoading = false
    @Published private(set) var liveRooms: [DouyinLiveRoom] = []
    @Published private(set) var currentLiveRoom: DouyinLiveRoom?
    @Published private(set) var liveChatMessages: [LiveChatMessage] = []
    @Published private(set) var liveChatPosting = false
    @Published private(set) var liveChatError: String?
    @Published private(set) var toast: String?
    @Published private(set) var isLoggedIn = false
    @Published private(set) var authorPlaybackContext: AuthorPlaybackContext?
    @Published var selectedChannel: FeedChannel = .recommended
    @Published var channelMessage: String?
    @Published var playbackRate: Float = 1
    @Published private(set) var isMuted = false
    @Published private(set) var autoNext = false

    let client: DouyinClient
    let playback: PlaybackController
    let login: DouyinLoginCoordinator

    private let usesFixture: Bool
    private var cancellables = Set<AnyCancellable>()
    private var started = false
    private var hideControlsTask: Task<Void, Never>?
    private var toastTask: Task<Void, Never>?
    private var shouldResumeAfterInactivity = false
    private var recommendationSequence: FeedSequencer?
    private var followCursor = "0"
    private var followHasMore = false
    private var liveRoomsLoaded = false
    private var preserveSearchResultOnNextRecommendationSelection = false
    private var authorPlaybackSnapshot: AuthorPlaybackSnapshot?
    private var liveUpgradeTask: Task<Void, Never>?

    private struct AuthorPlaybackSnapshot {
        let sequence: FeedSequencer
        let selectedChannel: FeedChannel
        let currentTime: Double
        let wasPlaying: Bool
    }

    init(usesFixture: Bool? = nil) {
        let environment = ProcessInfo.processInfo.environment
        self.usesFixture = usesFixture ?? (environment["DOUTV_UI_FIXTURE"] == "1")
        let client = DouyinClient()
        self.client = client
        self.playback = PlaybackController()
        self.login = DouyinLoginCoordinator(
            client: client,
            usesFixture: usesFixture ?? (environment["DOUTV_UI_FIXTURE"] == "1")
        )
        let defaults = UserDefaults.standard
        self.isMuted = defaults.bool(forKey: "doutv.muted")
        self.autoNext = defaults.bool(forKey: "doutv.auto_next")
        let savedRate = defaults.float(forKey: "doutv.playback_rate")
        self.playbackRate = savedRate > 0 ? savedRate : 1
        self.isLoggedIn = client.isLoggedIn
        self.searchHistory = defaults.stringArray(forKey: "doutv.search_history") ?? []
        playback.setMuted(isMuted)
        client.$isLoggedIn
            .receive(on: RunLoop.main)
            .sink { [weak self] value in
                self?.isLoggedIn = value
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
    }

    var current: FeedItem? { sequence.current }
    var currentIndex: Int? { sequence.currentIndex }
    var controlsVisible: Bool { playerState.controlsVisible }
    var isPlaying: Bool { playback.isPlaying }
    var currentLiveIndex: Int? {
        guard let currentLiveRoom else { return nil }
        return liveRooms.firstIndex(of: currentLiveRoom)
    }
    var progress: Double {
        guard playback.duration > 0 else { return 0 }
        return min(max(playback.currentTime / playback.duration, 0), 1)
    }

    func start() async {
        guard !started else { return }
        started = true
        if usesFixture {
            applyInitialItems(TVDemoData.items)
            comments = Self.fixtureComments
            initialLoadFinished = true
            revealControls()
            return
        }

        await loadRemoteFeed(isRefresh: false)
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
        guard !loading else { return }
        selectedChannel = .recommended
        channelMessage = nil
        if usesFixture {
            applyInitialItems(TVDemoData.items)
            showToast("推荐已刷新")
            return
        }
        await loadRemoteFeed(isRefresh: true)
    }

    func reloadAfterLoginIfNeeded() async {
        client.refreshAuthState()
        guard client.isLoggedIn else { return }
        await client.reload()
        if selectedChannel == .following {
            await loadFollowing(reset: true)
        } else {
            await refresh()
        }
    }

    func logout() {
        login.logout()
        showToast("已退出抖音")
        Task {
            await client.reload()
            await refresh()
        }
    }

    func selectChannel(_ channel: FeedChannel) {
        let previous = selectedChannel
        selectedChannel = channel
        switch channel {
        case .recommended:
            channelMessage = nil
            currentLiveRoom = nil
            if preserveSearchResultOnNextRecommendationSelection {
                preserveSearchResultOnNextRecommendationSelection = false
                return
            }
            if let recommendationSequence {
                sequence = recommendationSequence
                if let item = sequence.current {
                    loadPlayback(item)
                }
            } else if current == nil {
                Task { await refresh() }
            }
        case .following:
            currentLiveRoom = nil
            if previous == .recommended {
                recommendationSequence = sequence
            }
            if client.isLoggedIn {
                channelMessage = nil
                Task { await loadFollowing(reset: true) }
            } else {
                channelMessage = "关注流需要先登录抖音"
                revealControls(autoHide: false)
            }
        case .live:
            if previous == .recommended {
                recommendationSequence = sequence
            }
            channelMessage = nil
            playback.pause()
            playerState.playingDidChange(false)
        }
    }

    func dismissChannelMessage() {
        channelMessage = nil
        selectedChannel = .recommended
        revealControls()
    }

    func advance(_ direction: FeedDirection) {
        var next = sequence
        guard let item = next.move(direction) else { return }
        if item.id == current?.id {
            return
        }
        sequence = next
        loadPlayback(item)
        persistLikeState()
        revealControls()
        guard authorPlaybackContext == nil else { return }
        Task {
            await client.reportWatch(item)
            if sequence.needsMore {
                if selectedChannel == .following {
                    await loadFollowing(reset: false)
                } else {
                    await loadMore()
                }
            }
        }
    }

    func select(id: String) {
        var next = sequence
        guard next.select(id: id), let item = next.current else { return }
        sequence = next
        loadPlayback(item)
        revealControls()
    }

    func fetchAuthorWorks(
        for item: FeedItem,
        cursor: String = "0"
    ) async throws -> FeedPage {
        if usesFixture {
            return FeedPage(
                status: 200,
                items: Self.fixtureAuthorWorks(startingWith: item),
                hasMore: false
            )
        }
        guard let secUid = item.author.secUid, !secUid.isEmpty else {
            throw DouyinClientError.actionDenied("没有找到该作者的作品信息")
        }
        return try await client.fetchAuthorPosts(secUid: secUid, cursor: cursor)
    }

    func fetchAuthorProfile(for item: FeedItem) async throws -> FeedUserProfile {
        if usesFixture {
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

    func beginAuthorPlayback(works: [FeedItem], startID: String, authorName: String) {
        let next = FeedSequencer(items: works, currentID: startID)
        guard let item = next.current else { return }
        if authorPlaybackSnapshot == nil {
            authorPlaybackSnapshot = AuthorPlaybackSnapshot(
                sequence: sequence,
                selectedChannel: selectedChannel,
                currentTime: playback.currentTime,
                wasPlaying: playback.isPlaying
            )
        }
        sequence = next
        authorPlaybackContext = AuthorPlaybackContext(
            authorName: authorName,
            originItemID: authorPlaybackSnapshot?.sequence.current?.id ?? startID
        )
        liked.formUnion(next.items.filter { ($0.userDigged ?? 0) == 1 }.map(\.id))
        collected.formUnion(next.items.filter { ($0.isCollect ?? 0) == 1 }.map(\.id))
        loadPlayback(item)
        revealControls()
    }

    func endAuthorPlayback() {
        guard let snapshot = authorPlaybackSnapshot else {
            authorPlaybackContext = nil
            return
        }
        authorPlaybackContext = nil
        authorPlaybackSnapshot = nil
        selectedChannel = snapshot.selectedChannel
        currentLiveRoom = nil
        sequence = snapshot.sequence
        guard let item = sequence.current else { return }
        loadPlayback(item)
        if snapshot.currentTime > 0 {
            playback.seek(to: snapshot.currentTime)
        }
        if snapshot.wasPlaying {
            playback.setRate(playbackRate)
            playerState.playingDidChange(playbackRate > 0)
        } else {
            playback.pause()
            playerState.playingDidChange(false)
        }
        revealControls()
    }

    func togglePlayback() {
        playback.togglePlayback()
        playerState.playingDidChange(playback.isPlaying)
        revealControls()
    }

    func primaryPlaybackAction() {
        if playback.playbackError != nil {
            playback.retryCurrent()
            playerState.playingDidChange(true)
            revealControls()
        } else {
            togglePlayback()
        }
    }

    func seek(by seconds: Double) {
        playback.seek(by: seconds)
        playerState.apply(seconds < 0 ? .seekBackward(seconds: abs(seconds)) : .seekForward(seconds: seconds))
        revealControls()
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

    func toggleAutoNext() {
        autoNext.toggle()
        UserDefaults.standard.set(autoNext, forKey: "doutv.auto_next")
        showToast(autoNext ? "自动连播已开启" : "自动连播已关闭")
    }

    func toggleLike() {
        guard let item = current else { return }
        let wanted = !liked.contains(item.id)
        if wanted {
            liked.insert(item.id)
        } else {
            liked.remove(item.id)
        }
        playerState.apply(.revealControls)
        revealControls()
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
        revealControls()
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

    func loadComments() async {
        guard let item = current, !commentsLoading else { return }
        if usesFixture {
            comments = Self.fixtureComments
            return
        }
        commentsLoading = true
        defer { commentsLoading = false }
        do {
            comments = try await client.fetchComments(item).items
        } catch {
            comments = []
            showToast("评论加载失败：\(error.localizedDescription)")
        }
    }

    @discardableResult
    func publishComment(_ text: String, replyTo: String? = nil) async -> Bool {
        guard let item = current, !commentsPosting else { return false }
        guard client.isLoggedIn else {
            commentError = "请先登录抖音再发表评论"
            return false
        }
        commentsPosting = true
        commentError = nil
        defer { commentsPosting = false }
        do {
            if let posted = try await client.publishComment(text, on: item, replyTo: replyTo) {
                comments.insert(posted, at: 0)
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

    func search(_ keyword: String) async {
        let keyword = keyword.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !keyword.isEmpty, !searchLoading else { return }
        searchLoading = true
        searchError = nil
        defer { searchLoading = false }
        if usesFixture {
            searchKeyword = keyword
            searchResults = TVDemoData.items.filter {
                $0.desc.localizedCaseInsensitiveContains(keyword)
                    || $0.author.name.localizedCaseInsensitiveContains(keyword)
            }
            if searchResults.isEmpty {
                searchResults = Array(TVDemoData.items.prefix(3))
            }
            searchHasMore = false
            rememberSearch(keyword)
            return
        }
        do {
            let page = try await client.search(keyword)
            searchKeyword = keyword
            searchResults = page.items
            searchCursor = page.cursor
            searchHasMore = page.hasMore
            rememberSearch(keyword)
        } catch {
            searchError = error.localizedDescription
        }
    }

    func loadMoreSearch() async {
        guard !usesFixture, !searchLoading, searchHasMore, !searchKeyword.isEmpty else {
            return
        }
        searchLoading = true
        defer { searchLoading = false }
        do {
            let page = try await client.search(searchKeyword, cursor: searchCursor)
            var existing = Set(searchResults.map(\.id))
            searchResults.append(contentsOf: page.items.filter { existing.insert($0.id).inserted })
            searchCursor = page.cursor
            searchHasMore = page.hasMore
        } catch {
            searchError = error.localizedDescription
        }
    }

    func playSearchResult(_ item: FeedItem) {
        selectedChannel = .recommended
        currentLiveRoom = nil
        sequence = FeedSequencer(items: searchResults, currentID: item.id)
        preserveSearchResultOnNextRecommendationSelection = true
        loadPlayback(item)
        revealControls()
    }

    func clearSearchHistory() {
        searchHistory = []
        UserDefaults.standard.removeObject(forKey: "doutv.search_history")
    }

    private func loadFollowing(reset: Bool) async {
        guard !channelLoading else { return }
        channelLoading = true
        channelMessage = nil
        defer { channelLoading = false }
        if reset {
            followCursor = "0"
            followHasMore = false
        }
        do {
            let page = try await client.fetchFollowing(cursor: followCursor)
            var next = reset ? FeedSequencer() : sequence
            next.append(page.items)
            guard next.current != nil else {
                channelMessage = "关注的人暂时没有新作品"
                return
            }
            sequence = next
            followCursor = page.cursor
            followHasMore = page.hasMore
            if let item = sequence.current {
                loadPlayback(item)
            }
            revealControls()
        } catch {
            channelMessage = error.localizedDescription
            revealControls(autoHide: false)
        }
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
        if reset {
            liveRoomsLoaded = false
        }
        defer { liveRoomsLoading = false }
        if usesFixture {
            liveRooms = Self.fixtureLiveRooms
            liveRoomsLoaded = true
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
            guard liveRooms.contains(where: { $0.bestHLS != nil }) else {
                channelMessage = "暂时没有可播放的直播"
                return
            }
        } catch {
            channelMessage = error.localizedDescription
        }
    }

    func playLive(_ room: DouyinLiveRoom) {
        guard room.bestHLS != nil else { return }
        selectedChannel = .live
        currentLiveRoom = room
        playback.loadLive(room)
        playback.setMuted(isMuted)
        playback.setRate(1)
        playerState.playingDidChange(true)
        revealControls()
        liveUpgradeTask?.cancel()
        liveUpgradeTask = Task { [weak self] in
            guard let self,
                  let upgraded = await DouyinLiveStreamResolver.shared.resolve(room) else {
                return
            }
            guard !Task.isCancelled, self.currentLiveRoom?.id == room.id else { return }
            let shouldPlay = self.playback.isPlaying
            self.currentLiveRoom = upgraded
            self.playback.loadLive(upgraded, autoplay: shouldPlay)
            self.playback.setMuted(self.isMuted)
            self.playback.setRate(1)
            self.playerState.playingDidChange(shouldPlay)
            self.revealControls()
        }
    }

    func stopLiveForBrowser() {
        liveUpgradeTask?.cancel()
        liveUpgradeTask = nil
        playback.pause()
        playerState.playingDidChange(false)
        hideControlsTask?.cancel()
        playerState.apply(.hideControls)
    }

    func seekToLiveEdge() {
        playback.seekToLiveEdge()
        playerState.apply(.revealControls)
    }

    func beginSeekHold(_ direction: FeedDirection, speed: Float) {
        playback.beginSeekHold(
            forward: direction == .next,
            speed: speed,
            restoreRate: playbackRate
        )
        playerState.apply(.revealControls)
    }

    func endSeekHold() {
        playback.endSeekHold()
    }

    func prepareLiveChat(for room: DouyinLiveRoom) {
        guard currentLiveRoom?.id != room.id || liveChatMessages.isEmpty else { return }
        liveChatMessages = usesFixture ? Self.fixtureLiveMessages : []
        liveChatError = nil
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

    func revealControls(autoHide: Bool = true) {
        playerState.apply(.revealControls)
        scheduleControlHide(autoHide: autoHide)
    }

    func userInteracted() {
        if !playerState.controlsVisible {
            playerState.apply(.revealControls)
        }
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
        playerState.dismissControls()
    }

    func pauseForInactivity() {
        shouldResumeAfterInactivity = playback.isPlaying
        playback.pause()
        playerState.playingDidChange(false)
        revealControls(autoHide: false)
    }

    func beginCover() {
        shouldResumeAfterInactivity = playback.isPlaying
        playback.pause()
        playerState.playingDidChange(false)
        revealControls(autoHide: false)
    }

    func endCover() {
        resumeIfNeeded()
    }

    func resumeIfNeeded() {
        guard shouldResumeAfterInactivity else { return }
        shouldResumeAfterInactivity = false
        playback.resume()
        playerState.playingDidChange(playback.isPlaying)
        revealControls()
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

    private func loadRemoteFeed(isRefresh: Bool) async {
        guard !loading else { return }
        loading = true
        errorMessage = nil
        defer {
            loading = false
            initialLoadFinished = true
        }
        do {
            let page = try await client.fetchFeed()
            let items = page.items
            guard !items.isEmpty else {
                throw DouyinClientError.emptyFeed(page.message)
            }
            if isRefresh || sequence.current == nil {
                applyInitialItems(items)
            } else {
                var next = sequence
                next.append(items)
                sequence = next
            }
            if isRefresh { showToast("推荐已刷新") }
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func loadMore() async {
        guard !usesFixture, !loading, sequence.needsMore else { return }
        loading = true
        defer { loading = false }
        do {
            let page = try await client.fetchFeed()
            var next = sequence
            next.append(page.items)
            sequence = next
        } catch {
            showToast("下一条推荐加载失败")
        }
    }

    private func applyInitialItems(_ items: [FeedItem]) {
        sequence = FeedSequencer(items: items)
        liked = Set(items.filter { ($0.userDigged ?? 0) == 1 }.map(\.id))
        collected = Set(items.filter { ($0.isCollect ?? 0) == 1 }.map(\.id))
        guard let item = sequence.current else {
            playback.load(
                FeedItem(id: "", desc: "", width: 0, height: 0, duration: 0, author: FeedAuthor(name: ""))
            )
            return
        }
        loadPlayback(item)
        revealControls()
    }

    private func persistLikeState() {
        guard let item = current else { return }
        if (item.userDigged ?? 0) == 1 { liked.insert(item.id) }
        if (item.isCollect ?? 0) == 1 { collected.insert(item.id) }
    }

    private func loadPlayback(_ item: FeedItem) {
        playback.load(item)
        playback.setMuted(isMuted)
        playback.setRate(playbackRate)
        playerState.playingDidChange(playbackRate > 0)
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
            ip: "上海"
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

    private static let fixtureLiveRooms: [DouyinLiveRoom] = [
        DouyinLiveRoom(
            id: "live-fixture-1",
            webRID: "fixture-1",
            title: "海边的落日直播",
            owner: "山海之间",
            avatar: nil,
            cover: nil,
            viewers: "2.4万",
            hls: ["HD1": "https://example.invalid/live-1.m3u8"]
        ),
        DouyinLiveRoom(
            id: "live-fixture-2",
            webRID: "fixture-2",
            title: "夜间城市漫步",
            owner: "城市漫游",
            avatar: nil,
            cover: nil,
            viewers: "8,600",
            hls: ["HD1": "https://example.invalid/live-2.m3u8"]
        )
    ]

    private static let fixtureLiveMessages: [LiveChatMessage] = [
        LiveChatMessage(id: "live-chat-1", author: "山海之间", text: "今天的晚霞刚刚好。"),
        LiveChatMessage(id: "live-chat-2", author: "晚风收藏家", text: "在 Apple TV 上看细节很清楚。"),
        LiveChatMessage(id: "live-chat-3", author: "客厅观影派", text: "直播也能切换到别的频道吗？")
    ]

    private static func fixtureAuthorWorks(startingWith item: FeedItem) -> [FeedItem] {
        let source = [item] + TVDemoData.items.filter { $0.id != item.id }
        return source.prefix(6).enumerated().map { index, work in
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
    }
}

struct LiveChatMessage: Identifiable, Equatable {
    let id: String
    let author: String
    let text: String
    var isOwn = false
}
