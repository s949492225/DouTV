import CryptoKit
import DouTVCore
import Foundation

enum DouyinClientError: LocalizedError {
    case timeout
    case blocked(Int)
    case emptyFeed(String?)
    case malformedResponse
    case actionDenied(String)
    case searchVerificationRequired
    case network(String)

    var errorDescription: String? {
        switch self {
        case .timeout:
            return "连接抖音超时，请检查网络后重试"
        case .blocked(let status):
            return "抖音拒绝了请求（HTTP \(status)）"
        case .emptyFeed(let message):
            return message?.isEmpty == false ? message : "暂时没有可播放的推荐"
        case .malformedResponse:
            return "连接抖音时遇到异常，请稍后重试"
        case .actionDenied(let reason):
            return reason
        case .searchVerificationRequired:
            return "抖音要求完成安全验证，请稍后重试"
        case .network(let reason):
            return "网络请求失败：\(reason)"
        }
    }
}

enum DouyinSessionValidation {
    static func isExplicitLoginFailure(
        status: Int,
        code: Int?,
        message: String?
    ) -> Bool {
        if status == 401 || code == 8 {
            return true
        }
        let normalized = message?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return normalized.contains("未登录")
            || normalized.contains("登录已失效")
            || normalized.contains("请先登录")
    }
}

struct DouyinRequestLatency: Equatable, Sendable {
    let transport: String
    let method: String
    let path: String
    let statusCode: Int?
    let milliseconds: Double
    let recordedAt: Date
}

enum DouyinLibraryKind: String, CaseIterable, Identifiable, Sendable {
    case posts
    case privatePosts
    case likes
    case collections
    case history
    case watchLater

    var id: String { rawValue }

    var title: String {
        switch self {
        case .posts: "作品"
        case .privatePosts: "私密作品"
        case .likes: "喜欢"
        case .collections: "收藏"
        case .history: "观看历史"
        case .watchLater: "稍后再看"
        }
    }

    var symbol: String {
        switch self {
        case .posts: "rectangle.stack.person.crop.fill"
        case .privatePosts: "lock.rectangle.stack.fill"
        case .likes: "heart.fill"
        case .collections: "bookmark.fill"
        case .history: "clock.arrow.circlepath"
        case .watchLater: "clock.badge.checkmark"
        }
    }

}

enum DouyinSearchScope: String, CaseIterable, Identifiable, Sendable {
    case general
    case videos
    case users
    case live

    var id: String { rawValue }

    var title: String {
        switch self {
        case .general: "综合"
        case .videos: "视频"
        case .users: "用户"
        case .live: "直播"
        }
    }

    var symbol: String {
        switch self {
        case .general: "rectangle.grid.2x2.fill"
        case .videos: "play.rectangle.fill"
        case .users: "person.2.fill"
        case .live: "dot.radiowaves.left.and.right"
        }
    }
}

enum DouyinNoticeGroup: Int, CaseIterable, Identifiable, Sendable {
    case all = 700
    case comments = 2
    case likes = 3
    case mentions = 6
    case fans = 401
    case system = 961

    var id: Int { rawValue }

    var title: String {
        switch self {
        case .all: "全部"
        case .comments: "评论"
        case .likes: "赞"
        case .mentions: "@我的"
        case .fans: "粉丝"
        case .system: "系统"
        }
    }

    func includes(_ type: Int) -> Bool {
        switch self {
        case .all:
            true
        case .comments:
            type == 31
        case .likes:
            type == 41
        case .mentions:
            type == 45
        case .fans:
            type == 33 || type == 98
        case .system:
            ![31, 41, 45, 33, 98].contains(type)
        }
    }
}

enum DouyinCollectionKind: String, CaseIterable, Identifiable, Sendable {
    case music
    case mix
    case series

    var id: String { rawValue }

    var title: String {
        switch self {
        case .music: "音乐"
        case .mix: "合集"
        case .series: "短剧"
        }
    }

    var symbol: String {
        switch self {
        case .music: "music.note"
        case .mix: "rectangle.stack.fill"
        case .series: "play.rectangle.on.rectangle.fill"
        }
    }
}

struct DouyinCollectionTopic: Decodable, Equatable, Identifiable, Sendable {
    let id: String
    let name: String
    let cover: String?
    let author: String
    let episodes: Int
    let duration: Double
}

struct DouyinCollectionTopicPage: Decodable, Equatable, Sendable {
    let status: Int
    let items: [DouyinCollectionTopic]
    let cursor: String
    let hasMore: Bool
    let message: String?

    enum CodingKeys: String, CodingKey {
        case status
        case items
        case cursor
        case hasMore
        case message = "msg"
    }
}

struct DouyinNoticeItem: Decodable, Equatable, Identifiable, Sendable {
    let id: String
    let type: Int
    let name: String
    let avatar: String?
    let action: String
    let detail: String
    let cover: String?
    let images: [String]?
    let awemeID: String?
    let time: Double
    let hasRead: Bool?

    func settingRead(_ read: Bool = true) -> DouyinNoticeItem {
        DouyinNoticeItem(
            id: id,
            type: type,
            name: name,
            avatar: avatar,
            action: action,
            detail: detail,
            cover: cover,
            images: images,
            awemeID: awemeID,
            time: time,
            hasRead: read
        )
    }
}

struct DouyinNoticePage: Decodable, Equatable, Sendable {
    let status: Int
    let items: [DouyinNoticeItem]
    let maxTime: Double
    let hasMore: Bool
    let message: String?

    enum CodingKeys: String, CodingKey {
        case status
        case items
        case maxTime
        case hasMore
        case message = "msg"
    }
}

struct DouyinHotSearchWord: Decodable, Equatable, Identifiable, Sendable {
    let word: String
    let hot: Int
    let position: Int?

    var id: String { word }
}

struct DouyinSearchUser: Decodable, Equatable, Identifiable, Sendable {
    let uid: String
    let secUid: String
    let name: String
    let avatar: String?
    let signature: String
    let followers: Int
    let ip: String?
    let liveRoomID: String?

    var id: String { secUid.isEmpty ? uid : secUid }
}

struct DouyinSearchUserPage: Decodable, Equatable, Sendable {
    let status: Int
    let code: Int?
    let items: [DouyinSearchUser]
    let cursor: String
    let hasMore: Bool
    let message: String?
    let verify: Bool?

    enum CodingKeys: String, CodingKey {
        case status
        case code
        case items
        case cursor
        case hasMore
        case message = "msg"
        case verify
    }
}

struct DouyinSearchLivePage: Decodable, Equatable, Sendable {
    let status: Int
    let code: Int?
    let items: [DouyinLiveRoom]
    let cursor: String
    let hasMore: Bool
    let message: String?
    let verify: Bool?

    enum CodingKeys: String, CodingKey {
        case status
        case code
        case items
        case cursor
        case hasMore
        case message = "msg"
        case verify
    }
}

struct DouyinCommentEmoji: Decodable, Equatable, Identifiable, Sendable {
    let displayName: String
    let url: String?

    var id: String { displayName }
}

struct DouyinDanmakuItem: Decodable, Equatable, Identifiable, Sendable {
    let id: String
    let text: String
    let offset: Double
}

private actor DouyinSearchRequestGate {
    private let spacing: TimeInterval = 1.2
    private var nextRequestAt = Date.distantPast

    func waitForTurn() async throws {
        let slot = max(Date(), nextRequestAt)
        nextRequestAt = slot.addingTimeInterval(spacing)
        let delay = slot.timeIntervalSinceNow
        if delay > 0 {
            try await Task.sleep(for: .seconds(delay))
        }
        try Task.checkCancellation()
    }
}

@MainActor
final class DouyinClient: ObservableObject {
    @Published private(set) var isReady = true
    @Published private(set) var loadError: String?
    @Published private(set) var isLoggedIn = false
    @Published private(set) var accountScope = "guest"

    private var refreshIndex = 1
    private let session: URLSession
    private let cookieStorage: HTTPCookieStorage?
    let usesIsolatedSession: Bool
    private let scriptEngine = DouyinJavaScriptEngine()
    let sessionCookies: DouyinCookieStore
    private var bootstrapTask: Task<Void, Never>?
    private var didBootstrap = false
    private var selfSecUidCache: String?
    private let searchRequestGate = DouyinSearchRequestGate()
    private(set) var requestLatencies: [DouyinRequestLatency] = []

    init(
        session: URLSession? = nil,
        sessionCookies: DouyinCookieStore? = nil,
        cookieStorage: HTTPCookieStorage? = HTTPCookieStorage.shared,
        usesIsolatedSession: Bool = false
    ) {
        self.sessionCookies = sessionCookies ?? DouyinCookieStore()
        self.cookieStorage = cookieStorage
        self.usesIsolatedSession = usesIsolatedSession
        if let session {
            self.session = session
        } else {
            let configuration = usesIsolatedSession
                ? URLSessionConfiguration.ephemeral
                : URLSessionConfiguration.default
            configuration.timeoutIntervalForRequest = 16
            configuration.timeoutIntervalForResource = 30
            configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
            configuration.httpCookieStorage =
                usesIsolatedSession ? nil : cookieStorage
            configuration.httpShouldSetCookies = !usesIsolatedSession
            configuration.httpMaximumConnectionsPerHost = 6
            configuration.waitsForConnectivity = false
            self.session = URLSession(configuration: configuration)
        }
        isLoggedIn = self.sessionCookies.isLoggedIn
        accountScope = self.sessionCookies.accountCacheScope
    }

    func prepare() async throws {
        if !didBootstrap {
            if let bootstrapTask {
                await bootstrapTask.value
            } else {
                let task = Task { [weak self] in
                    guard let self else { return }
                    await self.bootstrapAnonymousSession()
                }
                bootstrapTask = task
                await task.value
                bootstrapTask = nil
            }
        }
        loadError = nil
        isReady = true
    }

    func reload() async {
        loadError = nil
        isReady = true
        didBootstrap = false
        selfSecUidCache = nil
    }

    func refreshAuthState() {
        let next = sessionCookies.isLoggedIn
        if isLoggedIn != next {
            isLoggedIn = next
        }
        let nextScope = sessionCookies.accountCacheScope
        if accountScope != nextScope {
            accountScope = nextScope
        }
        if !isLoggedIn {
            selfSecUidCache = nil
        }
    }

    func clearAuthenticationSession() {
        sessionCookies.clear()
        if !usesIsolatedSession {
            DouyinNativeTicket.clear()
            for cookie in cookieStorage?.cookies ?? []
                where cookie.domain.contains("douyin.com")
                    || cookie.name == "ttwid" {
                cookieStorage?.deleteCookie(cookie)
            }
        }
        selfSecUidCache = nil
        refreshAuthState()
    }

    func fetchFeed() async throws -> FeedPage {
        try await prepare()
        refreshIndex += 1
        var lastError: Error?
        do {
            let page = try await fetchFeedUsingBundledScript()
            if page.status == 200, !page.items.isEmpty {
                return page
            }
        } catch {
            lastError = error
        }
        do {
            return try await fetchFeedUsingSwiftFallback()
        } catch {
            lastError = error
        }
        do {
            return try await fetchFeedUsingWebKitFallback()
        } catch let error {
            throw lastError ?? error
        }
    }

    private func fetchFeedUsingBundledScript() async throws -> FeedPage {
        let data = try await scriptEngine.run(
            prelude: DouyinScripts.prelude,
            body: DouyinScripts.feed,
            arguments: [
                "refresh": String(refreshIndex),
                "pull": refreshIndex <= 2 ? "0" : "2"
            ],
            requestHandler: { [weak self] request in
                guard let self else {
                    return DouyinJSResponse(status: -1, body: "", url: "", headers: "")
                }
                return await self.performScriptRequest(request)
            }
        )
        do {
            return try JSONDecoder().decode(FeedPage.self, from: data)
        } catch {
            #if DEBUG
            logFeedShape(data, source: "javascript-core")
            print("[DouTV] feed javascript-core decode failed: \(error)")
            #endif
            throw error
        }
    }

    private func fetchFeedUsingSwiftFallback() async throws -> FeedPage {
        var extra: [(String, String)] = [
            ("count", "10"),
            ("refresh_index", String(refreshIndex)),
            ("video_type_select", "1"),
            (
                "aweme_pc_rec_raw_data",
                #"{"is_client":false,"ff_danmaku_status":0,"danmaku_switch_status":0}"#
            ),
            ("globalwid", ""),
            ("pull_type", refreshIndex <= 2 ? "0" : "2"),
            ("min_window", "0"),
            ("free_right", "0"),
            ("ug_source", ""),
            ("creative_id", "")
        ]
        extra.append(contentsOf: identityQueryItems())
        let query = DouyinQueryBuilder.query(DouyinQueryBuilder.safariParams + extra)
        let signedQuery = query + "&a_bogus=" + DouyinQueryBuilder.enc(
            DouTVABogus.sign(query: query, userAgent: DouyinQueryBuilder.userAgent)
        )
        let url = URL(string: DouyinQueryBuilder.host + "/aweme/v1/web/tab/feed/?" + signedQuery)!
        let (data, response) = try await request(
            url,
            referer: DouyinQueryBuilder.host + "/jingxuan",
            argus: false
        )
        let status = response.statusCode

        guard status == 200 else {
            throw DouyinClientError.blocked(status)
        }
        let raw: RawFeedPage
        do {
            raw = try JSONDecoder().decode(RawFeedPage.self, from: data)
        } catch {
            #if DEBUG
            logFeedShape(data, source: "swift-urlsession")
            print("[DouTV] feed swift-urlsession decode failed: \(error)")
            #endif
            throw DouyinClientError.malformedResponse
        }
        let items = (raw.awemeList ?? []).compactMap(\.feedItem)
        let page = FeedPage(
            status: status,
            items: items,
            hasMore: (raw.hasMore ?? 0) != 0,
            message: raw.statusMessage
        )
        if page.items.isEmpty {
            throw DouyinClientError.emptyFeed(page.message)
        }
        return page
    }

    private func fetchFeedUsingWebKitFallback() async throws -> FeedPage {
        let data = try await webKitRead(
            pageURL: DouyinQueryBuilder.host + "/jingxuan",
            cookies: sessionCookies,
            prelude: DouyinScripts.prelude,
            body: DouyinScripts.feed,
            arguments: [
                "refresh": String(refreshIndex),
                "pull": refreshIndex <= 2 ? "0" : "2"
            ]
        )
        let page: FeedPage
        do {
            page = try JSONDecoder().decode(FeedPage.self, from: data)
        } catch {
            #if DEBUG
            logFeedShape(data, source: "webkit")
            print("[DouTV] feed webkit decode failed: \(error)")
            #endif
            throw error
        }
        guard page.status == 200 else {
            throw DouyinClientError.blocked(page.status)
        }
        guard !page.items.isEmpty else {
            throw DouyinClientError.emptyFeed(page.message)
        }
        return page
    }

    #if DEBUG
    private func logFeedShape(_ data: Data, source: String) {
        guard
            let object = try? JSONSerialization.jsonObject(with: data),
            let dictionary = object as? [String: Any]
        else {
            print(
                "[DouTV] feed \(source) shape=non-object bytes=\(data.count)"
            )
            return
        }
        let keys = dictionary.keys.sorted().joined(separator: ",")
        let status = dictionary["status"] as? Int ?? -1
        let items = (dictionary["items"] as? [Any])?.count ?? -1
        let message = dictionary["msg"] as? String ?? "-"
        print(
            "[DouTV] feed \(source) status=\(status) items=\(items) " +
            "msg=\(message.isEmpty ? "-" : "present") keys=\(keys)"
        )
    }
    #endif

    func fetchComments(
        _ item: FeedItem,
        cursor: Int = 0
    ) async throws -> CommentPage {
        try await prepare()
        var lastError: Error?
        if let page = try? await fetchCommentsUsingBundledScript(
            item,
            cursor: cursor
        ), page.status == 200,
           !page.items.isEmpty || !page.hasMore {
            return page
        }
        do {
            return try await fetchCommentsUsingSwiftFallback(
                item,
                cursor: cursor
            )
        } catch {
            lastError = error
        }
        do {
            return try await fetchCommentsUsingWebKitFallback(
                item,
                cursor: cursor
            )
        } catch {
            throw lastError ?? error
        }
    }

    func fetchCommentReplies(
        _ item: FeedItem,
        commentID: String,
        cursor: Int = 0
    ) async throws -> CommentPage {
        try await prepare()
        let arguments = [
            "id": item.id,
            "commentID": commentID,
            "cursor": String(cursor)
        ]
        var lastError: Error?
        do {
            let data = try await scriptEngine.run(
                prelude: DouyinScripts.prelude,
                body: DouyinScripts.commentReplies,
                arguments: arguments,
                requestHandler: { [weak self] request in
                    guard let self else {
                        return DouyinJSResponse(status: -1, body: "", url: "", headers: "")
                    }
                    return await self.performScriptRequest(request)
                }
            )
            let page = try JSONDecoder().decode(CommentPage.self, from: data)
            if page.status == 200 {
                if !page.items.isEmpty || !page.hasMore {
                    return page
                }
            }
            throw DouyinClientError.blocked(page.status)
        } catch {
            lastError = error
        }
        do {
            let data = try await webKitRead(
                pageURL: DouyinQueryBuilder.host + "/jingxuan",
                cookies: sessionCookies,
                prelude: DouyinScripts.prelude,
                body: DouyinScripts.commentReplies,
                arguments: arguments
            )
            let page = try JSONDecoder().decode(CommentPage.self, from: data)
            guard page.status == 200 else {
                throw DouyinClientError.blocked(page.status)
            }
            return page
        } catch {
            throw lastError ?? error
        }
    }

    func fetchCommentEmojis() async throws -> [DouyinCommentEmoji] {
        try await prepare()
        var lastError: Error?
        do {
            let data = try await scriptEngine.run(
                prelude: DouyinScripts.prelude,
                body: DouyinScripts.commentEmoji,
                arguments: [:],
                requestHandler: { [weak self] request in
                    guard let self else {
                        return DouyinJSResponse(status: -1, body: "", url: "", headers: "")
                    }
                    return await self.performScriptRequest(request)
                }
            )
            let page = try JSONDecoder().decode(DouyinCommentEmojiPage.self, from: data)
            guard page.status == 200 else {
                throw DouyinClientError.blocked(page.status)
            }
            return page.items
        } catch {
            lastError = error
        }
        do {
            let data = try await webKitRead(
                pageURL: DouyinQueryBuilder.host + "/jingxuan",
                cookies: sessionCookies,
                prelude: DouyinScripts.prelude,
                body: DouyinScripts.commentEmoji,
                arguments: [:]
            )
            let page = try JSONDecoder().decode(DouyinCommentEmojiPage.self, from: data)
            guard page.status == 200 else {
                throw DouyinClientError.blocked(page.status)
            }
            return page.items
        } catch {
            throw lastError ?? error
        }
    }

    func translateComment(
        _ comment: CommentItem,
        on item: FeedItem
    ) async throws -> String {
        try await prepare()
        let arguments = [
            "commentID": comment.id,
            "text": comment.text,
            "targetLanguage": "zh"
        ]
        var lastError: Error?
        do {
            let data = try await scriptEngine.run(
                prelude: DouyinScripts.prelude,
                body: DouyinScripts.commentTranslation,
                arguments: arguments,
                requestHandler: { [weak self] request in
                    guard let self else {
                        return DouyinJSResponse(status: -1, body: "", url: "", headers: "")
                    }
                    return await self.performScriptRequest(request)
                }
            )
            return try Self.decodeTranslation(data)
        } catch {
            lastError = error
        }
        do {
            let data = try await webKitRead(
                pageURL: DouyinQueryBuilder.host + "/jingxuan",
                cookies: sessionCookies,
                prelude: DouyinScripts.prelude,
                body: DouyinScripts.commentTranslation,
                arguments: arguments
            )
            return try Self.decodeTranslation(data)
        } catch {
            throw lastError ?? error
        }
    }

    private nonisolated static func decodeTranslation(_ data: Data) throws -> String {
        let page = try JSONDecoder().decode(DouyinTranslationPage.self, from: data)
        guard page.status == 200 else {
            throw DouyinClientError.blocked(page.status)
        }
        guard page.code == 0 else {
            throw DouyinClientError.actionDenied(
                page.message?.isEmpty == false ? page.message! : "评论翻译失败"
            )
        }
        guard let text = page.text?.trimmingCharacters(in: .whitespacesAndNewlines),
              !text.isEmpty else {
            throw DouyinClientError.malformedResponse
        }
        return text
    }

    func fetchDanmaku(
        for item: FeedItem,
        durationMilliseconds: Int,
        startMilliseconds: Int = 0,
        endMilliseconds: Int? = nil
    ) async throws -> [DouyinDanmakuItem] {
        try await prepare()
        let duration = max(durationMilliseconds, 15_000)
        let start = min(max(0, startMilliseconds), duration)
        let end = min(
            max(start, endMilliseconds ?? duration),
            duration
        )
        let arguments = [
            "id": item.id,
            "duration": String(duration),
            "startTime": String(start),
            "endTime": String(end)
        ]
        var lastError: Error?
        do {
            let data = try await scriptEngine.run(
                prelude: DouyinScripts.prelude,
                body: DouyinScripts.danmaku,
                arguments: arguments,
                requestHandler: { [weak self] request in
                    guard let self else {
                        return DouyinJSResponse(status: -1, body: "", url: "", headers: "")
                    }
                    return await self.performScriptRequest(request)
                }
            )
            let page = try JSONDecoder().decode(DouyinDanmakuPage.self, from: data)
            guard page.status == 200 else {
                throw DouyinClientError.blocked(page.status)
            }
            return page.items
        } catch {
            lastError = error
        }
        do {
            let data = try await webKitRead(
                pageURL: DouyinQueryBuilder.host + "/jingxuan",
                cookies: sessionCookies,
                prelude: DouyinScripts.prelude,
                body: DouyinScripts.danmaku,
                arguments: arguments
            )
            let page = try JSONDecoder().decode(DouyinDanmakuPage.self, from: data)
            guard page.status == 200 else {
                throw DouyinClientError.blocked(page.status)
            }
            return page.items
        } catch {
            throw lastError ?? error
        }
    }

    @discardableResult
    func publishDanmaku(
        _ text: String,
        on item: FeedItem,
        offset: Double
    ) async throws -> DouyinDanmakuItem {
        try requireLogin()
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else {
            throw DouyinClientError.actionDenied("弹幕内容不能为空")
        }
        let milliseconds = Int(max(0, offset) * 1_000)
        let (data, status) = try await signedPostForm(
            path: "/aweme/v1/web/danmaku/post_v2/",
            extra: [
                ("item_id", item.id),
                ("offset_time", String(milliseconds)),
                ("text", text),
                ("user_id", ""),
                ("enter_from", "video_detail"),
                ("previous_page", "video_detail")
            ],
            form: [],
            referer: DouyinQueryBuilder.host + "/video/" + item.id
        )
        try validateAction(data: data, status: status)
        let decoded = try? JSONDecoder().decode(RawDanmakuPublishPage.self, from: data)
        let payload = decoded?.danmaku
        return DouyinDanmakuItem(
            id: payload?.danmakuID?.value
                ?? decoded?.danmakuID?.value
                ?? UUID().uuidString,
            text: text,
            offset: offset
        )
    }

    func search(_ keyword: String, cursor: String = "0") async throws -> DouyinSearchPage {
        try await retryingSearchVerification {
            try await searchOnce(keyword, cursor: cursor)
        }
    }

    private func searchOnce(
        _ keyword: String,
        cursor: String
    ) async throws -> DouyinSearchPage {
        try await prepare()
        var lastError: Error?
        do {
            try await searchRequestGate.waitForTurn()
            let data = try await scriptEngine.run(
                prelude: DouyinScripts.prelude,
                body: DouyinScripts.search,
                arguments: ["keyword": keyword, "cursor": cursor],
                requestHandler: { [weak self] request in
                    guard let self else {
                        return DouyinJSResponse(status: -1, body: "", url: "", headers: "")
                    }
                    return await self.performScriptRequest(request)
                }
            )
            let page = try JSONDecoder().decode(DouyinSearchPage.self, from: data)
            #if DEBUG
            print(
                "DOUTV_SEARCH js status=\(page.status) code=\(page.code.map(String.init) ?? "-") " +
                "items=\(page.items.count) users=\(page.users?.count ?? 0) " +
                "verify=\(page.verify) message=\(page.message ?? "-")"
            )
            #endif
            try validateSearchPage(
                status: page.status,
                code: page.code,
                message: page.message,
                verify: page.verify
            )
            return page
        } catch {
            lastError = error
        }
        do {
            try await searchRequestGate.waitForTurn()
            return try await searchUsingWebKitFallback(
                keyword: keyword,
                cursor: cursor
            )
        } catch {
            throw preferredSearchError(primary: lastError, fallback: error)
        }
    }

    private func searchUsingWebKitFallback(
        keyword: String,
        cursor: String
    ) async throws -> DouyinSearchPage {
        let data = try await webKitRead(
            pageURL: searchPageURL(keyword: keyword, scope: .general),
            cookies: sessionCookies,
            prelude: DouyinScripts.prelude,
            body: DouyinScripts.search,
            arguments: ["keyword": keyword, "cursor": cursor]
        )
        let page = try JSONDecoder().decode(DouyinSearchPage.self, from: data)
        #if DEBUG
        print(
            "DOUTV_SEARCH webkit status=\(page.status) code=\(page.code.map(String.init) ?? "-") " +
            "items=\(page.items.count) users=\(page.users?.count ?? 0) " +
            "verify=\(page.verify) message=\(page.message ?? "-")"
        )
        #endif
        try validateSearchPage(
            status: page.status,
            code: page.code,
            message: page.message,
            verify: page.verify
        )
        return page
    }

    func searchUsers(
        _ keyword: String,
        cursor: String = "0"
    ) async throws -> DouyinSearchUserPage {
        try await retryingSearchVerification {
            try await searchUsersOnce(keyword, cursor: cursor)
        }
    }

    private func searchUsersOnce(
        _ keyword: String,
        cursor: String
    ) async throws -> DouyinSearchUserPage {
        try await prepare()
        var lastError: Error?
        do {
            try await searchRequestGate.waitForTurn()
            let data = try await scriptEngine.run(
                prelude: DouyinScripts.prelude,
                body: DouyinScripts.searchUsers,
                arguments: ["keyword": keyword, "cursor": cursor],
                requestHandler: { [weak self] request in
                    guard let self else {
                        return DouyinJSResponse(
                            status: -1,
                            body: "",
                            url: "",
                            headers: ""
                        )
                    }
                    return await self.performScriptRequest(request)
                }
            )
            let page = try JSONDecoder().decode(
                DouyinSearchUserPage.self,
                from: data
            )
            #if DEBUG
            print(
                "DOUTV_SEARCH users-js status=\(page.status) " +
                "code=\(page.code.map(String.init) ?? "-") " +
                "items=\(page.items.count) " +
                "verify=\(page.verify.map(String.init) ?? "-") " +
                "message=\(page.message ?? "-")"
            )
            #endif
            try validateSearchPage(
                status: page.status,
                code: page.code,
                message: page.message,
                verify: page.verify
            )
            return page
        } catch {
            lastError = error
        }
        do {
            try await searchRequestGate.waitForTurn()
            let data = try await webKitRead(
                pageURL: searchPageURL(keyword: keyword, scope: .users),
                cookies: sessionCookies,
                prelude: DouyinScripts.prelude,
                body: DouyinScripts.searchUsers,
                arguments: ["keyword": keyword, "cursor": cursor]
            )
            let page = try JSONDecoder().decode(
                DouyinSearchUserPage.self,
                from: data
            )
            #if DEBUG
            print(
                "DOUTV_SEARCH users-webkit status=\(page.status) " +
                "code=\(page.code.map(String.init) ?? "-") " +
                "items=\(page.items.count) " +
                "verify=\(page.verify.map(String.init) ?? "-") " +
                "message=\(page.message ?? "-")"
            )
            #endif
            try validateSearchPage(
                status: page.status,
                code: page.code,
                message: page.message,
                verify: page.verify
            )
            return page
        } catch {
            throw preferredSearchError(primary: lastError, fallback: error)
        }
    }

    func searchLive(
        _ keyword: String,
        cursor: String = "0"
    ) async throws -> DouyinSearchLivePage {
        try await retryingSearchVerification {
            try await searchLiveOnce(keyword, cursor: cursor)
        }
    }

    private func searchLiveOnce(
        _ keyword: String,
        cursor: String
    ) async throws -> DouyinSearchLivePage {
        try await prepare()
        var lastError: Error?
        do {
            try await searchRequestGate.waitForTurn()
            let data = try await scriptEngine.run(
                prelude: DouyinScripts.prelude,
                body: DouyinScripts.searchLive,
                arguments: ["keyword": keyword, "cursor": cursor],
                requestHandler: { [weak self] request in
                    guard let self else {
                        return DouyinJSResponse(
                            status: -1,
                            body: "",
                            url: "",
                            headers: ""
                        )
                    }
                    return await self.performScriptRequest(request)
                }
            )
            let page = try JSONDecoder().decode(
                DouyinSearchLivePage.self,
                from: data
            )
            #if DEBUG
            print(
                "DOUTV_SEARCH live-js status=\(page.status) " +
                "code=\(page.code.map(String.init) ?? "-") " +
                "items=\(page.items.count) " +
                "verify=\(page.verify.map(String.init) ?? "-") " +
                "message=\(page.message ?? "-")"
            )
            #endif
            try validateSearchPage(
                status: page.status,
                code: page.code,
                message: page.message,
                verify: page.verify
            )
            return page
        } catch {
            lastError = error
        }
        do {
            try await searchRequestGate.waitForTurn()
            let data = try await webKitRead(
                pageURL: searchPageURL(keyword: keyword, scope: .live),
                cookies: sessionCookies,
                prelude: DouyinScripts.prelude,
                body: DouyinScripts.searchLive,
                arguments: ["keyword": keyword, "cursor": cursor]
            )
            let page = try JSONDecoder().decode(
                DouyinSearchLivePage.self,
                from: data
            )
            #if DEBUG
            print(
                "DOUTV_SEARCH live-webkit status=\(page.status) " +
                "code=\(page.code.map(String.init) ?? "-") " +
                "items=\(page.items.count) " +
                "verify=\(page.verify.map(String.init) ?? "-") " +
                "message=\(page.message ?? "-")"
            )
            #endif
            try validateSearchPage(
                status: page.status,
                code: page.code,
                message: page.message,
                verify: page.verify
            )
            return page
        } catch {
            throw preferredSearchError(primary: lastError, fallback: error)
        }
    }

    private func searchPageURL(
        keyword: String,
        scope: DouyinSearchScope
    ) -> String {
        let pathCharacters = CharacterSet.urlPathAllowed
            .subtracting(CharacterSet(charactersIn: "/?#"))
        let encodedKeyword = keyword.addingPercentEncoding(
            withAllowedCharacters: pathCharacters
        ) ?? keyword
        let type: String
        switch scope {
        case .general: type = "general"
        case .videos: type = "video"
        case .users: type = "user"
        case .live: type = "live"
        }
        return "\(DouyinQueryBuilder.host)/search/\(encodedKeyword)?type=\(type)"
    }

    func validateSearchPage(
        status: Int,
        code: Int?,
        message: String?,
        verify: Bool?
    ) throws {
        if code == 8
            || code == 2483
            || (message ?? "").contains("未登录")
            || (message ?? "").contains("请先登录") {
            throw DouyinClientError.actionDenied("请先登录抖音再搜索")
        }
        if verify == true {
            throw DouyinClientError.searchVerificationRequired
        }
        guard status == 200 else {
            throw DouyinClientError.blocked(status)
        }
    }

    private func retryingSearchVerification<T>(
        _ operation: () async throws -> T
    ) async throws -> T {
        let retryDelays: [Duration] = [.seconds(3), .seconds(6)]
        var lastError: Error?
        for attempt in 0...retryDelays.count {
            if attempt > 0 {
                try await Task.sleep(for: retryDelays[attempt - 1])
                try Task.checkCancellation()
                #if DEBUG
                print("DOUTV_SEARCH retry=\(attempt) reason=verify_check")
                #endif
            }
            do {
                return try await operation()
            } catch let error as DouyinClientError {
                guard
                    case .searchVerificationRequired = error,
                    attempt < retryDelays.count
                else {
                    throw error
                }
                lastError = error
            } catch {
                throw error
            }
        }
        throw lastError ?? DouyinClientError.searchVerificationRequired
    }

    private func preferredSearchError(
        primary: Error?,
        fallback: Error
    ) -> Error {
        if case .searchVerificationRequired? = fallback as? DouyinClientError {
            return fallback
        }
        return primary ?? fallback
    }

    func fetchHotSearch() async throws -> [DouyinHotSearchWord] {
        try await prepare()
        var lastError: Error?
        do {
            let data = try await scriptEngine.run(
                prelude: DouyinScripts.prelude,
                body: DouyinScripts.hotSearch,
                arguments: [:],
                requestHandler: { [weak self] request in
                    guard let self else {
                        return DouyinJSResponse(status: -1, body: "", url: "", headers: "")
                    }
                    return await self.performScriptRequest(request)
                }
            )
            let page = try JSONDecoder().decode(DouyinHotSearchPage.self, from: data)
            guard page.status == 200, !page.items.isEmpty else {
                throw DouyinClientError.blocked(page.status)
            }
            return page.items
        } catch {
            lastError = error
        }
        do {
            let data = try await webKitRead(
                pageURL: DouyinQueryBuilder.host + "/jingxuan",
                cookies: sessionCookies,
                prelude: DouyinScripts.prelude,
                body: DouyinScripts.hotSearch,
                arguments: [:]
            )
            let page = try JSONDecoder().decode(DouyinHotSearchPage.self, from: data)
            guard page.status == 200, !page.items.isEmpty else {
                throw DouyinClientError.blocked(page.status)
            }
            return page.items
        } catch {
            throw lastError ?? error
        }
    }

    func fetchSearchSuggestions(_ keyword: String) async throws -> [String] {
        let keyword = keyword.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !keyword.isEmpty else { return [] }
        try await prepare()
        var lastError: Error?
        do {
            let data = try await scriptEngine.run(
                prelude: DouyinScripts.prelude,
                body: DouyinScripts.searchSuggestions,
                arguments: ["keyword": keyword],
                requestHandler: { [weak self] request in
                    guard let self else {
                        return DouyinJSResponse(status: -1, body: "", url: "", headers: "")
                    }
                    return await self.performScriptRequest(request)
                }
            )
            let page = try JSONDecoder().decode(DouyinSuggestionPage.self, from: data)
            guard page.status == 200 else {
                throw DouyinClientError.blocked(page.status)
            }
            return page.items
        } catch {
            lastError = error
        }
        do {
            let data = try await webKitRead(
                pageURL: DouyinQueryBuilder.host + "/jingxuan",
                cookies: sessionCookies,
                prelude: DouyinScripts.prelude,
                body: DouyinScripts.searchSuggestions,
                arguments: ["keyword": keyword]
            )
            let page = try JSONDecoder().decode(DouyinSuggestionPage.self, from: data)
            guard page.status == 200 else {
                throw DouyinClientError.blocked(page.status)
            }
            return page.items
        } catch {
            throw lastError ?? error
        }
    }

    func fetchFollowing(cursor: String = "0") async throws -> DouyinFollowingPage {
        try await prepare()
        guard sessionCookies.isLoggedIn else {
            throw DouyinClientError.actionDenied("请先登录抖音再查看关注流")
        }
        if FollowingFeedPolicy.requiresSessionValidation(cursor: cursor) {
            // The web Following endpoint silently falls back to guest
            // recommendations for an expired persisted Cookie. DouDuo proves
            // the live account session before trusting the first page.
            _ = try await fetchSelfProfile()
        }
        var lastError: Error?
        do {
            let data = try await scriptEngine.run(
                prelude: DouyinScripts.prelude,
                body: DouyinScripts.following,
                arguments: ["cursor": cursor],
                requestHandler: { [weak self] request in
                    guard let self else {
                        return DouyinJSResponse(status: -1, body: "", url: "", headers: "")
                    }
                    return await self.performScriptRequest(request)
                }
            )
            let page = try JSONDecoder().decode(DouyinFollowingPage.self, from: data)
            if page.status == 200 {
                return page
            }
            lastError = DouyinClientError.blocked(page.status)
        } catch {
            lastError = error
        }
        do {
            let data = try await webKitRead(
                pageURL: DouyinQueryBuilder.host + "/jingxuan",
                cookies: sessionCookies,
                prelude: DouyinScripts.prelude,
                body: DouyinScripts.following,
                arguments: ["cursor": cursor]
            )
            let page = try JSONDecoder().decode(DouyinFollowingPage.self, from: data)
            guard page.status == 200 else {
                throw DouyinClientError.blocked(page.status)
            }
            return page
        } catch {
            throw lastError ?? error
        }
    }

    func fetchRelationUsers(
        _ kind: FeedRelationKind,
        uid: String,
        secUid: String,
        cursor: FeedRelationCursor
    ) async throws -> FeedRelationPage {
        try await prepare()
        guard sessionCookies.isLoggedIn else {
            throw DouyinClientError.actionDenied("请先登录抖音再查看\(kind.title)列表")
        }
        let arguments = [
            "kind": kind.rawValue,
            "uid": uid,
            "secUid": secUid,
            "offset": String(cursor.offset),
            "maxTime": String(cursor.maxTime),
            "minTime": String(cursor.minTime),
            "dtrait": DouTVDeviceTrait.session
        ]
        var lastError: Error?
        do {
            let data = try await scriptEngine.run(
                prelude: DouyinScripts.prelude,
                body: DouyinScripts.followList,
                arguments: arguments,
                requestHandler: { [weak self] request in
                    guard let self else {
                        return DouyinJSResponse(status: -1, body: "", url: "", headers: "")
                    }
                    return await self.performScriptRequest(request)
                }
            )
            let page = try JSONDecoder().decode(FeedRelationPage.self, from: data)
            try validateRelationPage(page)
            return page
        } catch {
            lastError = error
        }
        let pageURL = DouyinQueryBuilder.host + "/jingxuan"
        for attempt in 0..<2 {
            do {
                let data = try await webKitRead(
                    pageURL: pageURL,
                    cookies: sessionCookies,
                    prelude: DouyinScripts.prelude,
                    body: DouyinScripts.followList,
                    arguments: arguments,
                    reuseCurrentPage: true
                )
                let page = try JSONDecoder().decode(FeedRelationPage.self, from: data)
                try validateRelationPage(page)
                return page
            } catch {
                lastError = error
                if attempt == 0 {
                    try await Task.sleep(for: .milliseconds(350))
                }
            }
        }
        throw lastError ?? DouyinClientError.malformedResponse
    }

    private func validateRelationPage(_ page: FeedRelationPage) throws {
        if page.message?.contains("未登录") == true {
            throw DouyinClientError.actionDenied("请先登录抖音再查看关注关系")
        }
        guard page.status == 200 else {
            throw DouyinClientError.blocked(page.status)
        }
        if page.items.isEmpty, page.hasMore {
            throw DouyinClientError.malformedResponse
        }
    }

    func fetchCollectionTopics(
        _ kind: DouyinCollectionKind,
        cursor: String = "0"
    ) async throws -> DouyinCollectionTopicPage {
        try await prepare()
        guard sessionCookies.isLoggedIn else {
            throw DouyinClientError.actionDenied("请先登录抖音再查看收藏\(kind.title)")
        }
        let arguments = [
            "kind": kind.rawValue,
            "cursor": cursor,
            "dtrait": DouTVDeviceTrait.session
        ]
        var lastError: Error?
        do {
            let data = try await scriptEngine.run(
                prelude: DouyinScripts.prelude,
                body: DouyinScripts.collectionTopics,
                arguments: arguments,
                requestHandler: { [weak self] request in
                    guard let self else {
                        return DouyinJSResponse(status: -1, body: "", url: "", headers: "")
                    }
                    return await self.performScriptRequest(request)
                }
            )
            let page = try JSONDecoder().decode(
                DouyinCollectionTopicPage.self,
                from: data
            )
            guard page.status == 200 else {
                throw DouyinClientError.blocked(page.status)
            }
            return page
        } catch {
            lastError = error
        }
        do {
            let data = try await webKitRead(
                pageURL: DouyinQueryBuilder.host + "/jingxuan",
                cookies: sessionCookies,
                prelude: DouyinScripts.prelude,
                body: DouyinScripts.collectionTopics,
                arguments: arguments
            )
            let page = try JSONDecoder().decode(
                DouyinCollectionTopicPage.self,
                from: data
            )
            guard page.status == 200 else {
                throw DouyinClientError.blocked(page.status)
            }
            return page
        } catch {
            throw lastError ?? error
        }
    }

    func fetchCollectionVideos(
        _ kind: DouyinCollectionKind,
        topicID: String,
        cursor: String = "0"
    ) async throws -> FeedPage {
        try await prepare()
        let arguments = [
            "kind": kind.rawValue,
            "topicID": topicID,
            "cursor": cursor,
            "dtrait": DouTVDeviceTrait.session
        ]
        var lastError: Error?
        do {
            let data = try await scriptEngine.run(
                prelude: DouyinScripts.prelude,
                body: DouyinScripts.collectionVideos,
                arguments: arguments,
                requestHandler: { [weak self] request in
                    guard let self else {
                        return DouyinJSResponse(status: -1, body: "", url: "", headers: "")
                    }
                    return await self.performScriptRequest(request)
                }
            )
            let page = try JSONDecoder().decode(FeedPage.self, from: data)
            if page.status == 200 {
                let message = page.message?
                    .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                if !page.items.isEmpty
                    || (!page.hasMore && message.isEmpty) {
                    return page
                }
            }
            throw DouyinClientError.blocked(page.status)
        } catch {
            lastError = error
        }
        do {
            let data = try await webKitRead(
                pageURL: DouyinQueryBuilder.host + "/jingxuan",
                cookies: sessionCookies,
                prelude: DouyinScripts.prelude,
                body: DouyinScripts.collectionVideos,
                arguments: arguments
            )
            let page = try JSONDecoder().decode(FeedPage.self, from: data)
            guard page.status == 200 else {
                throw DouyinClientError.blocked(page.status)
            }
            return page
        } catch {
            throw lastError ?? error
        }
    }

    func fetchLibraryPage(
        _ kind: DouyinLibraryKind,
        cursor: String = "0"
    ) async throws -> FeedPage {
        try await prepare()
        guard sessionCookies.isLoggedIn else {
            throw DouyinClientError.actionDenied("请先登录抖音再查看\(kind.title)")
        }
        let secUid = [.posts, .likes].contains(kind)
            ? try await fetchSelfSecUid()
            : ""
        let arguments: [String: String] = [
            "kind": kind.rawValue,
            "cursor": cursor,
            "secUid": secUid,
            "dtrait": DouTVDeviceTrait.session
        ]

        var lastError: Error?
        do {
            let data = try await scriptEngine.run(
                prelude: DouyinScripts.prelude,
                body: DouyinScripts.library,
                arguments: arguments,
                requestHandler: { [weak self] request in
                    guard let self else {
                        return DouyinJSResponse(status: -1, body: "", url: "", headers: "")
                    }
                    return await self.performScriptRequest(request)
                }
            )
            let page = try JSONDecoder().decode(FeedPage.self, from: data)
            try validateLibraryPage(page, kind: kind)
            return page
        } catch {
            lastError = error
        }

        do {
            let data = try await webKitRead(
                pageURL: DouyinQueryBuilder.host + "/jingxuan",
                cookies: sessionCookies,
                prelude: DouyinScripts.prelude,
                body: DouyinScripts.library,
                arguments: arguments
            )
            let page = try JSONDecoder().decode(FeedPage.self, from: data)
            try validateLibraryPage(page, kind: kind)
            return page
        } catch {
            throw lastError ?? error
        }
    }

    private func fetchSelfSecUid() async throws -> String {
        if let selfSecUidCache, !selfSecUidCache.isEmpty {
            return selfSecUidCache
        }
        var lastError: Error?

        do {
            let data = try await scriptEngine.run(
                prelude: DouyinScripts.prelude,
                body: DouyinScripts.selfSecUid,
                arguments: [:],
                requestHandler: { [weak self] request in
                    guard let self else {
                        return DouyinJSResponse(status: -1, body: "", url: "", headers: "")
                    }
                    return await self.performScriptRequest(request)
                }
            )
            if let secUid = try decodeSelfSecUid(data, kind: .likes) {
                selfSecUidCache = secUid
                return secUid
            }
        } catch {
            lastError = error
        }

        do {
            let data = try await webKitRead(
                pageURL: DouyinQueryBuilder.host + "/jingxuan",
                cookies: sessionCookies,
                prelude: DouyinScripts.prelude,
                body: DouyinScripts.selfSecUid,
                arguments: [:]
            )
            if let secUid = try decodeSelfSecUid(data, kind: .likes) {
                selfSecUidCache = secUid
                return secUid
            }
        } catch {
            throw lastError ?? error
        }

        throw lastError ?? DouyinClientError.malformedResponse
    }

    func fetchSelfProfile() async throws -> FeedUserProfile {
        try await prepare()
        guard sessionCookies.isLoggedIn else {
            throw DouyinClientError.actionDenied("请先登录抖音")
        }
        var lastError: Error?

        do {
            let data = try await scriptEngine.run(
                prelude: DouyinScripts.prelude,
                body: DouyinScripts.selfProfile,
                arguments: [:],
                requestHandler: { [weak self] request in
                    guard let self else {
                        return DouyinJSResponse(status: -1, body: "", url: "", headers: "")
                    }
                    return await self.performScriptRequest(request)
                }
            )
            return try decodeSelfProfile(data)
        } catch let error as DouyinClientError {
            if case .actionDenied = error {
                throw error
            }
            lastError = error
        } catch {
            lastError = error
        }

        do {
            let data = try await webKitRead(
                pageURL: DouyinQueryBuilder.host + "/jingxuan",
                cookies: sessionCookies,
                prelude: DouyinScripts.prelude,
                body: DouyinScripts.selfProfile,
                arguments: [:]
            )
            return try decodeSelfProfile(data)
        } catch {
            throw lastError ?? error
        }
    }

    private func decodeSelfProfile(_ data: Data) throws -> FeedUserProfile {
        let page = try JSONDecoder().decode(AuthorProfilePage.self, from: data)
        if let user = page.user {
            selfSecUidCache = user.secUid
            return user
        }
        if DouyinSessionValidation.isExplicitLoginFailure(
            status: page.status,
            code: page.code,
            message: page.message
        ) {
            expireLoginSession()
            throw DouyinClientError.actionDenied(
                "抖音登录已失效，请重新登录"
            )
        }
        if page.status < 0 {
            throw DouyinClientError.network(
                page.message ?? "账号资料请求失败"
            )
        }
        throw DouyinClientError.blocked(page.status)
    }

    private func expireLoginSession() {
        clearAuthenticationSession()
    }

    private func decodeSelfSecUid(
        _ data: Data,
        kind: DouyinLibraryKind
    ) throws -> String? {
        let response = try JSONDecoder().decode(DouyinSelfSecUidPage.self, from: data)
        if response.code == 8 || (response.message ?? "").contains("未登录") {
            throw DouyinClientError.actionDenied("请先登录抖音再查看\(kind.title)")
        }
        guard response.status == 200 else {
            throw DouyinClientError.blocked(response.status)
        }
        let secUid = response.secUid.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !secUid.isEmpty else { return nil }
        return secUid
    }

    private func validateLibraryPage(
        _ page: FeedPage,
        kind: DouyinLibraryKind
    ) throws {
        if page.message?.contains("未登录") == true {
            throw DouyinClientError.actionDenied("请先登录抖音再查看\(kind.title)")
        }
        guard page.status == 200 else {
            throw DouyinClientError.blocked(page.status)
        }
        if page.items.isEmpty, page.hasMore {
            throw DouyinClientError.malformedResponse
        }
    }

    func fetchAuthorPosts(secUid: String, cursor: String = "0") async throws -> FeedPage {
        try await prepare()
        var nativeError: Error?
        do {
            let data = try await scriptEngine.run(
                prelude: DouyinScripts.prelude,
                body: DouyinScripts.authorPosts,
                arguments: [
                    "secUid": secUid,
                    "cursor": cursor,
                    "dtrait": DouTVDeviceTrait.session
                ],
                requestHandler: { [weak self] request in
                    guard let self else {
                        return DouyinJSResponse(status: -1, body: "", url: "", headers: "")
                    }
                    return await self.performScriptRequest(request)
                }
            )
            let page = try JSONDecoder().decode(FeedPage.self, from: data)
            if page.status == 200 {
                let message = page.message?
                    .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                if !page.items.isEmpty
                    || (!page.hasMore && message.isEmpty) {
                    return page
                }
            }
            nativeError = DouyinClientError.blocked(page.status)
        } catch {
            nativeError = error
        }

        do {
            let data = try await webKitRead(
                pageURL: DouyinQueryBuilder.host + "/jingxuan",
                cookies: sessionCookies,
                prelude: DouyinScripts.prelude,
                body: DouyinScripts.authorPosts,
                arguments: [
                    "secUid": secUid,
                    "cursor": cursor,
                    "dtrait": DouTVDeviceTrait.session
                ]
            )
            let page = try JSONDecoder().decode(FeedPage.self, from: data)
            guard page.status == 200 else {
                throw DouyinClientError.blocked(page.status)
            }
            return page
        } catch {
            throw nativeError ?? error
        }
    }

    func fetchRelatedVideos(for item: FeedItem) async throws -> FeedPage {
        try await prepare()
        let arguments = [
            "id": item.id,
            "dtrait": DouTVDeviceTrait.session
        ]
        var lastError: Error?
        do {
            let data = try await scriptEngine.run(
                prelude: DouyinScripts.prelude,
                body: DouyinScripts.relatedVideos,
                arguments: arguments,
                requestHandler: { [weak self] request in
                    guard let self else {
                        return DouyinJSResponse(status: -1, body: "", url: "", headers: "")
                    }
                    return await self.performScriptRequest(request)
                }
            )
            let page = try JSONDecoder().decode(FeedPage.self, from: data)
            if page.status == 200 {
                let message = page.message?
                    .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                if !page.items.isEmpty
                    || (!page.hasMore && message.isEmpty) {
                    return page
                }
            }
            throw DouyinClientError.blocked(page.status)
        } catch {
            lastError = error
        }
        do {
            let data = try await webKitRead(
                pageURL: DouyinQueryBuilder.host + "/jingxuan",
                cookies: sessionCookies,
                prelude: DouyinScripts.prelude,
                body: DouyinScripts.relatedVideos,
                arguments: arguments
            )
            let page = try JSONDecoder().decode(FeedPage.self, from: data)
            guard page.status == 200 else {
                throw DouyinClientError.blocked(page.status)
            }
            return page
        } catch {
            throw lastError ?? error
        }
    }

    func fetchNotices(
        group: DouyinNoticeGroup = .all,
        maxTime: Double = 0,
        markRead: Bool = false
    ) async throws -> DouyinNoticePage {
        try await prepare()
        guard sessionCookies.isLoggedIn else {
            throw DouyinClientError.actionDenied("请先登录抖音再查看消息")
        }
        let arguments = [
            "group": String(group.rawValue),
            "maxTime": String(Int(maxTime)),
            "markRead": markRead ? "1" : "0",
            "dtrait": DouTVDeviceTrait.session
        ]
        var lastError: Error?
        do {
            let data = try await scriptEngine.run(
                prelude: DouyinScripts.prelude,
                body: DouyinScripts.notices,
                arguments: arguments,
                requestHandler: { [weak self] request in
                    guard let self else {
                        return DouyinJSResponse(status: -1, body: "", url: "", headers: "")
                    }
                    return await self.performScriptRequest(request)
                }
            )
            let page = try JSONDecoder().decode(DouyinNoticePage.self, from: data)
            guard page.status == 200 else {
                throw DouyinClientError.blocked(page.status)
            }
            return page
        } catch {
            lastError = error
        }
        do {
            let data = try await webKitRead(
                pageURL: DouyinQueryBuilder.host + "/user/self",
                cookies: sessionCookies,
                prelude: DouyinScripts.prelude,
                body: DouyinScripts.notices,
                arguments: arguments
            )
            let page = try JSONDecoder().decode(DouyinNoticePage.self, from: data)
            guard page.status == 200 else {
                throw DouyinClientError.blocked(page.status)
            }
            return page
        } catch {
            throw lastError ?? error
        }
    }

    func fetchVideoDetail(id: String) async throws -> FeedItem {
        guard sessionCookies.isLoggedIn else {
            throw DouyinClientError.actionDenied("请先登录抖音再查看作品详情")
        }
        try await prepare()
        let arguments = [
            "id": id,
            "dtrait": DouTVDeviceTrait.session
        ]
        var lastError: Error?
        do {
            let data = try await scriptEngine.run(
                prelude: DouyinScripts.prelude,
                body: DouyinScripts.videoDetail,
                arguments: arguments,
                requestHandler: { [weak self] request in
                    guard let self else {
                        return DouyinJSResponse(status: -1, body: "", url: "", headers: "")
                    }
                    return await self.performScriptRequest(request)
                }
            )
            if let item = try Self.decodeVideoDetail(data) {
                return item
            }
            lastError = DouyinClientError.malformedResponse
        } catch {
            lastError = error
        }
        do {
            let data = try await webKitRead(
                pageURL: DouyinQueryBuilder.host + "/jingxuan",
                cookies: sessionCookies,
                prelude: DouyinScripts.prelude,
                body: DouyinScripts.videoDetail,
                arguments: arguments
            )
            if let item = try Self.decodeVideoDetail(data) {
                return item
            }
            throw DouyinClientError.malformedResponse
        } catch {
            throw lastError ?? error
        }
    }

    private nonisolated static func decodeVideoDetail(_ data: Data) throws -> FeedItem? {
        let page = try JSONDecoder().decode(DouyinVideoDetailPage.self, from: data)
        guard page.status == 200 else {
            throw DouyinClientError.blocked(page.status)
        }
        guard let item = page.item, item.isPlayable else {
            return nil
        }
        return item
    }

    func fetchAuthorProfile(secUid: String) async throws -> FeedUserProfile {
        try await prepare()
        var lastError: Error?
        do {
            let data = try await scriptEngine.run(
                prelude: DouyinScripts.prelude,
                body: DouyinScripts.authorProfile,
                arguments: ["secUid": secUid],
                requestHandler: { [weak self] request in
                    guard let self else {
                        return DouyinJSResponse(status: -1, body: "", url: "", headers: "")
                    }
                    return await self.performScriptRequest(request)
                }
            )
            let page = try JSONDecoder().decode(AuthorProfilePage.self, from: data)
            if page.status == 200, let user = page.user {
                return user
            }
            lastError = DouyinClientError.network(
                page.message ?? "读取作者信息失败"
            )
        } catch {
            lastError = error
        }
        if let profile = try? await fetchLegacyAuthorProfile(
            secUid: secUid
        ) {
            return profile
        }
        do {
            let data = try await webKitRead(
                pageURL: DouyinQueryBuilder.host + "/user/" + secUid,
                cookies: sessionCookies,
                prelude: DouyinScripts.prelude,
                body: DouyinScripts.authorProfile,
                arguments: ["secUid": secUid]
            )
            let page = try JSONDecoder().decode(AuthorProfilePage.self, from: data)
            guard page.status == 200, let user = page.user else {
                throw DouyinClientError.network(page.message ?? "读取作者信息失败")
            }
            return user
        } catch {
            throw lastError ?? error
        }
    }

    private func fetchLegacyAuthorProfile(secUid: String) async throws -> FeedUserProfile {
        guard
            let encoded = secUid.addingPercentEncoding(
                withAllowedCharacters: .urlQueryAllowed
            ),
            let url = URL(
                string: DouyinQueryBuilder.host + "/web/api/v2/user/info/?sec_uid=" + encoded
            )
        else {
            throw DouyinClientError.malformedResponse
        }
        let (data, response) = try await request(
            url,
            referer: DouyinQueryBuilder.host + "/"
        )
        guard response.statusCode == 200 else {
            throw DouyinClientError.blocked(response.statusCode)
        }
        return try Self.parseLegacyAuthorProfile(data, fallbackSecUid: secUid)
    }

    nonisolated static func parseLegacyAuthorProfile(
        _ data: Data,
        fallbackSecUid: String
    ) throws -> FeedUserProfile {
        let decoded = try JSONDecoder().decode(LegacyAuthorProfilePage.self, from: data)
        guard decoded.statusCode == 0, let user = decoded.userInfo else {
            throw DouyinClientError.malformedResponse
        }
        return user.profile(fallbackSecUid: fallbackSecUid)
    }

    nonisolated static func parsePublishedCommentID(
        _ data: Data
    ) -> String? {
        guard
            let root = try? JSONSerialization.jsonObject(with: data)
                as? [String: Any]
        else {
            return nil
        }
        let dataObject = root["data"] as? [String: Any]
        let candidates = [
            root["comment"] as? [String: Any],
            root["comment_info"] as? [String: Any],
            dataObject?["comment"] as? [String: Any],
            dataObject?["comment_info"] as? [String: Any]
        ].compactMap { $0 }
        for candidate in candidates {
            guard let raw = candidate["cid"] else { continue }
            if let value = raw as? String {
                let value = value.trimmingCharacters(in: .whitespacesAndNewlines)
                if !value.isEmpty, value != "0" {
                    return value
                }
            } else if let value = raw as? NSNumber {
                let integer = value.int64Value
                if integer > 0 {
                    return String(integer)
                }
            }
        }
        return nil
    }

    func setFollowed(
        uid: String,
        secUid: String,
        followed: Bool
    ) async throws {
        try requireLogin()
        let (data, status) = try await signedPostForm(
            path: "/aweme/v1/web/commit/follow/user/",
            extra: [],
            form: [
                ("user_id", uid),
                ("type", followed ? "1" : "0")
            ],
            referer: DouyinQueryBuilder.host + "/user/" + secUid
        )
        try validateAction(data: data, status: status)
    }

    func removeFollower(secUid: String) async throws {
        try requireLogin()
        let secUid = secUid.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !secUid.isEmpty else {
            throw DouyinClientError.actionDenied("没有找到这位粉丝的账号信息")
        }
        let (data, status) = try await signedPost(
            path: "/aweme/v1/web/remove/follower/",
            extra: [("sec_user_id", secUid)],
            body: Data(),
            contentType: "application/x-www-form-urlencoded; charset=UTF-8",
            referer: DouyinQueryBuilder.host + "/user/" + secUid
        )
        try validateAction(data: data, status: status)
    }

    func fetchLive(maxtime: String = "0") async throws -> DouyinLivePage {
        try await prepare()
        var lastError: Error?
        do {
            let data = try await scriptEngine.run(
                prelude: DouyinScripts.prelude,
                body: DouyinScripts.live,
                arguments: ["maxtime": maxtime],
                requestHandler: { [weak self] request in
                    guard let self else {
                        return DouyinJSResponse(status: -1, body: "", url: "", headers: "")
                    }
                    return await self.performScriptRequest(request)
                }
            )
            let page = try JSONDecoder().decode(DouyinLivePage.self, from: data)
            if page.status == 200 {
                return page
            }
            lastError = DouyinClientError.blocked(page.status)
        } catch {
            lastError = error
        }
        do {
            let data = try await webKitRead(
                pageURL: "https://live.douyin.com/",
                cookies: sessionCookies,
                prelude: DouyinScripts.prelude,
                body: DouyinScripts.live,
                arguments: ["maxtime": maxtime]
            )
            let page = try JSONDecoder().decode(DouyinLivePage.self, from: data)
            guard page.status == 200 else {
                throw DouyinClientError.blocked(page.status)
            }
            return page
        } catch {
            throw lastError ?? error
        }
    }

    func fetchFollowedLiveRooms() async throws -> DouyinLivePage {
        try await prepare()
        guard sessionCookies.isLoggedIn else {
            return DouyinLivePage(status: 200, items: [], message: nil)
        }
        var lastError: Error?
        do {
            let data = try await scriptEngine.run(
                prelude: DouyinScripts.prelude,
                body: DouyinScripts.followedLive,
                arguments: [:],
                requestHandler: { [weak self] request in
                    guard let self else {
                        return DouyinJSResponse(
                            status: -1,
                            body: "",
                            url: "",
                            headers: ""
                        )
                    }
                    return await self.performScriptRequest(request)
                }
            )
            let page = try JSONDecoder().decode(
                DouyinLivePage.self,
                from: data
            )
            guard page.status == 200 else {
                throw DouyinClientError.blocked(page.status)
            }
            return page
        } catch {
            lastError = error
        }
        do {
            let data = try await webKitRead(
                pageURL: "https://live.douyin.com/",
                cookies: sessionCookies,
                prelude: DouyinScripts.prelude,
                body: DouyinScripts.followedLive,
                arguments: [:]
            )
            let page = try JSONDecoder().decode(
                DouyinLivePage.self,
                from: data
            )
            guard page.status == 200 else {
                throw DouyinClientError.blocked(page.status)
            }
            return page
        } catch {
            throw lastError ?? error
        }
    }

    func fetchLiveChatMessages(
        in room: DouyinLiveRoom
    ) async throws -> [DouyinLiveChatSeed] {
        guard !room.webRID.isEmpty else {
            throw DouyinClientError.malformedResponse
        }
        #if os(tvOS)
        let startedAt = Date()
        let messages = try await DouyinWebKitCrawler.shared.pollLiveChat(
            webRID: room.webRID,
            cookies: sessionCookies
        )
        recordLatency(
            transport: "webkit",
            method: "DOM",
            path: "/\(room.webRID)",
            statusCode: 200,
            startedAt: startedAt
        )
        return messages
        #else
        throw DouyinClientError.blocked(-10)
        #endif
    }

    private func fetchCommentsUsingBundledScript(
        _ item: FeedItem,
        cursor: Int
    ) async throws -> CommentPage {
        let data = try await scriptEngine.run(
            prelude: DouyinScripts.prelude,
            body: DouyinScripts.comments,
            arguments: ["id": item.id, "cursor": String(cursor)],
            requestHandler: { [weak self] request in
                guard let self else {
                    return DouyinJSResponse(status: -1, body: "", url: "", headers: "")
                }
                return await self.performScriptRequest(request)
            }
        )
        return try JSONDecoder().decode(CommentPage.self, from: data)
    }

    private func fetchCommentsUsingSwiftFallback(
        _ item: FeedItem,
        cursor: Int
    ) async throws -> CommentPage {
        var extra: [(String, String)] = [
            ("aweme_id", item.id),
            ("cursor", String(cursor)),
            ("count", "20"),
            ("item_type", "0"),
            ("whale_cut_token", ""),
            ("cut_version", "1"),
            ("rcFT", "")
        ]
        extra.append(contentsOf: identityQueryItems())
        let query = DouyinQueryBuilder.query(DouyinQueryBuilder.safariParams + extra)
        let signedQuery = query + "&a_bogus=" + DouyinQueryBuilder.enc(
            DouTVABogus.sign(query: query, userAgent: DouyinQueryBuilder.userAgent)
        )
        let url = URL(string: DouyinQueryBuilder.host + "/aweme/v1/web/comment/list/?" + signedQuery)!
        let (data, response) = try await request(
            url,
            referer: DouyinQueryBuilder.host + "/video/" + item.id,
            argus: true
        )
        let status = response.statusCode
        guard status == 200 else {
            throw DouyinClientError.blocked(status)
        }
        do {
            let raw = try JSONDecoder().decode(RawCommentPage.self, from: data)
            let comments = (raw.comments ?? []).compactMap(\.commentItem)
            return CommentPage(
                status: status,
                items: comments,
                cursor: raw.cursor ?? 0,
                hasMore: (raw.hasMore ?? 0) != 0,
                total: raw.total ?? comments.count,
                message: raw.statusMessage
            )
        } catch {
            throw DouyinClientError.malformedResponse
        }
    }

    private func fetchCommentsUsingWebKitFallback(
        _ item: FeedItem,
        cursor: Int
    ) async throws -> CommentPage {
        let data = try await webKitRead(
            pageURL: DouyinQueryBuilder.host + "/jingxuan",
            cookies: sessionCookies,
            prelude: DouyinScripts.prelude,
            body: DouyinScripts.comments,
            arguments: ["id": item.id, "cursor": String(cursor)]
        )
        let page = try JSONDecoder().decode(CommentPage.self, from: data)
        guard page.status == 200 else {
            throw DouyinClientError.blocked(page.status)
        }
        return page
    }

    func setLiked(_ item: FeedItem, liked: Bool) async throws {
        try requireLogin()
        let (data, status) = try await signedPostForm(
            path: "/aweme/v1/web/commit/item/digg/",
            extra: [],
            form: [
                ("aweme_id", item.id),
                ("item_type", "0"),
                ("type", liked ? "1" : "0")
            ],
            referer: DouyinQueryBuilder.host + "/video/" + item.id
        )
        do {
            try validateAction(data: data, status: status)
        } catch DouyinClientError.malformedResponse where status == 200 {
            try await Task.sleep(for: .milliseconds(500))
            if try await likesLibraryConfirmsState(
                itemID: item.id,
                liked: liked
            ) {
                return
            }
            throw DouyinClientError.malformedResponse
        }
    }

    private func likesLibraryConfirmsState(
        itemID: String,
        liked: Bool
    ) async throws -> Bool {
        var lastError: Error?
        for attempt in 0..<3 {
            do {
                let page = try await fetchLibraryPage(.likes)
                if page.items.contains(where: { $0.id == itemID }) == liked {
                    return true
                }
            } catch {
                lastError = error
            }
            if attempt < 2 {
                try await Task.sleep(for: .milliseconds(700))
            }
        }
        if let lastError {
            throw lastError
        }
        return false
    }

    func setCollected(_ item: FeedItem, collected: Bool) async throws {
        try requireLogin()
        let params = [
            ("aweme_id", item.id),
            ("action", collected ? "1" : "0")
        ]
        var lastError: Error?
        for path in [
            "/aweme/v1/web/commit/item/collect/",
            "/aweme/v1/web/aweme/collect/"
        ] {
            do {
                let result = try await signedPostForm(
                    path: path,
                    extra: params,
                    form: [],
                    referer: DouyinQueryBuilder.host + "/video/" + item.id
                )
                try validateActionAllowingEmptyReceipt(
                    data: result.0,
                    status: result.1
                )
                return
            } catch {
                lastError = error
            }
        }
        throw lastError ?? DouyinClientError.malformedResponse
    }

    func setCommentLiked(
        _ comment: CommentItem,
        on item: FeedItem,
        liked: Bool
    ) async throws {
        try requireLogin()
        let base = [
            ("cid", comment.id),
            ("aweme_id", item.id),
            ("channel_id", "0"),
            ("app_name", "aweme"),
            ("item_type", "0")
        ]
        let diggTypes = liked ? ["1"] : ["0", "2"]
        var lastError: Error?
        for diggType in diggTypes {
            let params = base + [("digg_type", diggType)]
            do {
                let (data, status) = try await signedPostForm(
                    path: "/aweme/v1/web/comment/digg",
                    extra: params,
                    form: params,
                    referer: DouyinQueryBuilder.host + "/video/" + item.id
                )
                try validateAction(data: data, status: status)
                return
            } catch {
                lastError = error
            }
        }
        throw lastError ?? DouyinClientError.malformedResponse
    }

    func deleteComment(
        _ comment: CommentItem,
        on item: FeedItem
    ) async throws {
        try requireLogin()
        let (data, status) = try await signedPost(
            path: "/aweme/v1/web/comment/delete",
            extra: [
                ("cid", comment.id),
                ("channel_id", "0"),
                ("app_name", "aweme")
            ],
            body: Data(),
            contentType: "application/x-www-form-urlencoded; charset=UTF-8",
            referer: DouyinQueryBuilder.host + "/video/" + item.id
        )
        try validateAction(data: data, status: status)
    }

    func markNotInterested(_ item: FeedItem) async throws {
        try requireLogin()
        let (data, status) = try await signedPostForm(
            path: "/aweme/v1/web/commit/dislike/item/",
            extra: [("aweme_id", item.id)],
            form: [],
            referer: DouyinQueryBuilder.host + "/video/" + item.id
        )
        try validateAction(data: data, status: status)
    }

    func setWatchLater(_ item: FeedItem, included: Bool) async throws {
        try requireLogin()
        let payload: [String: Any] = included
            ? [
                "item_to_playinfo": [
                    item.id: [
                        "play_duration": 0,
                        "loop_status": 0
                    ]
                ],
                "action_type": 1
            ]
            : [
                "remove_item_ids": [item.id],
                "remove_type": 0
            ]
        guard let body = try? JSONSerialization.data(withJSONObject: payload) else {
            throw DouyinClientError.malformedResponse
        }
        let path = included
            ? "/aweme/v1/web/watchlater/upsert/"
            : "/aweme/v1/web/watchlater/remove/"
        let (data, status) = try await signedPost(
            path: path,
            extra: [],
            body: body,
            contentType: "application/x-www-form-urlencoded; charset=UTF-8",
            referer: DouyinQueryBuilder.host + "/video/" + item.id
        )
        try validateAction(data: data, status: status)
    }

    @discardableResult
    func publishComment(
        _ text: String,
        on item: FeedItem,
        replyTo: String? = nil,
        replyToReplyID: String? = nil
    ) async throws -> CommentItem? {
        try requireLogin()
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else {
            throw DouyinClientError.actionDenied("评论内容不能为空")
        }
        var form: [(String, String)] = [
            ("aweme_id", item.id),
            ("text", text),
            ("text_extra", "[]"),
            ("comment_send_celltime", "0"),
            ("comment_video_celltime", "0")
        ]
        if let replyTo, !replyTo.isEmpty {
            form += [
                ("reply_id", replyTo),
                ("reply_to_reply_id", replyToReplyID ?? "0")
            ]
        }
        let (data, status) = try await signedPostForm(
            path: "/aweme/v1/web/comment/publish",
            extra: [
                ("app_name", "aweme"),
                ("enter_from", "video_detail"),
                ("previous_page", "video_detail")
            ],
            form: form,
            referer: DouyinQueryBuilder.host + "/video/" + item.id
        )
        guard status == 200 else {
            throw DouyinClientError.blocked(status)
        }
        let decoded = try? JSONDecoder().decode(RawPublishPage.self, from: data)
        guard (decoded?.statusCode ?? 0) == 0 else {
            let reason = decoded?.statusMessage?.isEmpty == false
                ? decoded!.statusMessage!
                : "评论没有获抖音确认"
            throw DouyinClientError.actionDenied(reason)
        }
        if let item = decoded?.comment?.commentItem {
            return item
        }
        guard let id = Self.parsePublishedCommentID(data) else {
            return nil
        }
        return CommentItem(
            id: id,
            text: text,
            name: "我",
            uid: nil,
            isDigged: 0
        )
    }

    func publishLiveChat(_ text: String, in room: DouyinLiveRoom) async throws {
        try requireLogin()
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else {
            throw DouyinClientError.actionDenied("直播发言不能为空")
        }
        guard let ticketHeaders = DouyinNativeTicket.headers(path: "/webcast/room/chat/") else {
            refreshAuthState()
            throw DouyinClientError.actionDenied("登录票据尚未就绪，请重新登录")
        }

        let pairs = DouyinQueryBuilder.safariParams
            + [
                ("room_id", room.id),
                ("content", text),
                ("type", "0")
            ]
            + identityQueryItems()
        let query = DouyinQueryBuilder.query(pairs)
        let signature = DouTVABogus.sign(
            query: query,
            userAgent: DouyinQueryBuilder.userAgent
        )
        guard let url = URL(
            string: "https://live.douyin.com/webcast/room/chat/?"
                + query + "&a_bogus=" + DouyinQueryBuilder.enc(signature)
        ) else {
            throw DouyinClientError.malformedResponse
        }

        var headers = ticketHeaders
        headers["Origin"] = "https://live.douyin.com"
        let (data, response) = try await request(
            url,
            referer: "https://live.douyin.com/\(room.webRID)",
            headers: headers,
            argus: true
        )
        guard response.statusCode == 200 else {
            throw DouyinClientError.blocked(response.statusCode)
        }
        guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw DouyinClientError.malformedResponse
        }
        let code = (object["status_code"] as? Int)
            ?? Int(object["status_code"] as? String ?? "")
            ?? -1
        guard code == 0 else {
            let payload = object["data"] as? [String: Any]
            let reason = (payload?["prompts"] as? String)
                ?? (payload?["message"] as? String)
                ?? (object["status_msg"] as? String)
                ?? "直播发言没有获抖音确认"
            throw DouyinClientError.actionDenied(reason)
        }
    }

    func writeWatchHistory(
        _ item: FeedItem,
        previousItemID: String? = nil,
        previousItemCompleted: Bool = false
    ) async throws {
        try requireLogin()
        guard let authorID = item.author.uid, !authorID.isEmpty else {
            throw DouyinClientError.malformedResponse
        }
        let (data, status) = try await signedPostForm(
            path: "/aweme/v1/web/history/write/",
            extra: [],
            form: [
                ("aweme_id", item.id),
                ("author_id", authorID),
                (
                    "pre_item_seen",
                    previousItemCompleted ? "1" : "0"
                ),
                ("pre_item_id", previousItemID ?? "")
            ],
            referer: DouyinQueryBuilder.host + "/video/" + item.id
        )
        try validateAction(data: data, status: status)
    }

    func reportWatch(
        _ item: FeedItem,
        previousItem: FeedItem? = nil,
        previousItemCompleted: Bool = false
    ) async {
        do {
            let data = try await scriptEngine.run(
                prelude: DouyinScripts.prelude,
                body: DouyinScripts.playbackStats,
                arguments: [
                    "id": item.id,
                    "type": "0"
                ],
                requestHandler: { [weak self] request in
                    guard let self else {
                        return DouyinJSResponse(
                            status: -1,
                            body: "",
                            url: "",
                            headers: ""
                        )
                    }
                    return await self.performScriptRequest(request)
                }
            )
            let page = try JSONDecoder().decode(
                DouyinPlaybackStatsPage.self,
                from: data
            )
            guard page.status == 200 else {
                throw DouyinClientError.blocked(page.status)
            }
        } catch {
            // Playback telemetry is best-effort and must not interrupt video.
        }
        guard
            sessionCookies.isLoggedIn,
            item.author.uid?.isEmpty == false
        else {
            return
        }
        do {
            try await writeWatchHistory(
                item,
                previousItemID: previousItem?.id,
                previousItemCompleted: previousItemCompleted
            )
        } catch {
            // History reporting is best-effort and must not interrupt playback.
        }
    }

    /// A deliberately narrow bridge. JavaScript cannot open URLs directly, set
    /// browser cookies, inspect the DOM, or issue account writes. It can submit
    /// signed relative reads under `/aweme/` plus the approved playback-start
    /// telemetry event; this method adds native signing and URLSession transport.
    private func performScriptRequest(_ request: DouyinJSRequest) async -> DouyinJSResponse {
        let isGet = request.method == "GET"
        let isCollectionRead = request.method == "POST"
            && request.path.hasPrefix("/aweme/v1/web/aweme/listcollection/")
        let isTranslationRead = request.method == "POST"
            && request.path.hasPrefix("/aweme/v1/web/comment/translate/")
        let isPlaybackStats = request.method == "POST"
            && request.path.hasPrefix("/aweme/v2/web/aweme/stats/")
        guard
            isGet
                || isCollectionRead
                || isTranslationRead
                || isPlaybackStats
        else {
            return DouyinJSResponse(
                status: -10,
                body: "",
                url: "",
                headers: ""
            )
        }
        let full = request.path.hasPrefix("http")
            ? request.path
            : DouyinQueryBuilder.host + request.path
        guard
            var components = URLComponents(string: full),
            let host = components.host,
            host == "www.douyin.com" || host == "live.douyin.com"
        else {
            return DouyinJSResponse(status: -8, body: "", url: "", headers: "")
        }
        let allowed = (host == "www.douyin.com" && components.path.hasPrefix("/aweme/"))
            || (host == "live.douyin.com" && components.path == "/webcast/feed/")
        guard allowed else {
            return DouyinJSResponse(status: -8, body: "", url: "", headers: "")
        }

        let authorPostsRequest = components.path == "/aweme/v1/web/aweme/post/"
        var query = components.percentEncodedQuery ?? ""
        let requiresSecSDK = authorPostsRequest
            || components.path == "/aweme/v1/web/user/profile/other/"
            || components.path.hasPrefix("/aweme/v1/web/aweme/favorite/")
            || components.path.hasPrefix("/aweme/v1/web/aweme/listcollection/")
            || components.path.hasPrefix("/aweme/v1/web/history/read/")
            || components.path.hasPrefix("/aweme/v1/web/watchlater/list/")
            || components.path.hasPrefix("/aweme/v1/web/mix/listcollection/")
            || components.path.hasPrefix("/aweme/v1/web/series/collections/")
            || components.path.hasPrefix("/aweme/v1/web/music/listcollection/")
            || components.path.hasPrefix("/aweme/v1/web/notice/")
            || components.path.hasPrefix("/aweme/v1/web/user/following/list/")
            || components.path.hasPrefix("/aweme/v1/web/user/follower/list/")
        let uifid = requiresSecSDK ? uifidValue() : nil
        let secSDK: DouyinSecSDKSigner.Signed?

        if authorPostsRequest {
            query = authorPostsQuery(query, uifid: uifid)
            secSDK = uifid.map {
                DouyinSecSDKSigner.sign(query, uifid: $0)
            }
            if let secSDK {
                query = secSDK.query
            }
        } else {
            for (key, value) in identityQueryItems() where !query.contains("\(key)=") {
                query += (query.isEmpty ? "" : "&") + "\(DouyinQueryBuilder.enc(key))=\(DouyinQueryBuilder.enc(value))"
            }
            let signature = DouTVABogus.sign(
                query: query,
                form: request.body ?? "",
                userAgent: DouyinQueryBuilder.userAgent
            )
            let signedQuery = query + "&a_bogus=" + DouyinQueryBuilder.enc(signature)
            secSDK = uifid.map {
                DouyinSecSDKSigner.sign(signedQuery, uifid: $0)
            }
            query = secSDK?.query ?? signedQuery
        }
        components.percentEncodedQuery = query
        guard let url = components.url else {
            return DouyinJSResponse(status: -7, body: "", url: "", headers: "")
        }

        do {
            let requestReferer = request.headers["Referer"]
                ?? request.headers["referer"]
            let contextualReferer = profileReferer(for: url)
                ?? videoReferer(for: url)
                ?? relatedReferer(for: url)
                ?? commentReferer(for: url)
                ?? relationReferer(for: url)
                ?? libraryReferer(for: url)
            let fallbackReferer = host == "live.douyin.com"
                ? "https://live.douyin.com/"
                : DouyinQueryBuilder.host + "/"
            let referer = requestReferer ?? contextualReferer ?? fallbackReferer
            var extraHeaders = request.headers
            let protectedRead = url.path.contains("/comment/")
                || url.path.contains("/search/")
                || url.path.contains("/follow/")
                || url.path.contains("/user/following/list/")
                || url.path.contains("/user/follower/list/")
                || url.path.contains("/user/profile/")
                || url.path.contains("/notice/")
                || url.path.contains("/aweme/detail/")
                || url.path.contains("/aweme/related/")
                || url.path.contains("/related/recommend/")
                || url.path.contains("/aweme/favorite/")
                || url.path.contains("/aweme/listcollection/")
                || url.path.contains("/mix/listcollection/")
                || url.path.contains("/mix/aweme/")
                || url.path.contains("/series/collections/")
                || url.path.contains("/series/aweme/")
                || url.path.contains("/music/listcollection/")
                || url.path.contains("/music/aweme/")
                || url.path.contains("/history/read/")
                || url.path.contains("/watchlater/list/")
                || url.path == "/aweme/v1/web/aweme/post/"
            if protectedRead,
               !authorPostsRequest,
               let ticket = DouyinNativeTicket.headers(path: url.path) {
                extraHeaders.merge(ticket, uniquingKeysWith: { _, new in new })
            }
            if protectedRead, !authorPostsRequest {
                extraHeaders["x-secsdk-csrf-token"] = "DOWNGRADE"
            }
            if let uifid, !uifid.isEmpty {
                extraHeaders["uifid"] = uifid
            }
            if let secSDK {
                extraHeaders["x-secsdk-web-signature"] = secSDK.signature
                extraHeaders["x-secsdk-web-expire"] = String(secSDK.timestamp)
                if authorPostsRequest {
                    extraHeaders["Cookie"] = sessionCookies.header
                } else {
                    extraHeaders["Cookie"] = sessionCookies.secSDKHeader
                }
            }
            let (data, response) = try await self.request(
                url,
                referer: referer,
                method: request.method,
                body: request.body?.data(using: .utf8),
                headers: extraHeaders,
                argus: protectedRead && !authorPostsRequest
            )
            let status = response.statusCode
            #if DEBUG
            print(
                "[DouTV] request path=\(url.path) " +
                "query=\(URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.map(\.name).sorted() ?? []) " +
                "cookies=\(sessionCookies.values.keys.sorted())"
            )
            if status != 200 || data.isEmpty {
                let preview = String(decoding: data.prefix(160), as: UTF8.self)
                    .filter { !$0.isNewline }
                print("[DouTV] \(request.method) \(url.path) status=\(status) bytes=\(data.count) preview=\(preview)")
            }
            #endif
            return DouyinJSResponse(
                status: status,
                body: String(decoding: data, as: UTF8.self),
                url: url.absoluteString,
                headers: ""
            )
        } catch {
            return DouyinJSResponse(
                status: -1,
                body: "",
                url: url.absoluteString,
                headers: ""
            )
        }
    }

    private func authorPostsQuery(_ query: String, uifid: String?) -> String {
        var query = query
        let existingNames = Set(
            URLComponents(string: "?" + query)?.queryItems?.map(\.name) ?? []
        )

        func append(_ name: String, _ value: String?) {
            guard
                !existingNames.contains(name),
                let value,
                !value.isEmpty
            else {
                return
            }
            query += (query.isEmpty ? "" : "&")
                + "\(DouyinQueryBuilder.enc(name))=\(DouyinQueryBuilder.enc(value))"
        }

        append("webid", cookieValue(named: "webid"))
        append("uifid", uifid)
        append("msToken", cookieValue(named: "msToken"))

        let signature = DouTVABogus.sign(
            query: query,
            userAgent: DouyinQueryBuilder.userAgent
        )
        query += "&a_bogus=" + DouyinQueryBuilder.enc(signature)

        if let fingerprint = cookieValue(named: "s_v_web_id") {
            query += "&verifyFp=" + DouyinQueryBuilder.enc(fingerprint)
                + "&fp=" + DouyinQueryBuilder.enc(fingerprint)
        }
        return query
    }

    private func webKitRead(
        pageURL: String,
        cookies: DouyinCookieStore,
        prelude: String,
        body: String,
        arguments: [String: String],
        reuseCurrentPage: Bool = false
    ) async throws -> Data {
        #if os(tvOS)
        let startedAt = Date()
        do {
            let data = try await DouyinWebKitCrawler.shared.runRead(
                pageURL: pageURL,
                cookies: cookies,
                prelude: prelude,
                body: body,
                arguments: arguments,
                reuseCurrentPage: reuseCurrentPage
            )
            recordLatency(
                transport: "webkit",
                method: "READ",
                path: URL(string: pageURL)?.path ?? pageURL,
                statusCode: 200,
                startedAt: startedAt
            )
            return data
        } catch {
            #if DEBUG
            print(
                "DOUTV_WEBKIT_READ_ERROR page=" +
                "\(URL(string: pageURL)?.path ?? pageURL) " +
                "error=\(error.localizedDescription)"
            )
            #endif
            recordLatency(
                transport: "webkit",
                method: "READ",
                path: URL(string: pageURL)?.path ?? pageURL,
                statusCode: nil,
                startedAt: startedAt
            )
            throw error
        }
        #else
        throw DouyinClientError.actionDenied(
            "当前测试平台不支持 tvOS 私有 WebKit 兜底"
        )
        #endif
    }

    private func commentReferer(for url: URL) -> String? {
        guard url.path == "/aweme/v1/web/comment/list/",
              let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
              let awemeID = components.queryItems?.first(where: { $0.name == "aweme_id" })?.value,
              !awemeID.isEmpty
        else {
            return nil
        }
        return DouyinQueryBuilder.host + "/video/" + awemeID
    }

    private func relatedReferer(for url: URL) -> String? {
        guard
            url.path == "/aweme/v1/web/aweme/related/",
            let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
            let awemeID = components.queryItems?
                .first(where: { $0.name == "aweme_id" })?
                .value,
            !awemeID.isEmpty
        else {
            return nil
        }
        return DouyinQueryBuilder.host + "/video/" + awemeID
    }

    private func videoReferer(for url: URL) -> String? {
        guard
            url.path == "/aweme/v1/web/aweme/detail/",
            let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
            let awemeID = components.queryItems?
                .first(where: { $0.name == "aweme_id" })?
                .value,
            !awemeID.isEmpty
        else {
            return nil
        }
        return DouyinQueryBuilder.host + "/video/" + awemeID
    }

    private func profileReferer(for url: URL) -> String? {
        guard
            url.path == "/aweme/v1/web/user/profile/other/"
                || url.path == "/aweme/v1/web/aweme/post/",
            let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
            let secUid = components.queryItems?
                .first(where: { $0.name == "sec_user_id" })?
                .value,
            !secUid.isEmpty
        else {
            return nil
        }
        return DouyinQueryBuilder.host + "/user/" + secUid
    }

    private func libraryReferer(for url: URL) -> String? {
        guard
            url.path == "/aweme/v1/web/aweme/favorite/"
                || url.path == "/aweme/v1/web/aweme/listcollection/"
                || url.path == "/aweme/v1/web/mix/listcollection/"
                || url.path == "/aweme/v1/web/mix/aweme/"
                || url.path == "/aweme/v1/web/series/collections/"
                || url.path == "/aweme/v1/web/series/aweme/"
                || url.path == "/aweme/v1/web/music/listcollection/"
                || url.path == "/aweme/v1/web/music/aweme/"
                || url.path == "/aweme/v1/web/notice/"
                || url.path == "/aweme/v1/web/history/read/"
                || url.path == "/aweme/v1/web/watchlater/list/"
                || url.path == "/aweme/v1/web/user/profile/self/"
        else {
            return nil
        }
        return DouyinQueryBuilder.host + "/user/self"
    }

    private func relationReferer(for url: URL) -> String? {
        guard
            url.path == "/aweme/v1/web/user/following/list/"
                || url.path == "/aweme/v1/web/user/follower/list/",
            let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
            let secUid = components.queryItems?
                .first(where: { $0.name == "sec_user_id" })?
                .value,
            !secUid.isEmpty
        else {
            return nil
        }
        return DouyinQueryBuilder.host + "/user/" + secUid
    }

    private func request(
        _ url: URL,
        referer: String,
        method: String = "GET",
        body: Data? = nil,
        headers: [String: String] = [:],
        argus: Bool = false
    ) async throws -> (Data, HTTPURLResponse) {
        let startedAt = Date()
        var request = URLRequest(url: url)
        request.httpMethod = method
        request.httpBody = body
        request.setValue(DouyinQueryBuilder.userAgent, forHTTPHeaderField: "User-Agent")
        request.setValue("application/json, text/plain, */*", forHTTPHeaderField: "Accept")
        request.setValue("zh-CN,zh;q=0.9", forHTTPHeaderField: "Accept-Language")
        request.setValue("identity", forHTTPHeaderField: "Accept-Encoding")
        request.setValue(referer, forHTTPHeaderField: "Referer")
        request.setValue(DouyinQueryBuilder.host, forHTTPHeaderField: "Origin")
        if argus {
            request.setValue("1", forHTTPHeaderField: "x-tt-argus")
            let sessionDTrait = DouTVDeviceTrait.session
            if !sessionDTrait.isEmpty {
                request.setValue(sessionDTrait, forHTTPHeaderField: "x-tt-session-dtrait")
            }
        }
        for (name, value) in headers {
            request.setValue(value, forHTTPHeaderField: name)
        }
        let cookieHeader = sessionCookies.header
        if !cookieHeader.isEmpty {
            request.setValue(cookieHeader, forHTTPHeaderField: "Cookie")
        } else if let cookies = cookieStorage?.cookies, !cookies.isEmpty {
            let values = cookies
                .filter { $0.domain.contains("douyin.com") }
                .map { "\($0.name)=\($0.value)" }
                .sorted()
            if !values.isEmpty {
                request.setValue(values.joined(separator: "; "), forHTTPHeaderField: "Cookie")
            }
        }

        let isRead = method.uppercased() == "GET"
        let attempts = isRead ? 2 : 1
        for attempt in 0..<attempts {
            do {
                let (data, response) = try await session.data(for: request)
                guard let http = response as? HTTPURLResponse else {
                    throw DouyinClientError.malformedResponse
                }
                sessionCookies.merge(http)
                refreshAuthState()
                loadError = nil
                recordLatency(
                    transport: "urlsession",
                    method: method,
                    path: url.path,
                    statusCode: http.statusCode,
                    startedAt: startedAt
                )
                if isRead,
                   attempt + 1 < attempts,
                   Self.retryableReadStatus(http.statusCode) {
                    try await Task.sleep(for: .milliseconds(350))
                    continue
                }
                return (data, http)
            } catch is CancellationError {
                throw CancellationError()
            } catch let error as DouyinClientError {
                recordLatency(
                    transport: "urlsession",
                    method: method,
                    path: url.path,
                    statusCode: nil,
                    startedAt: startedAt
                )
                loadError = error.localizedDescription
                throw error
            } catch let error as URLError {
                recordLatency(
                    transport: "urlsession",
                    method: method,
                    path: url.path,
                    statusCode: nil,
                    startedAt: startedAt
                )
                let mapped: DouyinClientError
                if error.code == .timedOut {
                    mapped = .timeout
                } else {
                    mapped = .network(error.localizedDescription)
                }
                if isRead,
                   attempt + 1 < attempts,
                   Self.retryableReadError(error) {
                    try await Task.sleep(for: .milliseconds(350))
                    continue
                }
                loadError = mapped.localizedDescription
                throw mapped
            } catch {
                recordLatency(
                    transport: "urlsession",
                    method: method,
                    path: url.path,
                    statusCode: nil,
                    startedAt: startedAt
                )
                loadError = error.localizedDescription
                throw DouyinClientError.network(
                    error.localizedDescription
                )
            }
        }
        throw DouyinClientError.network("请求重试后仍失败")
    }

    private static func retryableReadStatus(_ status: Int) -> Bool {
        [408, 425, 429, 500, 502, 503, 504].contains(status)
    }

    private static func retryableReadError(_ error: URLError) -> Bool {
        switch error.code {
        case .timedOut, .networkConnectionLost,
             .notConnectedToInternet, .cannotConnectToHost:
            return true
        default:
            return false
        }
    }

    private func recordLatency(
        transport: String,
        method: String,
        path: String,
        statusCode: Int?,
        startedAt: Date
    ) {
        let now = Date()
        requestLatencies.append(
            DouyinRequestLatency(
                transport: transport,
                method: method,
                path: path,
                statusCode: statusCode,
                milliseconds: now.timeIntervalSince(startedAt) * 1_000,
                recordedAt: now
            )
        )
        if requestLatencies.count > 200 {
            requestLatencies.removeFirst(requestLatencies.count - 200)
        }
    }

    private func requireLogin() throws {
        guard sessionCookies.isLoggedIn else {
            throw DouyinClientError.actionDenied("请先在抖音登录")
        }
    }

    private func signedPostForm(
        path: String,
        extra: [(String, String)],
        form: [(String, String)],
        referer: String
    ) async throws -> (Data, Int) {
        try await signedPost(
            path: path,
            extra: extra,
            body: Data(DouyinQueryBuilder.query(form).utf8),
            contentType: "application/x-www-form-urlencoded; charset=UTF-8",
            referer: referer
        )
    }

    private func signedPost(
        path: String,
        extra: [(String, String)],
        body: Data,
        contentType: String,
        referer: String
    ) async throws -> (Data, Int) {
        guard let ticketHeaders = DouyinNativeTicket.headers(path: path) else {
            refreshAuthState()
            throw DouyinClientError.actionDenied("登录票据尚未就绪，请重新登录")
        }
        let pairs = DouyinQueryBuilder.safariParams
            + extra
            + identityQueryItems()
        let query = DouyinQueryBuilder.query(pairs)
        let bodyString = String(decoding: body, as: UTF8.self)
        let signature = DouTVABogus.sign(
            query: query,
            form: bodyString,
            userAgent: DouyinQueryBuilder.userAgent
        )
        let url = URL(
            string: DouyinQueryBuilder.host + path + "?" + query
                + "&a_bogus=" + DouyinQueryBuilder.enc(signature)
        )!
        var headers = ticketHeaders
        headers["Content-Type"] = contentType
        headers["x-secsdk-csrf-token"] = "DOWNGRADE"
        let (data, response) = try await request(
            url,
            referer: referer,
            method: "POST",
            body: body,
            headers: headers,
            argus: true
        )
        return (data, response.statusCode)
    }

    private func validateAction(data: Data, status: Int) throws {
        guard status == 200 else {
            throw DouyinClientError.blocked(status)
        }
        guard let result = try? JSONDecoder().decode(RawActionPage.self, from: data) else {
            throw DouyinClientError.malformedResponse
        }
        guard result.statusCode == 0 else {
            if result.statusCode == 8 {
                throw DouyinClientError.actionDenied("登录已失效，请重新登录")
            }
            throw DouyinClientError.actionDenied(
                result.statusMessage?.isEmpty == false
                    ? result.statusMessage!
                    : "操作没有获抖音确认"
            )
        }
    }

    private func validateActionAllowingEmptyReceipt(
        data: Data,
        status: Int
    ) throws {
        guard status == 200 else {
            throw DouyinClientError.blocked(status)
        }
        if data.isEmpty
            || String(decoding: data, as: UTF8.self)
                .trimmingCharacters(in: .whitespacesAndNewlines)
                .isEmpty
        {
            return
        }
        guard
            let object = try? JSONSerialization.jsonObject(with: data)
                as? [String: Any]
        else {
            throw DouyinClientError.malformedResponse
        }
        guard object["status_code"] != nil else {
            return
        }
        try validateAction(data: data, status: status)
    }

    private func identityQueryItems() -> [(String, String)] {
        let sharedCookies = (cookieStorage?.cookies ?? [])
            .filter { $0.domain.contains("douyin.com") }
        var values = Dictionary(
            sharedCookies.map { ($0.name, $0.value) },
            uniquingKeysWith: { first, _ in first }
        )
        values.merge(sessionCookies.values, uniquingKeysWith: { _, new in new })
        var result: [(String, String)] = []
        if let token = values["msToken"], !token.isEmpty {
            result.append(("msToken", token))
        }
        if let fingerprint = values["s_v_web_id"], !fingerprint.isEmpty {
            result.append(("verifyFp", fingerprint))
            result.append(("fp", fingerprint))
        }
        if let uid = values["UIFID"] ?? values["UIFID_TEMP"], !uid.isEmpty {
            result.append(("uifid", uid))
        }
        if let webID = values["webid"], !webID.isEmpty {
            result.append(("webid", webID))
        }
        return result
    }

    private func uifidValue() -> String? {
        cookieValue(named: "UIFID") ?? cookieValue(named: "UIFID_TEMP")
    }

    private func cookieValue(named name: String) -> String? {
        let sharedCookies = (cookieStorage?.cookies ?? [])
            .filter { $0.domain.contains("douyin.com") }
        var values = Dictionary(
            sharedCookies.map { ($0.name, $0.value) },
            uniquingKeysWith: { first, _ in first }
        )
        values.merge(sessionCookies.values, uniquingKeysWith: { _, new in new })
        guard let value = values[name], !value.isEmpty else { return nil }
        return value
    }

    private func bootstrapAnonymousSession() async {
        defer { didBootstrap = true }
        seedLocalSessionCookies()

        if hasReusablePersistedFeedSession {
            loadError = nil
            return
        }

        let userAgent = DouyinQueryBuilder.userAgent
        do {
            let documentHeaders = [
                "Accept": "text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8",
                "Accept-Language": "zh-CN,zh;q=0.9"
            ]

            let home = URL(string: DouyinQueryBuilder.host + "/?recommend=1")!
            _ = try await request(
                home,
                referer: home.absoluteString,
                headers: documentHeaders
            )

            if let nonce = sessionCookies.value("__ac_nonce") {
                let signature = DouyinChallengeSigner.sign(
                    site: "www.douyin.com",
                    nonce: nonce,
                    userAgent: userAgent
                )
                sessionCookies.set("__ac_signature", signature)
            }

            let discovery = URL(string: DouyinQueryBuilder.host + "/jingxuan")!
            let (discoveryData, _) = try await request(
                discovery,
                referer: home.absoluteString,
                headers: documentHeaders
            )
            if let webID = DouyinRenderedSession.webID(from: discoveryData) {
                sessionCookies.set("webid", webID)
            }

            if sessionCookies.value("ttwid") == nil {
                await registerTTWID(userAgent: userAgent)
            }
            seedLocalSessionCookies()
            if sessionCookies.value("webid") == nil {
                await fetchWebID(userAgent: userAgent)
            }
            loadError = nil
        } catch {
            loadError = error.localizedDescription
        }
    }

    private var hasReusablePersistedFeedSession: Bool {
        let hasUIFID = sessionCookies.value("UIFID") != nil
            || sessionCookies.value("UIFID_TEMP") != nil
        return sessionCookies.value("webid") != nil
            && sessionCookies.value("msToken") != nil
            && sessionCookies.value("s_v_web_id") != nil
            && hasUIFID
            && (
                sessionCookies.value("ttwid") != nil
                    || sessionCookies.value("__ac_nonce") != nil
            )
    }

    private func seedLocalSessionCookies() {
        if sessionCookies.value("msToken") == nil {
            sessionCookies.set("msToken", DouyinRandom.token(length: 107))
        }
        if !Self.isValidUIFID(
            sessionCookies.value("UIFID_TEMP")
                ?? sessionCookies.value("UIFID")
        ) {
            sessionCookies.set("UIFID_TEMP", DouyinRandom.hex(bytes: 160))
        }
        if sessionCookies.value("s_v_web_id") == nil {
            sessionCookies.set("s_v_web_id", DouyinRandom.verifyFingerprint())
        }
    }

    private static func isValidUIFID(_ value: String?) -> Bool {
        guard let value else { return false }
        return value.range(
            of: #"^(?:\d{19}|[A-Fa-f0-9]{160}|[A-Fa-f0-9]{192}|[A-Fa-f0-9]{224})$"#,
            options: .regularExpression
        ) != nil
    }

    private func registerTTWID(userAgent: String) async {
        let url = URL(string: "https://ttwid.bytedance.com/ttwid/union/register/")!
        let payload = #"{"aid":10006,"service":"sso.douyin.com","needFid":false,"union":true,"unionHost":"https://ttwid.bytedance.com","migrate_info":null,"fid":""}"#
        do {
            let (data, _) = try await request(
                url,
                referer: "https://www.douyin.com/",
                method: "POST",
                body: Data(payload.utf8),
                headers: [
                    "Content-Type": "application/json",
                    "Accept": "application/json, text/plain, */*",
                    "User-Agent": userAgent
                ]
            )
            guard
                let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                let redirect = object["redirect_url"] as? String,
                let redirectURL = URL(string: redirect)
            else {
                return
            }
            _ = try await request(
                redirectURL,
                referer: "https://ttwid.bytedance.com/",
                headers: ["Accept": "application/json, text/plain, */*"]
            )
        } catch {
            // A ttwid is preferred but not always required for the first feed.
        }
    }

    private func fetchWebID(userAgent: String) async {
        let url = URL(string: "https://mcs.zijieapi.com/webid")!
        let body = [
            "app_id": 6383,
            "url": DouyinQueryBuilder.host + "/",
            "user_agent": userAgent,
            "referer": "",
            "user_unique_id": ""
        ] as [String: Any]
        guard let data = try? JSONSerialization.data(withJSONObject: body) else { return }
        do {
            let (responseData, _) = try await request(
                url,
                referer: DouyinQueryBuilder.host + "/",
                method: "POST",
                body: data,
                headers: ["Content-Type": "application/json"]
            )
            guard
                let object = try JSONSerialization.jsonObject(with: responseData) as? [String: Any],
                let webID = object["web_id"] as? String,
                webID.range(of: #"^[0-9]{6,25}$"#, options: .regularExpression) != nil
            else {
                return
            }
            sessionCookies.set("webid", webID)
        } catch {
            // Feed requests can still be attempted without webid.
        }
    }
}

final class DouyinCookieStore {
    private static let storageKey = "doutv.session.cookies.v2"
    private static let legacyStorageKey = "doutv.session.cookies.v1"
    private let storage: any DouyinCredentialStorage
    private let legacyDefaults: UserDefaults?
    private(set) var values: [String: String]

    init(
        storage: any DouyinCredentialStorage =
            DouyinKeychainCredentialStorage(),
        legacyDefaults: UserDefaults? = .standard
    ) {
        self.storage = storage
        self.legacyDefaults = legacyDefaults

        if
            let data = storage.data(for: Self.storageKey),
            let decoded = try? JSONDecoder().decode(
                [String: String].self,
                from: data
            )
        {
            values = decoded
        } else if
            let legacy = legacyDefaults?.dictionary(
                forKey: Self.legacyStorageKey
            ) as? [String: String]
        {
            values = legacy
            if save() {
                legacyDefaults?.removeObject(
                    forKey: Self.legacyStorageKey
                )
            }
        } else {
            values = [:]
        }
    }

#if DEBUG
    convenience init(defaults: UserDefaults) {
        self.init(
            storage: DouyinUserDefaultsCredentialStorage(
                defaults: defaults
            ),
            legacyDefaults: defaults
        )
    }
#endif

    static func volatile() -> DouyinCookieStore {
        DouyinCookieStore(
            storage: DouyinMemoryCredentialStorage(),
            legacyDefaults: nil
        )
    }

    var isLoggedIn: Bool {
        value("sessionid") != nil || value("sessionid_ss") != nil
    }

    /// A stable, non-reversible account namespace. Session cookies are
    /// credentials and can rotate, so they must not define cache ownership.
    var accountCacheScope: String {
        guard isLoggedIn else { return "guest" }
        guard let stableID = value("uid_tt") else {
            return legacyAccountCacheScope
        }
        return Self.cacheScopeDigest("uid_tt=\(stableID)")
    }

    /// Namespace used before account caches moved to stable identity. It is
    /// retained only to migrate existing recommendation-history files.
    var legacyAccountCacheScope: String {
        let identity = ["sessionid", "sessionid_ss", "uid_tt"]
            .compactMap { name in value(name).map { "\(name)=\($0)" } }
            .sorted()
            .joined(separator: "|")
        guard !identity.isEmpty else { return "guest" }
        return Self.cacheScopeDigest(identity)
    }

    /// The stable account identity used for scope migrations. A missing
    /// `uid_tt` means the cookie response is still enriching the session;
    /// changing only the fallback namespace must not be treated as a switch
    /// between two known accounts.
    var accountIdentityScope: String? {
        guard let stableID = value("uid_tt"), !stableID.isEmpty else {
            return nil
        }
        return Self.cacheScopeDigest("uid_tt=\(stableID)")
    }

    private static func cacheScopeDigest(_ identity: String) -> String {
        let digest = SHA256.hash(data: Data(identity.utf8))
        return digest.prefix(12).map { String(format: "%02x", $0) }.joined()
    }

    var header: String {
        values
            .filter { !$0.value.isEmpty && !$0.key.hasPrefix("__dd_") }
            .map { "\($0.key)=\($0.value)" }
            .sorted()
            .joined(separator: "; ")
    }

    var secSDKHeader: String {
        values
            .filter { key, value in
                guard !value.isEmpty, !key.hasPrefix("__dd_") else { return false }
                if key.hasPrefix("bd_ticket_guard")
                    || key.hasPrefix("__security")
                    || key.hasPrefix("fpk") {
                    return false
                }
                return key != "_bd_ticket_crypt_cookie"
                    && key != "x_tt_token"
                    && key != "sdk_source_info"
            }
            .map { "\($0.key)=\($0.value)" }
            .sorted()
            .joined(separator: "; ")
    }

    func value(_ name: String) -> String? {
        guard let value = values[name], !value.isEmpty else { return nil }
        return value
    }

    func set(_ name: String, _ value: String) {
        updateValue(name, value)
        _ = save()
    }

    private func updateValue(_ name: String, _ value: String) {
        if value.isEmpty {
            values.removeValue(forKey: name)
        } else {
            values[name] = value
        }
    }

    func clear() {
        values = [:]
        storage.remove(Self.storageKey)
        legacyDefaults?.removeObject(forKey: Self.legacyStorageKey)
    }

    func merge(_ response: HTTPURLResponse) {
        if let token = response.value(forHTTPHeaderField: "X-Ms-Token"), !token.isEmpty {
            updateValue("msToken", token)
            updateValue("__dd_ms_captured", "1")
        }

        var fields: [String: String] = [:]
        for (key, value) in response.allHeaderFields {
            fields[String(describing: key)] = String(describing: value)
        }
        if let responseURL = response.url {
            for cookie in HTTPCookie.cookies(withResponseHeaderFields: fields, for: responseURL) {
                guard cookie.domain.contains("douyin.com") || cookie.name == "ttwid" else { continue }
                if cookie.value.isEmpty || cookie.value == "deleted" {
                    updateValue(cookie.name, "")
                } else {
                    updateValue(cookie.name, cookie.value)
                }
            }
        }

        let rawHeaders = fields
            .filter { $0.key.caseInsensitiveCompare("Set-Cookie") == .orderedSame }
            .map(\.value)
            .joined(separator: "\n")
        let names = ["__ac_nonce", "ttwid", "msToken", "UIFID", "UIFID_TEMP", "s_v_web_id", "webid"]
        for name in names {
            let pattern = #"(?i)(?:^|[;,])\s*"# + NSRegularExpression.escapedPattern(for: name)
                + #"=([^;,\r\n]+)"#
            guard
                let expression = try? NSRegularExpression(pattern: pattern),
                let match = expression.firstMatch(
                    in: rawHeaders,
                    range: NSRange(rawHeaders.startIndex..., in: rawHeaders)
                ),
                let range = Range(match.range(at: 1), in: rawHeaders)
            else {
                continue
            }
            updateValue(name, String(rawHeaders[range]))
        }
        _ = save()
    }

    func merge(_ cookies: [HTTPCookie]) {
        for cookie in cookies
            where cookie.domain.contains("douyin.com") && !cookie.value.isEmpty {
            updateValue(cookie.name, cookie.value)
        }
        _ = save()
    }

    @discardableResult
    private func save() -> Bool {
        guard let data = try? JSONEncoder().encode(values) else {
            return false
        }
        return storage.set(data, for: Self.storageKey)
    }
}

enum DouyinRandom {
    static func token(length: Int) -> String {
        let characters = Array("ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_-")
        var generator = SystemRandomNumberGenerator()
        return String((0..<length).map { _ in characters.randomElement(using: &generator)! })
    }

    static func hex(bytes: Int) -> String {
        var generator = SystemRandomNumberGenerator()
        return (0..<bytes)
            .map { _ in String(format: "%02x", UInt8.random(in: .min ... .max, using: &generator)) }
            .joined()
    }

    static func verifyFingerprint() -> String {
        let alphabet = Array("abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789")
        var generator = SystemRandomNumberGenerator()
        let groups = [8, 8, 4, 4, 11].map { length in
            String((0..<length).map { _ in alphabet.randomElement(using: &generator)! })
        }
        return "verify_" + groups.joined(separator: "_")
    }
}

enum DouyinQueryBuilder {
    static let host = "https://www.douyin.com"
    static let userAgent =
        "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) " +
        "AppleWebKit/605.1.15 (KHTML, like Gecko) Version/26.0 Safari/605.1.15"

    static let safariParams: [(String, String)] = [
        ("device_platform", "webapp"),
        ("aid", "6383"),
        ("channel", "channel_pc_web"),
        ("pc_client_type", "1"),
        ("pc_libra_divert", "Mac"),
        ("update_version_code", "170400"),
        ("support_h265", "1"),
        ("support_dash", "0"),
        ("version_code", "170400"),
        ("version_name", "17.4.0"),
        ("cookie_enabled", "true"),
        ("screen_width", "1440"),
        ("screen_height", "900"),
        ("browser_language", "zh-CN"),
        ("browser_platform", "MacIntel"),
        ("browser_name", "Safari"),
        ("browser_version", "26.0"),
        ("browser_online", "true"),
        ("engine_name", "WebKit"),
        ("engine_version", "605.1.15"),
        ("os_name", "Mac OS"),
        ("os_version", "10.15.7"),
        ("cpu_core_num", "8"),
        ("device_memory", "8"),
        ("platform", "PC"),
        ("downlink", "10"),
        ("effective_type", "4g"),
        ("round_trip_time", "50")
    ]

    private static let unreserved = CharacterSet(
        charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_.*"
    )

    static func enc(_ value: String) -> String {
        value.addingPercentEncoding(withAllowedCharacters: unreserved) ?? value
    }

    static func query(_ pairs: [(String, String)]) -> String {
        pairs.map { "\(enc($0.0))=\(enc($0.1))" }.joined(separator: "&")
    }
}

/// Computes the page challenge cookie used before Douyin serves its normal
/// HTML. This is a pure transformation of the nonce, site and User-Agent; it
/// does not execute remote code or create a browser context.
enum DouyinChallengeSigner {
    nonisolated static func sign(
        site: String,
        nonce: String,
        userAgent: String,
        timestamp: Int = Int(Date().timeIntervalSince1970)
    ) -> String {
        let timestamp = UInt64(max(0, timestamp))
        let timestampString = String(timestamp)
        let siteHash = hash(site, seed: hash(timestampString, seed: 0))
        let a = UInt64(siteHash % 65_521)
        let mixed = timestamp ^ (a * 65_521)
        let binary = String(mixed, radix: 2)
        let padded = String(repeating: "0", count: max(0, 32 - binary.count)) + binary
        let b = Int64("10000000110000" + padded, radix: 2) ?? 0
        let c = hash(String(b), seed: 0)
        let e = UInt64(bitPattern: b) / 4_294_967_296 & 0xFFFF_FFFF
        let g = 582_085_784 ^ b
        let j = UInt64(
            (hash(userAgent, seed: c) % 65_521) << 16
                | (hash(nonce, seed: c) % 65_521)
        )

        let n = "_02B4Z6wo00f01"
            + encodeNumber(UInt64(bitPattern: b) >> 2)
            + encodeNumber((UInt64(bitPattern: b) << 28) | (e >> 4))
            + encodeNumber((e << 26) | (UInt64(bitPattern: g) >> 6))
            + encodeCharacter(UInt64(bitPattern: g) & 63)
            + encodeNumber(j >> 2)
            + encodeNumber((j << 28) | (UInt64(bitPattern: 524_576 ^ b) >> 4))
            + encodeNumber(a)

        let checksum = String(checksumHash(n), radix: 16)
        let suffix = checksum.count >= 2
            ? String(checksum.suffix(2))
            : String(repeating: "0", count: 2 - checksum.count) + checksum
        return n + suffix
    }

    nonisolated private static func hash(_ value: String, seed: UInt32) -> UInt32 {
        var hash = seed
        for scalar in value.unicodeScalars {
            hash = ((hash ^ scalar.value) &* 65_599) & 0xFFFF_FFFF
        }
        return hash
    }

    nonisolated private static func checksumHash(_ value: String) -> UInt32 {
        var hash: UInt32 = 0
        for scalar in value.unicodeScalars {
            hash = (hash &* 65_599 &+ scalar.value) & 0xFFFF_FFFF
        }
        return hash
    }

    nonisolated private static func encodeNumber(_ value: UInt64) -> String {
        [24, 18, 12, 6, 0].map {
            encodeCharacter((value >> UInt64($0)) & 63)
        }.joined()
    }

    nonisolated private static func encodeCharacter(_ value: UInt64) -> String {
        let scalar: UInt32
        switch value {
        case 0..<26:
            scalar = UInt32(value) + 65
        case 26..<52:
            scalar = UInt32(value) + 71
        case 52..<62:
            scalar = UInt32(value) - 4
        default:
            scalar = UInt32(value) - 17
        }
        return String(UnicodeScalar(scalar)!)
    }
}

enum DouyinRenderedSession {
    nonisolated static func webID(from data: Data) -> String? {
        let source = String(decoding: data, as: UTF8.self)
        let normalized = source
            .replacingOccurrences(of: "%22", with: "\"")
            .replacingOccurrences(of: "%3A", with: ":")
            .replacingOccurrences(of: "%3a", with: ":")
            .replacingOccurrences(of: "%7B", with: "{")
            .replacingOccurrences(of: "%7b", with: "{")
            .replacingOccurrences(of: "%7D", with: "}")
            .replacingOccurrences(of: "%7d", with: "}")

        let patterns = [
            #"(?:\\?"odin\\?"|odin).{0,500}?(?:\\?"user_unique_id\\?"|user_unique_id)\s*:\s*\\?"([0-9]{8,25})"#,
            #"(?:\\?"user_unique_id\\?"|user_unique_id)\s*:\s*\\?"([0-9]{8,25})"#
        ]
        for pattern in patterns {
            guard let expression = try? NSRegularExpression(
                pattern: pattern,
                options: [.dotMatchesLineSeparators]
            ) else {
                continue
            }
            let range = NSRange(normalized.startIndex..., in: normalized)
            guard
                let match = expression.firstMatch(in: normalized, range: range),
                let valueRange = Range(match.range(at: 1), in: normalized)
            else {
                continue
            }
            return String(normalized[valueRange])
        }
        return nil
    }
}

enum DouyinSecSDKSigner {
    struct Signed {
        let query: String
        let timestamp: Int
        let signature: String
    }

    private static let websignConstant = "A96D855A08C0A9707F8BEF0D9A527E4E"

    static func sign(
        _ query: String,
        uifid: String,
        timestamp: Int = Int(Date().timeIntervalSince1970)
    ) -> Signed {
        var pairs: [String] = []
        var containsUIFID = false
        for pair in query.split(separator: "&", omittingEmptySubsequences: true) {
            let pieces = pair.split(separator: "=", maxSplits: 1, omittingEmptySubsequences: false)
            let key = decode(String(pieces[0]))
            let value = pieces.count > 1 ? decode(String(pieces[1])) : ""
            if key == "uifid" {
                containsUIFID = true
            }
            pairs.append("\(key)=\(encode(value))")
        }
        if !containsUIFID {
            pairs.append("uifid=\(encode(uifid))")
        }
        let canonical = pairs.joined(separator: "&")
        let signed = canonical + "&timestamp=\(timestamp)"
        let plain = "\(uifid)_\(timestamp)_\(websignConstant)_\(signed)"
        let digest = Insecure.MD5.hash(data: Data(plain.utf8))
            .map { String(format: "%02x", $0) }
            .joined()
        return Signed(
            query: signed + "&x-secsdk-web-signature=" + digest,
            timestamp: timestamp,
            signature: digest
        )
    }

    private static func decode(_ value: String) -> String {
        value
            .replacingOccurrences(of: "+", with: " ")
            .removingPercentEncoding ?? value
    }

    private static func encode(_ value: String) -> String {
        let allowed = CharacterSet(
            charactersIn:
                "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_.!~*'()"
        )
        return value.addingPercentEncoding(withAllowedCharacters: allowed) ?? value
    }
}

struct DouyinSearchPage: Decodable {
    let status: Int
    let code: Int?
    let items: [FeedItem]
    let users: [DouyinSearchUser]?
    let cursor: String
    let hasMore: Bool
    let message: String?
    let verify: Bool

    enum CodingKeys: String, CodingKey {
        case status
        case code
        case items
        case users
        case cursor
        case hasMore
        case message = "msg"
        case verify
    }
}

private struct DouyinHotSearchPage: Decodable {
    let status: Int
    let items: [DouyinHotSearchWord]
    let message: String?

    enum CodingKeys: String, CodingKey {
        case status
        case items
        case message = "msg"
    }
}

private struct DouyinSuggestionPage: Decodable {
    let status: Int
    let items: [String]
    let message: String?

    enum CodingKeys: String, CodingKey {
        case status
        case items
        case message = "msg"
    }
}

private struct DouyinCommentEmojiPage: Decodable {
    let status: Int
    let items: [DouyinCommentEmoji]
    let message: String?

    enum CodingKeys: String, CodingKey {
        case status
        case items
        case message = "msg"
    }
}

private struct DouyinTranslationPage: Decodable {
    let status: Int
    let code: Int?
    let text: String?
    let message: String?

    private enum CodingKeys: String, CodingKey {
        case status
        case code
        case text
        case message = "msg"
    }
}

private struct DouyinVideoDetailPage: Decodable {
    let status: Int
    let item: FeedItem?
    let message: String?

    private enum CodingKeys: String, CodingKey {
        case status
        case item
        case message = "msg"
    }
}

private struct DouyinDanmakuPage: Decodable {
    let status: Int
    let items: [DouyinDanmakuItem]
    let message: String?

    enum CodingKeys: String, CodingKey {
        case status
        case items
        case message = "msg"
    }
}

private struct RawDanmakuPublishPage: Decodable {
    let danmaku: RawDanmaku?
    let danmakuID: FlexID?

    enum CodingKeys: String, CodingKey {
        case danmaku
        case danmakuID = "danmaku_id"
    }
}

private struct RawDanmaku: Decodable {
    let danmakuID: FlexID?

    enum CodingKeys: String, CodingKey {
        case danmakuID = "danmaku_id"
    }
}

struct DouyinFollowingPage: Decodable {
    let status: Int
    let items: [FeedItem]
    let cursor: String
    let hasMore: Bool
    let message: String?

    enum CodingKeys: String, CodingKey {
        case status
        case items
        case cursor
        case hasMore
        case message = "msg"
    }
}

private struct DouyinSelfSecUidPage: Decodable {
    let status: Int
    let code: Int?
    let secUid: String
    let message: String?

    enum CodingKeys: String, CodingKey {
        case status
        case code
        case secUid
        case message = "msg"
    }
}

private struct AuthorProfilePage: Decodable {
    let status: Int
    let code: Int?
    let user: FeedUserProfile?
    let message: String?

    enum CodingKeys: String, CodingKey {
        case status
        case code
        case user
        case message = "msg"
    }
}

private struct LegacyAuthorProfilePage: Decodable {
    let statusCode: Int
    let userInfo: RawLegacyAuthor?

    enum CodingKeys: String, CodingKey {
        case statusCode = "status_code"
        case userInfo = "user_info"
    }
}

private struct RawLegacyAuthor: Decodable {
    let name: String?
    let signature: String?
    let secUid: String?
    let uid: FlexID?
    let uniqueID: FlexID?
    let shortID: FlexID?
    let avatarLarge: RawURLList?
    let avatarMedium: RawURLList?
    let avatarThumb: RawURLList?
    let cover: RawURLList?
    let whiteCover: RawURLList?
    let followers: Int?
    let mobileFollowers: Int?
    let following: Int?
    let likes: FlexID?
    let works: Int?
    let ip: String?
    let followStatus: Int?
    let blocked: Bool?

    enum CodingKeys: String, CodingKey {
        case name = "nickname"
        case signature
        case secUid = "sec_uid"
        case uid
        case uniqueID = "unique_id"
        case shortID = "short_id"
        case avatarLarge = "avatar_larger"
        case avatarMedium = "avatar_medium"
        case avatarThumb = "avatar_thumb"
        case cover = "cover_url"
        case whiteCover = "white_cover_url"
        case followers = "follower_count"
        case mobileFollowers = "mplatform_followers_count"
        case following = "following_count"
        case likes = "total_favorited"
        case works = "aweme_count"
        case ip = "ip_location"
        case followStatus = "follow_status"
        case blocked = "is_block"
    }

    func profile(fallbackSecUid: String) -> FeedUserProfile {
        FeedUserProfile(
            name: name ?? "",
            avatar: avatarLarge?.firstURL
                ?? avatarMedium?.firstURL
                ?? avatarThumb?.firstURL,
            signature: signature ?? "",
            secUid: secUid?.isEmpty == false ? secUid! : fallbackSecUid,
            uid: uid?.value ?? "",
            douyinID: uniqueID?.value ?? shortID?.value ?? uid?.value,
            followers: followers ?? mobileFollowers ?? 0,
            following: following ?? 0,
            likes: likes?.value.flatMap(Int.init) ?? 0,
            works: works ?? 0,
            ip: ip,
            cover: cover?.firstURL ?? whiteCover?.firstURL,
            followStatus: followStatus ?? 0,
            blocked: blocked ?? false
        )
    }
}

struct DouyinLiveQualityOption: Identifiable, Hashable, Sendable {
    let key: String
    let url: URL

    var id: String { key }

    static func title(for key: String) -> String {
        switch key {
        case "ORIGION": "原画"
        case "FULL_HD1": "蓝光"
        case "HD1": "超清"
        case "SD1": "高清"
        case "SD2": "标清"
        default: key
        }
    }

    var title: String { Self.title(for: key) }
}

struct DouyinLiveRoom: Identifiable, Decodable, Hashable {
    let id: String
    let webRID: String
    let title: String
    let owner: String
    let avatar: String?
    let cover: String?
    let viewers: String
    let likes: String?
    let hls: [String: String]
    let ownerSec: String?
    let ownerUID: String?
    let isFollowing: Bool

    private enum CodingKeys: String, CodingKey {
        case id
        case webRID
        case title
        case owner
        case avatar
        case cover
        case viewers
        case likes
        case hls
        case ownerSec
        case ownerUID
        case ownerFollow
    }

    init(
        id: String,
        webRID: String,
        title: String,
        owner: String,
        avatar: String?,
        cover: String?,
        viewers: String,
        likes: String?,
        hls: [String: String],
        ownerSec: String? = nil,
        ownerUID: String? = nil,
        isFollowing: Bool = false
    ) {
        self.id = id
        self.webRID = webRID
        self.title = title
        self.owner = owner
        self.avatar = avatar
        self.cover = cover
        self.viewers = viewers
        self.likes = likes
        self.hls = hls
        self.ownerSec = ownerSec
        self.ownerUID = ownerUID
        self.isFollowing = isFollowing
    }

    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        id = try values.decode(String.self, forKey: .id)
        webRID = try values.decode(String.self, forKey: .webRID)
        title = try values.decode(String.self, forKey: .title)
        owner = try values.decode(String.self, forKey: .owner)
        avatar = try values.decodeIfPresent(String.self, forKey: .avatar)
        cover = try values.decodeIfPresent(String.self, forKey: .cover)
        viewers = try values.decodeIfPresent(String.self, forKey: .viewers) ?? ""
        likes = try values.decodeIfPresent(String.self, forKey: .likes)
        hls = try values.decodeIfPresent([String: String].self, forKey: .hls) ?? [:]
        ownerSec = try values.decodeIfPresent(String.self, forKey: .ownerSec)
        ownerUID = try values.decodeIfPresent(String.self, forKey: .ownerUID)
        isFollowing = (try values.decodeIfPresent(Int.self, forKey: .ownerFollow) ?? 0) > 0
    }

    var qualityOptions: [DouyinLiveQualityOption] {
        let preferred = [
            "ORIGION", "FULL_HD1", "HD1", "SD1", "SD2"
        ]
        let orderedKeys = preferred.filter(hls.keys.contains)
            + hls.keys
                .filter { !preferred.contains($0) }
                .sorted()
        var seen = Set<String>()
        return orderedKeys.compactMap { key in
            guard
                let raw = hls[key],
                let url = URL(string: raw),
                ["http", "https"].contains(
                    url.scheme?.lowercased() ?? ""
                ),
                seen.insert(url.absoluteString).inserted
            else {
                return nil
            }
            return DouyinLiveQualityOption(key: key, url: url)
        }
    }

    func orderedQualityOptions(
        preferredKey: String? = nil
    ) -> [DouyinLiveQualityOption] {
        let options = qualityOptions
        guard
            let preferredKey,
            options.contains(where: { $0.key == preferredKey })
        else {
            return options
        }
        return options.filter { $0.key == preferredKey }
            + options.filter { $0.key != preferredKey }
    }

    var orderedHLSURLs: [URL] {
        qualityOptions.map(\.url)
    }

    var bestHLS: URL? {
        qualityOptions.first?.url
    }

    func replacingHLS(_ streams: [String: String]) -> DouyinLiveRoom {
        DouyinLiveRoom(
            id: id,
            webRID: webRID,
            title: title,
            owner: owner,
            avatar: avatar,
            cover: cover,
            viewers: viewers,
            likes: likes,
            hls: streams,
            ownerSec: ownerSec,
            ownerUID: ownerUID,
            isFollowing: isFollowing
        )
    }

    func updatingFollowing(_ following: Bool) -> DouyinLiveRoom {
        DouyinLiveRoom(
            id: id,
            webRID: webRID,
            title: title,
            owner: owner,
            avatar: avatar,
            cover: cover,
            viewers: viewers,
            likes: likes,
            hls: hls,
            ownerSec: ownerSec,
            ownerUID: ownerUID,
            isFollowing: following
        )
    }
}

enum DouyinLivePlaybackHeaders {
    static let userAgent =
        "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) " +
        "AppleWebKit/605.1.15 (KHTML, like Gecko) Version/26.0 Safari/605.1.15"

    static func values(webRID: String) -> [String: String] {
        let referer = webRID.isEmpty
            ? "https://live.douyin.com/"
            : "https://live.douyin.com/\(webRID)"
        return [
            "User-Agent": userAgent,
            "Referer": referer,
            "Origin": "https://live.douyin.com"
        ]
    }
}

struct DouyinLiveEnterStreams: Equatable {
    let hls: [String: String]

    nonisolated static func normalizeQualityKey(_ raw: String) -> String {
        switch raw.lowercased() {
        case "origin", "origin_main", "main", "origion":
            "ORIGION"
        case "full_hd1", "full_hd", "fullhd", "uhd", "blue_ray":
            "FULL_HD1"
        case "hd", "hd1", "high":
            "HD1"
        case "sd1", "standard":
            "SD1"
        case "sd2", "low":
            "SD2"
        default:
            raw.uppercased()
        }
    }

    nonisolated static func parse(_ data: Data) -> DouyinLiveEnterStreams? {
        guard
            let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
            (object["status_code"] as? NSNumber)?.intValue == 0,
            let payload = object["data"] as? [String: Any],
            let room = (payload["data"] as? [[String: Any]])?.first,
            (room["status"] as? NSNumber)?.intValue == 2,
            let stream = room["stream_url"] as? [String: Any]
        else {
            return nil
        }

        func dictionary(_ value: Any?) -> [String: Any]? {
            if let value = value as? [String: Any] {
                return value
            }
            guard let value = value as? String else { return nil }
            return try? JSONSerialization.jsonObject(
                with: Data(value.utf8)
            ) as? [String: Any]
        }

        var avcHLS: [String: String] = [:]
        let liveCore = stream["live_core_sdk_data"] as? [String: Any]
        let pull = liveCore?["pull_data"] as? [String: Any]
        let sdkData = dictionary(
            dictionary(pull?["stream_data"])?["data"]
        )
        for (name, group) in sdkData ?? [:] where name != "ao" {
            guard let qualities = group as? [String: Any] else { continue }
            for (quality, rawStream) in qualities {
                guard
                    let entry = rawStream as? [String: Any],
                    let hlsURL = entry["hls"] as? String,
                    !hlsURL.isEmpty,
                    (entry["enableEncryption"] as? Bool) != true,
                    let params = dictionary(entry["sdk_params"])
                else {
                    continue
                }
                let codec = String(describing: params["VCodec"] ?? "")
                    .lowercased()
                let bitrate = (params["vbitrate"] as? NSNumber)?
                    .doubleValue
                    ?? Double(params["vbitrate"] as? String ?? "")
                    ?? 0
                if (codec == "h264" || codec == "avc"), bitrate > 0 {
                    avcHLS[normalizeQualityKey(quality)] = hlsURL
                }
            }
        }

        var hls: [String: String] = [:]
        if let values = stream["hls_pull_url_map"] as? [String: String] {
            for (key, value) in values where !value.isEmpty {
                hls[normalizeQualityKey(key)] = value
            }
        } else if let values = stream["hls_pull_url_map"] as? [String: Any] {
            for (key, value) in values {
                if let value = value as? String, !value.isEmpty {
                    hls[normalizeQualityKey(key)] = value
                }
            }
        }
        hls.merge(avcHLS) { _, avc in avc }
        if hls.isEmpty, let value = stream["hls_pull_url"] as? String, !value.isEmpty {
            let key = normalizeQualityKey(
                stream["default_resolution"] as? String ?? "HD1"
            )
            hls[key] = value
        }
        return hls.isEmpty ? nil : DouyinLiveEnterStreams(hls: hls)
    }
}

actor DouyinLiveStreamResolver {
    static let shared = DouyinLiveStreamResolver()

    private let session: URLSession
    private var ttwid: String?
    private var cached: [String: (room: DouyinLiveRoom, date: Date)] = [:]

    init() {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.httpCookieStorage = nil
        configuration.httpShouldSetCookies = false
        configuration.timeoutIntervalForRequest = 6
        configuration.timeoutIntervalForResource = 10
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        session = URLSession(configuration: configuration)
    }

    func resolve(_ room: DouyinLiveRoom) async -> DouyinLiveRoom? {
        guard !room.webRID.isEmpty else { return nil }
        if let cached = cached[room.webRID],
           Date().timeIntervalSince(cached.date) < 300 {
            return room.replacingHLS(cached.room.hls)
        }

        for attempt in 0..<2 {
            guard let token = await anonymousTTWID(fresh: attempt > 0) else {
                return nil
            }
            guard let data = await enter(webRID: room.webRID, ttwid: token) else {
                continue
            }
            if let streams = DouyinLiveEnterStreams.parse(data) {
                let upgraded = room.replacingHLS(streams.hls)
                cached[room.webRID] = (upgraded, Date())
                if cached.count > 100 {
                    cached = cached.filter {
                        Date().timeIntervalSince($0.value.date) < 300
                    }
                }
                return upgraded
            }
            if !data.isEmpty {
                return nil
            }
        }
        return nil
    }

    private func enter(webRID: String, ttwid: String) async -> Data? {
        var components = URLComponents(
            string: "https://live.douyin.com/webcast/room/web/enter/"
        )!
        components.queryItems = [
            ("aid", "6383"),
            ("app_name", "douyin_web"),
            ("live_id", "1"),
            ("device_platform", "web"),
            ("language", "zh-CN"),
            ("enter_from", "web_live"),
            ("cookie_enabled", "true"),
            ("screen_width", "1440"),
            ("screen_height", "900"),
            ("browser_language", "zh-CN"),
            ("browser_platform", "MacIntel"),
            ("browser_name", "Safari"),
            ("browser_version", "26.0"),
            ("channel", "channel_pc_web"),
            ("enter_source", ""),
            ("web_rid", webRID)
        ].map { URLQueryItem(name: $0.0, value: $0.1) }
        guard let url = components.url else { return nil }
        var request = URLRequest(url: url)
        request.setValue(DouyinLivePlaybackHeaders.userAgent, forHTTPHeaderField: "User-Agent")
        request.setValue("application/json, text/plain, */*", forHTTPHeaderField: "Accept")
        request.setValue("zh-CN,zh;q=0.9", forHTTPHeaderField: "Accept-Language")
        request.setValue(
            "https://live.douyin.com/\(webRID)",
            forHTTPHeaderField: "Referer"
        )
        request.setValue("https://live.douyin.com", forHTTPHeaderField: "Origin")
        request.setValue("ttwid=\(ttwid)", forHTTPHeaderField: "Cookie")
        guard let (data, response) = try? await session.data(for: request),
              (response as? HTTPURLResponse)?.statusCode == 200 else {
            return nil
        }
        return data
    }

    private func anonymousTTWID(fresh: Bool) async -> String? {
        if fresh {
            ttwid = nil
        }
        if let ttwid {
            return ttwid
        }
        var request = URLRequest(url: URL(string: "https://live.douyin.com/")!)
        request.httpMethod = "HEAD"
        request.setValue(DouyinLivePlaybackHeaders.userAgent, forHTTPHeaderField: "User-Agent")
        guard let (_, response) = try? await session.data(for: request),
              let http = response as? HTTPURLResponse,
              let url = http.url else {
            return nil
        }
        var fields: [String: String] = [:]
        for (key, value) in http.allHeaderFields {
            fields[String(describing: key)] = String(describing: value)
        }
        let token = HTTPCookie.cookies(withResponseHeaderFields: fields, for: url)
            .first { $0.name == "ttwid" }?
            .value
        ttwid = token
        return token
    }
}

struct DouyinLivePage: Decodable {
    let status: Int
    let items: [DouyinLiveRoom]
    let message: String?
}

struct DouyinLiveChatSeed: Decodable, Equatable, Sendable {
    let id: String
    let author: String
    let text: String
}

private struct RawFeedPage: Decodable {
    let awemeList: [RawAweme]?
    let hasMore: Int?
    let statusMessage: String?

    enum CodingKeys: String, CodingKey {
        case awemeList = "aweme_list"
        case hasMore = "has_more"
        case statusMessage = "status_msg"
    }
}

private struct DouyinPlaybackStatsPage: Decodable {
    let status: Int
    let body: String?
}

private struct RawAweme: Decodable {
    let id: FlexID?
    let idString: FlexID?
    let desc: String?
    let video: RawVideo?
    let author: RawAuthor?
    let statistics: RawStatistics?
    let music: RawMusic?
    let textExtra: [RawAwemeHashtag]?
    let challengeList: [RawAwemeHashtag]?
    let createTime: Double?
    let userDigged: Int?
    let isCollect: Int?
    let isCollected: Int?
    let collectStat: Int?

    enum CodingKeys: String, CodingKey {
        case id = "aweme_id"
        case idString = "aweme_id_str"
        case desc
        case video
        case author
        case statistics
        case music
        case textExtra = "text_extra"
        case challengeList = "cha_list"
        case createTime = "create_time"
        case userDigged = "user_digged"
        case isCollect = "is_collect"
        case isCollected = "is_collected"
        case collectStat = "collect_stat"
    }

    var feedItem: FeedItem? {
        guard
            let id = idString?.value ?? id?.value,
            let video,
            let play = video.playURL
        else {
            return nil
        }
        return FeedItem(
            id: id,
            desc: desc ?? "",
            width: video.width ?? 0,
            height: video.height ?? 0,
            duration: (video.duration ?? 0) / 1_000,
            play: play,
            cover: video.originCover?.firstURL ?? video.cover?.firstURL,
            author: FeedAuthor(
                name: author?.name ?? "",
                avatar: author?.avatar?.firstURL,
                secUid: author?.secUid,
                uid: author?.uid?.value,
                douyinID: author?.uniqueID?.value
                    ?? author?.shortID?.value
                    ?? author?.uid?.value,
                signature: author?.signature ?? "",
                cover: author?.cover?.firstURL,
                followers: author?.followers ?? 0,
                following: author?.following ?? 0,
                likes: author?.likes ?? 0,
                works: author?.works ?? 0,
                ip: author?.ip
            ),
            stats: FeedStats(
                digg: statistics?.digg ?? 0,
                comment: statistics?.comment ?? 0,
                collect: statistics?.collect ?? 0,
                share: statistics?.share ?? 0
            ),
            music: music?.title ?? "",
            publishedAt: createTime,
            userDigged: userDigged,
            isCollect: isCollect ?? isCollected ?? collectStat,
            gears: video.gears,
            hashtags: {
                let values = (textExtra ?? []).compactMap(\.hashtagName)
                    + (challengeList ?? []).compactMap(\.challengeName)
                let unique = values.reduce(into: [String]()) { result, tag in
                    if !result.contains(tag) {
                        result.append(tag)
                    }
                }
                return unique.isEmpty ? nil : unique
            }()
        )
    }
}

private struct RawAwemeHashtag: Decodable {
    let hashtagName: String?
    let challengeName: String?

    enum CodingKeys: String, CodingKey {
        case hashtagName = "hashtag_name"
        case challengeName = "cha_name"
    }
}

private struct RawVideo: Decodable {
    let width: Double?
    let height: Double?
    let duration: Double?
    let playAddr: RawURLList?
    let cover: RawURLList?
    let originCover: RawURLList?
    let bitRate: [RawVideoGear]?

    enum CodingKeys: String, CodingKey {
        case width
        case height
        case duration
        case playAddr = "play_addr"
        case cover
        case originCover = "origin_cover"
        case bitRate = "bit_rate"
    }

    var playURL: String? {
        let urls = playAddr?.urlList ?? []
        return urls.first(where: { $0.contains("/aweme/v1/play/") }) ?? urls.first
    }

    var gears: [FeedVideoGear]? {
        let mapped = (bitRate ?? []).compactMap(\.feedGear)
        return mapped.isEmpty ? nil : mapped
    }
}

private struct RawVideoGear: Decodable {
    let playAddr: RawURLList?

    enum CodingKeys: String, CodingKey {
        case playAddr = "play_addr"
    }

    var feedGear: FeedVideoGear? {
        guard
            let resolution = playAddr?.width ?? playAddr?.height,
            resolution > 0,
            let url = playAddr?.urlList?.first(where: {
                $0.contains("/aweme/v1/play/")
            }) ?? playAddr?.urlList?.first
        else {
            return nil
        }
        return FeedVideoGear(resolution: Int(resolution), url: url)
    }
}

private struct RawURLList: Decodable {
    let urlList: [String]?
    let width: Double?
    let height: Double?
    var firstURL: String? { urlList?.first }

    enum CodingKeys: String, CodingKey {
        case urlList = "url_list"
        case width
        case height
    }
}

private struct RawAuthor: Decodable {
    let name: String?
    let avatar: RawURLList?
    let secUid: String?
    let uid: FlexID?
    let uniqueID: FlexID?
    let shortID: FlexID?
    let signature: String?
    let cover: RawURLList?
    let followers: Int?
    let following: Int?
    let likes: Int?
    let works: Int?
    let ip: String?

    enum CodingKeys: String, CodingKey {
        case name = "nickname"
        case avatar = "avatar_thumb"
        case secUid = "sec_uid"
        case uid
        case uniqueID = "unique_id"
        case shortID = "short_id"
        case signature
        case cover = "cover_url"
        case followers = "follower_count"
        case following = "following_count"
        case likes = "total_favorited"
        case works = "aweme_count"
        case ip = "ip_location"
    }
}

private struct RawStatistics: Decodable {
    let digg: Int?
    let comment: Int?
    let collect: Int?
    let share: Int?

    enum CodingKeys: String, CodingKey {
        case digg = "digg_count"
        case comment = "comment_count"
        case collect = "collect_count"
        case share = "share_count"
    }
}

private struct RawMusic: Decodable {
    let title: String?
}

private struct RawCommentPage: Decodable {
    let comments: [RawComment]?
    let cursor: Int?
    let hasMore: Int?
    let total: Int?
    let statusMessage: String?

    enum CodingKeys: String, CodingKey {
        case comments
        case cursor
        case hasMore = "has_more"
        case total
        case statusMessage = "status_msg"
    }
}

private struct RawActionPage: Decodable {
    let statusCode: Int
    let statusMessage: String?

    enum CodingKeys: String, CodingKey {
        case statusCode = "status_code"
        case statusMessage = "status_msg"
    }
}

private struct RawPublishPage: Decodable {
    let statusCode: Int?
    let statusMessage: String?
    let comment: RawComment?

    enum CodingKeys: String, CodingKey {
        case statusCode = "status_code"
        case statusMessage = "status_msg"
        case comment
    }
}

private struct RawComment: Decodable {
    let id: FlexID?
    let text: String?
    let user: RawAuthor?
    let digg: Int?
    let createTime: Double?
    let replyCount: Int?
    let ip: String?
    let replyToName: String?
    let images: [RawCommentImage]?
    let userDigged: Int?

    enum CodingKeys: String, CodingKey {
        case id = "cid"
        case text
        case user
        case digg = "digg_count"
        case createTime = "create_time"
        case replyCount = "reply_comment_total"
        case ip = "ip_label"
        case replyToName = "reply_to_username"
        case images = "image_list"
        case userDigged = "user_digged"
    }

    var commentItem: CommentItem? {
        guard let id = id?.value, !id.isEmpty else { return nil }
        return CommentItem(
            id: id,
            text: text ?? "",
            name: user?.name ?? "抖音用户",
            avatar: user?.avatar?.firstURL,
            digg: digg ?? 0,
            time: createTime ?? 0,
            replies: replyCount ?? 0,
            ip: ip,
            replyToName: replyToName,
            images: images?.compactMap(\.bestURL).filter { !$0.isEmpty },
            uid: user?.uid?.value,
            isDigged: userDigged
        )
    }
}

private struct RawCommentImage: Decodable {
    let medium: RawURLList?
    let thumb: RawURLList?
    let crop: RawURLList?
    let origin: RawURLList?

    enum CodingKeys: String, CodingKey {
        case medium = "medium_url"
        case thumb = "thumb_url"
        case crop = "crop_url"
        case origin = "origin_url"
    }

    var bestURL: String? {
        medium?.firstURL
            ?? thumb?.firstURL
            ?? crop?.firstURL
            ?? origin?.firstURL
    }
}

struct FlexID: Decodable {
    let value: String?

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if let string = try? container.decode(String.self) {
            value = string.isEmpty || string == "0" ? nil : string
        } else if let integer = try? container.decode(Int64.self),
                  integer > 0 {
            value = String(integer)
        } else {
            value = nil
        }
    }
}
