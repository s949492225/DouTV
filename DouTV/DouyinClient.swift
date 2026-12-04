import DouTVCore
import Foundation

enum DouyinClientError: LocalizedError {
    case timeout
    case blocked(Int)
    case emptyFeed(String?)
    case malformedResponse
    case actionDenied(String)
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
            return "抖音返回了无法识别的数据"
        case .actionDenied(let reason):
            return reason
        case .network(let reason):
            return "网络请求失败：\(reason)"
        }
    }
}

@MainActor
final class DouyinClient: ObservableObject {
    @Published private(set) var isReady = true
    @Published private(set) var loadError: String?
    @Published private(set) var isLoggedIn = false

    private var refreshIndex = 1
    private let session: URLSession
    private let cookieStorage = HTTPCookieStorage.shared
    private let scriptEngine = DouyinJavaScriptEngine()
    let sessionCookies = DouyinCookieStore()
    private var bootstrapTask: Task<Void, Never>?
    private var didBootstrap = false

    init(session: URLSession? = nil) {
        if let session {
            self.session = session
        } else {
            let configuration = URLSessionConfiguration.default
            configuration.timeoutIntervalForRequest = 16
            configuration.timeoutIntervalForResource = 30
            configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
            configuration.httpCookieStorage = .shared
            configuration.httpShouldSetCookies = true
            self.session = URLSession(configuration: configuration)
        }
        isLoggedIn = sessionCookies.isLoggedIn
    }

    func prepare() async throws {
        if let loadError {
            throw DouyinClientError.network(loadError)
        }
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
        if !didBootstrap {
            throw DouyinClientError.network(loadError ?? "匿名会话初始化失败")
        }
        isReady = true
    }

    func reload() async {
        loadError = nil
        isReady = true
        didBootstrap = false
    }

    func refreshAuthState() {
        isLoggedIn = sessionCookies.isLoggedIn
    }

    func fetchFeed() async throws -> FeedPage {
        try await prepare()
        refreshIndex += 1
        if let page = try? await fetchFeedUsingBundledScript() {
            guard page.status == 200 else {
                throw DouyinClientError.blocked(page.status)
            }
            guard !page.items.isEmpty else {
                throw DouyinClientError.emptyFeed(page.message)
            }
            return page
        }
        return try await fetchFeedUsingSwiftFallback()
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
        return try JSONDecoder().decode(FeedPage.self, from: data)
    }

    private func fetchFeedUsingSwiftFallback() async throws -> FeedPage {
        var extra: [(String, String)] = [
            ("count", "12"),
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
            DYABogus.sign(query: query, userAgent: DouyinQueryBuilder.userAgent)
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

    func fetchComments(_ item: FeedItem) async throws -> CommentPage {
        try await prepare()
        if let page = try? await fetchCommentsUsingBundledScript(item), page.status == 200 {
            return page
        }
        return try await fetchCommentsUsingSwiftFallback(item)
    }

    func search(_ keyword: String, cursor: String = "0") async throws -> DouyinSearchPage {
        try await prepare()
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
        guard page.status == 200 else {
            throw DouyinClientError.blocked(page.status)
        }
        if page.code == 8 || (page.message ?? "").contains("未登录") {
            throw DouyinClientError.actionDenied("请先登录抖音再搜索")
        }
        if page.verify {
            throw DouyinClientError.actionDenied("抖音要求完成安全验证，请稍后重试")
        }
        return page
    }

    func fetchFollowing(cursor: String = "0") async throws -> DouyinFollowingPage {
        try await prepare()
        guard sessionCookies.isLoggedIn else {
            throw DouyinClientError.actionDenied("请先登录抖音再查看关注流")
        }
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
        guard page.status == 200 else {
            throw DouyinClientError.blocked(page.status)
        }
        return page
    }

    func fetchLive(maxtime: String = "0") async throws -> DouyinLivePage {
        try await prepare()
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
        guard page.status == 200 else {
            throw DouyinClientError.blocked(page.status)
        }
        return page
    }

    private func fetchCommentsUsingBundledScript(_ item: FeedItem) async throws -> CommentPage {
        let data = try await scriptEngine.run(
            prelude: DouyinScripts.prelude,
            body: DouyinScripts.comments,
            arguments: ["id": item.id, "cursor": "0"],
            requestHandler: { [weak self] request in
                guard let self else {
                    return DouyinJSResponse(status: -1, body: "", url: "", headers: "")
                }
                return await self.performScriptRequest(request)
            }
        )
        return try JSONDecoder().decode(CommentPage.self, from: data)
    }

    private func fetchCommentsUsingSwiftFallback(_ item: FeedItem) async throws -> CommentPage {
        var extra: [(String, String)] = [
            ("aweme_id", item.id),
            ("cursor", "0"),
            ("count", "20"),
            ("item_type", "0"),
            ("whale_cut_token", ""),
            ("cut_version", "1"),
            ("rcFT", "")
        ]
        extra.append(contentsOf: identityQueryItems())
        let query = DouyinQueryBuilder.query(DouyinQueryBuilder.safariParams + extra)
        let signedQuery = query + "&a_bogus=" + DouyinQueryBuilder.enc(
            DYABogus.sign(query: query, userAgent: DouyinQueryBuilder.userAgent)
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
        try validateAction(data: data, status: status)
    }

    func setCollected(_ item: FeedItem, collected: Bool) async throws {
        try requireLogin()
        let (data, status) = try await signedPostForm(
            path: "/aweme/v1/web/commit/item/collect/",
            extra: [
                ("aweme_id", item.id),
                ("action", collected ? "1" : "0")
            ],
            form: [],
            referer: DouyinQueryBuilder.host + "/video/" + item.id
        )
        try validateAction(data: data, status: status)
    }

    @discardableResult
    func publishComment(
        _ text: String,
        on item: FeedItem,
        replyTo: String? = nil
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
            form += [("reply_id", replyTo), ("reply_to_reply_id", "0")]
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
        return decoded?.comment?.commentItem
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
        let signature = DYABogus.sign(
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

    func reportWatch(_ item: FeedItem) async {
        // Watch history needs a signed web-session write. This anonymous TV
        // client deliberately skips it rather than sending an unverified write.
    }

    /// A deliberately narrow bridge. JavaScript cannot open URLs directly, set
    /// browser cookies, inspect the DOM, or issue writes. It can only submit a
    /// relative GET under `/aweme/`; this method adds the native signature and
    /// sends it through URLSession.
    private func performScriptRequest(_ request: DouyinJSRequest) async -> DouyinJSResponse {
        guard request.method == "GET" else {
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

        var query = components.percentEncodedQuery ?? ""
        for (key, value) in identityQueryItems() where !query.contains("\(key)=") {
            query += (query.isEmpty ? "" : "&") + "\(DouyinQueryBuilder.enc(key))=\(DouyinQueryBuilder.enc(value))"
        }
        let signature = DYABogus.sign(
            query: query,
            form: request.body ?? "",
            userAgent: DouyinQueryBuilder.userAgent
        )
        components.percentEncodedQuery = query + "&a_bogus=" + DouyinQueryBuilder.enc(signature)
        guard let url = components.url else {
            return DouyinJSResponse(status: -7, body: "", url: "", headers: "")
        }

        do {
            let referer = request.headers["Referer"]
                ?? request.headers["referer"]
                ?? commentReferer(for: url)
                ?? (host == "live.douyin.com" ? "https://live.douyin.com/" : DouyinQueryBuilder.host + "/")
            var extraHeaders = request.headers
            let protectedRead = url.path.contains("/comment/")
                || url.path.contains("/search/")
                || url.path.contains("/follow/")
            if protectedRead,
               let ticket = DouyinNativeTicket.headers(path: url.path) {
                extraHeaders.merge(ticket, uniquingKeysWith: { _, new in new })
            }
            let (data, response) = try await self.request(
                url,
                referer: referer,
                headers: extraHeaders,
                argus: protectedRead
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
                print("[DouTV] GET \(url.path) status=\(status) bytes=\(data.count) preview=\(preview)")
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

    private func request(
        _ url: URL,
        referer: String,
        method: String = "GET",
        body: Data? = nil,
        headers: [String: String] = [:],
        argus: Bool = false
    ) async throws -> (Data, HTTPURLResponse) {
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
            let sessionDTrait = DYDtrait.session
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
        } else if let cookies = cookieStorage.cookies, !cookies.isEmpty {
            let values = cookies
                .filter { $0.domain.contains("douyin.com") }
                .map { "\($0.name)=\($0.value)" }
                .sorted()
            if !values.isEmpty {
                request.setValue(values.joined(separator: "; "), forHTTPHeaderField: "Cookie")
            }
        }

        do {
            let (data, response) = try await session.data(for: request)
            guard let http = response as? HTTPURLResponse else {
                throw DouyinClientError.malformedResponse
            }
            sessionCookies.merge(http)
            refreshAuthState()
            return (data, http)
        } catch let error as DouyinClientError {
            loadError = error.localizedDescription
            throw error
        } catch let error as URLError where error.code == .timedOut {
            loadError = DouyinClientError.timeout.localizedDescription
            throw DouyinClientError.timeout
        } catch {
            loadError = error.localizedDescription
            throw DouyinClientError.network(error.localizedDescription)
        }
    }

    private func requireLogin() throws {
        guard sessionCookies.isLoggedIn else {
            throw DouyinClientError.actionDenied("请先在抖音登录后再点赞或收藏")
        }
    }

    private func signedPostForm(
        path: String,
        extra: [(String, String)],
        form: [(String, String)],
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
        let formBody = DouyinQueryBuilder.query(form)
        let signature = DYABogus.sign(
            query: query,
            form: formBody,
            userAgent: DouyinQueryBuilder.userAgent
        )
        let url = URL(
            string: DouyinQueryBuilder.host + path + "?" + query
                + "&a_bogus=" + DouyinQueryBuilder.enc(signature)
        )!
        var headers = ticketHeaders
        headers["Content-Type"] = "application/x-www-form-urlencoded; charset=UTF-8"
        headers["x-secsdk-csrf-token"] = "DOWNGRADE"
        let (data, response) = try await request(
            url,
            referer: referer,
            method: "POST",
            body: Data(formBody.utf8),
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

    private func identityQueryItems() -> [(String, String)] {
        let sharedCookies = (cookieStorage.cookies ?? []).filter { $0.domain.contains("douyin.com") }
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

    private func bootstrapAnonymousSession() async {
        let userAgent = DouyinQueryBuilder.userAgent
        do {
            let home = URL(string: DouyinQueryBuilder.host + "/")!
            _ = try await request(
                home,
                referer: DouyinQueryBuilder.host + "/",
                headers: [
                    "Accept": "text/html,application/xhtml+xml",
                    "Accept-Language": "zh-CN,zh;q=0.9"
                ]
            )

            if sessionCookies.value("ttwid") == nil {
                await registerTTWID(userAgent: userAgent)
            }
            if sessionCookies.value("msToken") == nil {
                sessionCookies.set("msToken", DouyinRandom.token(length: 107))
            }
            if sessionCookies.value("UIFID_TEMP") == nil {
                sessionCookies.set("UIFID_TEMP", DouyinRandom.hex(bytes: 40))
            }
            if sessionCookies.value("s_v_web_id") == nil {
                sessionCookies.set("s_v_web_id", DouyinRandom.verifyFingerprint())
            }
            if sessionCookies.value("webid") == nil {
                await fetchWebID(userAgent: userAgent)
            }
            didBootstrap = true
            loadError = nil
        } catch {
            loadError = error.localizedDescription
        }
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
    private static let storageKey = "doutv.session.cookies.v1"
    private(set) var values: [String: String]

    init(defaults: UserDefaults = .standard) {
        values = defaults.dictionary(forKey: Self.storageKey) as? [String: String] ?? [:]
    }

    var isLoggedIn: Bool {
        value("sessionid") != nil || value("sessionid_ss") != nil
    }

    var header: String {
        values
            .filter { !$0.value.isEmpty && !$0.key.hasPrefix("__dd_") }
            .map { "\($0.key)=\($0.value)" }
            .sorted()
            .joined(separator: "; ")
    }

    func value(_ name: String) -> String? {
        guard let value = values[name], !value.isEmpty else { return nil }
        return value
    }

    func set(_ name: String, _ value: String) {
        if value.isEmpty {
            values.removeValue(forKey: name)
        } else {
            values[name] = value
        }
        save()
    }

    func clear() {
        values = [:]
        UserDefaults.standard.removeObject(forKey: Self.storageKey)
    }

    func merge(_ response: HTTPURLResponse) {
        if let token = response.value(forHTTPHeaderField: "X-Ms-Token"), !token.isEmpty {
            set("msToken", token)
            set("__dd_ms_captured", "1")
        }

        var fields: [String: String] = [:]
        for (key, value) in response.allHeaderFields {
            fields[String(describing: key)] = String(describing: value)
        }
        if let responseURL = response.url {
            for cookie in HTTPCookie.cookies(withResponseHeaderFields: fields, for: responseURL) {
                guard cookie.domain.contains("douyin.com") || cookie.name == "ttwid" else { continue }
                if cookie.value.isEmpty || cookie.value == "deleted" {
                    values.removeValue(forKey: cookie.name)
                } else {
                    values[cookie.name] = cookie.value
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
            set(name, String(rawHeaders[range]))
        }
        save()
    }

    private func save() {
        UserDefaults.standard.set(values, forKey: Self.storageKey)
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
        "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36"

    static let safariParams: [(String, String)] = [
        ("device_platform", "webapp"),
        ("aid", "6383"),
        ("channel", "channel_pc_web"),
        ("pc_client_type", "1"),
        ("version_code", "190500"),
        ("version_name", "19.5.0"),
        ("cookie_enabled", "true"),
        ("screen_width", "1536"),
        ("screen_height", "864"),
        ("browser_language", "zh-CN"),
        ("browser_platform", "Win32"),
        ("browser_name", "Chrome"),
        ("browser_version", "131.0.0.0"),
        ("browser_online", "true"),
        ("engine_name", "Blink"),
        ("engine_version", "131.0.0.0"),
        ("os_name", "Windows"),
        ("os_version", "10"),
        ("cpu_core_num", "16"),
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

struct DouyinSearchPage: Decodable {
    let status: Int
    let code: Int?
    let items: [FeedItem]
    let cursor: String
    let hasMore: Bool
    let message: String?
    let verify: Bool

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

struct DouyinLiveRoom: Identifiable, Decodable, Hashable {
    let id: String
    let webRID: String
    let title: String
    let owner: String
    let avatar: String?
    let cover: String?
    let viewers: String
    let hls: [String: String]

    var bestHLS: URL? {
        for key in ["HD1", "FULL_HD1", "SD2", "SD1"] {
            if let value = hls[key], let url = URL(string: value) {
                return url
            }
        }
        return hls.values.first.flatMap(URL.init(string:))
    }
}

struct DouyinLivePage: Decodable {
    let status: Int
    let items: [DouyinLiveRoom]
    let message: String?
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

private struct RawAweme: Decodable {
    let id: FlexID?
    let desc: String?
    let video: RawVideo?
    let author: RawAuthor?
    let statistics: RawStatistics?
    let music: RawMusic?
    let createTime: Double?
    let userDigged: Int?
    let isCollect: Int?
    let isCollected: Int?
    let collectStat: Int?

    enum CodingKeys: String, CodingKey {
        case id = "aweme_id"
        case desc
        case video
        case author
        case statistics
        case music
        case createTime = "create_time"
        case userDigged = "user_digged"
        case isCollect = "is_collect"
        case isCollected = "is_collected"
        case collectStat = "collect_stat"
    }

    var feedItem: FeedItem? {
        guard
            let id = id?.value,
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
                uid: author?.uid?.value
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
            isCollect: isCollect ?? isCollected ?? collectStat
        )
    }
}

private struct RawVideo: Decodable {
    let width: Double?
    let height: Double?
    let duration: Double?
    let playAddr: RawURLList?
    let cover: RawURLList?
    let originCover: RawURLList?

    enum CodingKeys: String, CodingKey {
        case width
        case height
        case duration
        case playAddr = "play_addr"
        case cover
        case originCover = "origin_cover"
    }

    var playURL: String? {
        let urls = playAddr?.urlList ?? []
        return urls.first(where: { $0.contains("/aweme/v1/play/") }) ?? urls.first
    }
}

private struct RawURLList: Decodable {
    let urlList: [String]?
    var firstURL: String? { urlList?.first }

    enum CodingKeys: String, CodingKey {
        case urlList = "url_list"
    }
}

private struct RawAuthor: Decodable {
    let name: String?
    let avatar: RawURLList?
    let secUid: String?
    let uid: FlexID?

    enum CodingKeys: String, CodingKey {
        case name = "nickname"
        case avatar = "avatar_thumb"
        case secUid = "sec_uid"
        case uid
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

    enum CodingKeys: String, CodingKey {
        case id = "cid"
        case text
        case user
        case digg = "digg_count"
        case createTime = "create_time"
        case replyCount = "reply_comment_total"
        case ip = "ip_label"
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
            ip: ip
        )
    }
}

private struct FlexID: Decodable {
    let value: String?

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if let string = try? container.decode(String.self) {
            value = string.isEmpty || string == "0" ? nil : string
        } else if let integer = try? container.decode(Int64.self),
                  integer > 0,
                  integer <= 9_007_199_254_740_991 {
            value = String(integer)
        } else {
            value = nil
        }
    }
}
