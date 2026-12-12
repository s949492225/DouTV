import Foundation
import Security

@MainActor
final class DouyinLoginCoordinator: ObservableObject {
    enum Phase: Equatable {
        case idle
        case loading
        case waiting
        case scanned
        case requiresMFA
        case done
        case failed(String)
    }

    @Published private(set) var phase: Phase = .idle
    @Published private(set) var qrImageData: Data?
    @Published private(set) var expiresAt: Date?
    @Published private(set) var mfaHint = ""
    @Published private(set) var mfaError = ""
    @Published private(set) var busy = false

    private let client: DouyinClient
    private let cookies: DouyinCookieStore
    private let usesFixture: Bool
    private let redirectSession: URLSession
    private let noRedirectSession: URLSession

    private var traceID = ""
    private var portrait = ""
    private var currentToken = ""
    private var verifyTicket: String?
    private var mfaData: [String: Any]?
    private var pollTask: Task<Void, Never>?
    private var strategyPrepared = false

    init(client: DouyinClient, usesFixture: Bool = false) {
        self.client = client
        cookies = client.sessionCookies
        self.usesFixture = usesFixture

        let redirectConfiguration = URLSessionConfiguration.ephemeral
        redirectConfiguration.httpCookieStorage = nil
        redirectConfiguration.httpShouldSetCookies = false
        redirectConfiguration.timeoutIntervalForRequest = 16
        redirectSession = URLSession(configuration: redirectConfiguration)

        let noRedirectConfiguration = URLSessionConfiguration.ephemeral
        noRedirectConfiguration.httpCookieStorage = nil
        noRedirectConfiguration.httpShouldSetCookies = false
        noRedirectConfiguration.timeoutIntervalForRequest = 16
        noRedirectSession = URLSession(
            configuration: noRedirectConfiguration,
            delegate: LoginNoRedirectDelegate(),
            delegateQueue: nil
        )
    }

    var loggedIn: Bool {
        cookies.isLoggedIn
    }

    func start() async {
        pollTask?.cancel()
        phase = .loading
        qrImageData = nil
        expiresAt = nil
        mfaData = nil
        verifyTicket = nil
        currentToken = ""
        busy = true
        defer { busy = false }

        client.refreshAuthState()
        if cookies.isLoggedIn {
            phase = .done
            return
        }
        if usesFixture {
            qrImageData = Data(
                base64Encoded: "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAusB9Y9Zt9kAAAAASUVORK5CYII="
            )
            expiresAt = Date().addingTimeInterval(300)
            if ProcessInfo.processInfo.environment["DOUTV_UI_LOGIN_SUCCESS"] == "1" {
                cookies.set("sessionid", "doutv-ui-login-success")
                cookies.set("uid_tt", "doutv-ui-login-account")
                client.refreshAuthState()
                phase = .done
            } else {
                phase = .waiting
            }
            return
        }
        startSession()
        await bootstrap()
        DouyinNativeTicket.prepareLogin(cookies: cookies)
        await prepareStrategy()
        await fetchQRCode()
    }

    func cancel() {
        pollTask?.cancel()
        pollTask = nil
        if phase != .done {
            phase = .idle
        }
    }

    func reset() {
        pollTask?.cancel()
        pollTask = nil
        phase = .idle
        qrImageData = nil
        expiresAt = nil
        mfaData = nil
        verifyTicket = nil
        mfaError = ""
    }

    func refreshQRCode() async {
        pollTask?.cancel()
        pollTask = nil
        phase = .loading
        busy = true
        await fetchQRCode()
        busy = false
    }

    func resendMFACode() async {
        guard mfaData != nil, !busy else { return }
        busy = true
        defer { busy = false }
        mfaError = ""
        let result = await mfaRequest(path: "/passport/web/send_code/", form: mfaForm(code: nil))
        if result.ok {
            mfaHint = "验证码已重新发送"
        } else {
            mfaError = result.error.isEmpty ? "验证码发送失败" : result.error
        }
    }

    func submitMFACode(_ code: String) async {
        let digits = code.filter(\.isNumber)
        guard digits.count >= 4 else {
            mfaError = "请输入短信验证码"
            return
        }
        guard !busy else { return }
        busy = true
        defer { busy = false }
        mfaError = ""
        let result = await mfaRequest(
            path: "/passport/web/validate_code/",
            form: mfaForm(code: digits)
        )
        let ticket = (result.data["ticket"] as? String)
            ?? ((result.data["data"] as? [String: Any])?["ticket"] as? String)
            ?? ""
        guard result.ok, !ticket.isEmpty else {
            mfaError = result.ok ? "验证成功但未拿到登录票据" : result.error
            return
        }
        verifyTicket = ticket
        mfaData = nil
        mfaHint = ""
        phase = .scanned
        expiresAt = Date().addingTimeInterval(60)
        startPolling(token: currentToken)
    }

    func logout() {
        pollTask?.cancel()
        pollTask = nil
        client.clearAuthenticationSession()
        #if os(tvOS)
        if !client.usesIsolatedSession {
            Task { @MainActor in
                await DouyinWebKitCrawler.shared.clearSessionCookies()
            }
        }
        #endif
        phase = .idle
    }

    private func startSession() {
        var bytes = [UInt8](repeating: 0, count: 4)
        if SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes) != errSecSuccess {
            bytes = [UInt8](repeating: 0, count: 4).map { _ in UInt8.random(in: 0...255) }
        }
        traceID = bytes.map { String(format: "%02x", $0) }.joined()
        portrait = UUID().uuidString.lowercased() + ".login"
        cookies.set("biz_trace_id", traceID)
        strategyPrepared = false
    }

    private func bootstrap() async {
        _ = await send(
            method: "GET",
            url: URL(string: DouyinPassport.host + "/")!,
            headers: [
                "Accept": "text/html,application/xhtml+xml",
                "User-Agent": DouyinQueryBuilder.userAgent,
                "Accept-Language": "zh-CN,zh;q=0.9",
                "Accept-Encoding": "identity"
            ],
            followRedirect: true
        )

        if cookies.value("ttwid") == nil {
            let body = #"{"aid":10006,"service":"sso.douyin.com","needFid":false,"union":true,"unionHost":"https://ttwid.bytedance.com","migrate_info":null,"fid":""}"#
            let result = await send(
                method: "POST",
                url: URL(string: "https://ttwid.bytedance.com/ttwid/union/register/")!,
                headers: [
                    "Content-Type": "application/json",
                    "Accept": "application/json, text/plain, */*",
                    "User-Agent": DouyinQueryBuilder.userAgent
                ],
                body: body,
                followRedirect: true
            )
            if
                let data = result.text.data(using: .utf8),
                let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                let redirect = object["redirect_url"] as? String,
                let url = URL(string: redirect)
            {
                _ = await send(
                    method: "GET",
                    url: url,
                    headers: [
                        "Accept": "application/json, text/plain, */*",
                        "User-Agent": DouyinQueryBuilder.userAgent
                    ],
                    followRedirect: true
                )
            }
        }

        if cookies.value("msToken") == nil {
            cookies.set("msToken", DouyinRandom.token(length: 107))
        }
        if cookies.value("UIFID_TEMP") == nil {
            cookies.set("UIFID_TEMP", DouyinRandom.hex(bytes: 40))
        }
        if cookies.value("s_v_web_id") == nil {
            cookies.set("s_v_web_id", DouyinRandom.verifyFingerprint())
        }

        if cookies.value("webid") == nil {
            let object: [String: Any] = [
                "app_id": 6383,
                "url": DouyinPassport.host + "/",
                "user_agent": DouyinQueryBuilder.userAgent,
                "referer": "",
                "user_unique_id": ""
            ]
            if let body = try? JSONSerialization.data(withJSONObject: object),
               let text = String(data: body, encoding: .utf8) {
                let result = await send(
                    method: "POST",
                    url: URL(string: "https://mcs.zijieapi.com/webid")!,
                    headers: [
                        "Content-Type": "application/json",
                        "User-Agent": DouyinQueryBuilder.userAgent
                    ],
                    body: text,
                    followRedirect: true
                )
                if
                    let data = result.text.data(using: .utf8),
                    let decoded = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                    let webID = decoded["web_id"] as? String,
                    webID.count >= 6
                {
                    cookies.set("webid", webID)
                }
            }
        }
    }

    private func prepareStrategy() async {
        guard !strategyPrepared else { return }
        let path = "/passport/general/login_guiding_strategy/"
        let query = DouyinPassport.signedQuery(
            DouyinPassport.base(.strategy, traceID: traceID, verifyFingerprint: nil),
            body: [],
            cookies: cookies
        )
        var headers = DouyinPassport.headers(
            path: path,
            post: false,
            traceID: traceID,
            portrait: portrait,
            sessionDTrait: nil,
            cookies: cookies
        )
        headers.removeValue(forKey: "web-sdk-version")
        headers.removeValue(forKey: "x-tt-passport-verify-portrait")
        _ = await send(
            method: "GET",
            url: URL(string: DouyinPassport.host + path + "?" + query)!,
            headers: headers,
            followRedirect: false
        )
        strategyPrepared = true
    }

    private func fetchQRCode() async {
        let fingerprint = cookies.value("s_v_web_id") ?? DouyinRandom.verifyFingerprint()
        cookies.set("s_v_web_id", fingerprint)
        let path = "/passport/web/get_qrcode/"
        let query = DouyinPassport.signedQuery(
            DouyinPassport.base(.qr, traceID: traceID, verifyFingerprint: fingerprint),
            body: [],
            cookies: cookies
        )
        let headers = DouyinPassport.headers(
            path: path,
            post: false,
            traceID: traceID,
            portrait: portrait,
            sessionDTrait: DouTVDeviceTrait.session,
            cookies: cookies
        )
        let result = await send(
            method: "GET",
            url: URL(string: DouyinPassport.host + path + "?" + query)!,
            headers: headers,
            followRedirect: true
        )
        guard
            let data = result.text.data(using: .utf8),
            let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
        else {
            phase = .failed("二维码加载失败，请检查网络")
            return
        }
        let payload = (object["data"] as? [String: Any]) ?? object
        guard
            let token = payload["token"] as? String, !token.isEmpty,
            var qr = payload["qrcode"] as? String
        else {
            let description = (payload["description"] as? String)
                ?? (object["description"] as? String)
                ?? "抖音没有返回二维码"
            phase = .failed(description)
            return
        }
        if let marker = qr.range(of: "base64,") {
            qr = String(qr[marker.upperBound...])
        }
        guard let image = Data(base64Encoded: qr) else {
            phase = .failed("二维码数据无法解析")
            return
        }
        currentToken = token
        qrImageData = image
        expiresAt = Date().addingTimeInterval(55)
        phase = .waiting
        startPolling(token: token)
    }

    private func startPolling(token: String) {
        pollTask?.cancel()
        pollTask = Task { @MainActor [weak self] in
            guard let self else { return }
            var misses = 0
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(2))
                guard !Task.isCancelled else { return }
                if self.loggedIn {
                    await self.completeLogin(redirect: "")
                    return
                }
                if let expiresAt = self.expiresAt, Date() > expiresAt {
                    await self.fetchQRCode()
                    return
                }
                guard let result = await self.poll(token: token) else {
                    misses += 1
                    if misses > 60 {
                        self.phase = .failed("二维码已过期")
                        return
                    }
                    continue
                }
                misses = 0
                if self.loggedIn || result.redirect != nil {
                    await self.completeLogin(redirect: result.redirect ?? "")
                    return
                }
                if result.needsMFA {
                    self.beginMFA(result.data)
                    return
                }
                if result.errorCode == 4031 {
                    await self.fetchQRCode()
                    return
                }
                switch result.status.lowercased() {
                case "2", "scan", "scanned":
                    self.phase = .scanned
                default:
                    break
                }
            }
        }
    }

    private struct PollResult {
        let redirect: String?
        let status: String
        let errorCode: Int
        let data: [String: Any]

        var needsMFA: Bool {
            errorCode == 2046 || (data["account_flow"] as? String) == "verify"
        }
    }

    private func poll(token: String) async -> PollResult? {
        let path = "/passport/web/check_qrconnect/"
        var body: [(String, String)] = [
            ("need_logo", "false"),
            ("is_frontier", "false"),
            ("token", token),
            ("is_new_login", "1"),
            ("next", DouyinPassport.host),
            ("need_short_url", "true")
        ]
        if let verifyTicket {
            body += [
                ("verify_ticket", verifyTicket),
                ("std_verify_way", "mobile_sms_verify")
            ]
        }
        let query = DouyinPassport.signedQuery(
            DouyinPassport.base(
                .status,
                traceID: traceID,
                verifyFingerprint: cookies.value("s_v_web_id")
            ),
            body: body,
            cookies: cookies
        )
        let headers = DouyinPassport.headers(
            path: path,
            post: true,
            traceID: traceID,
            portrait: portrait,
            sessionDTrait: DouTVDeviceTrait.session,
            cookies: cookies
        )
        let form = body.map { "\($0.0)=\(DouyinPassport.encComponent($0.1))" }.joined(separator: "&")
        let response = await send(
            method: "POST",
            url: URL(string: DouyinPassport.host + path + "?" + query)!,
            headers: headers,
            body: form,
            followRedirect: false
        )
        if let location = response.location, !location.isEmpty {
            return PollResult(redirect: location, status: "3", errorCode: 0, data: [:])
        }
        guard
            let data = response.text.data(using: .utf8),
            let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
        else {
            return nil
        }
        var payload = (object["data"] as? [String: Any]) ?? object
        for key in ["redirect_url", "redirect_uri", "login_url", "status", "error_code", "description"]
            where payload[key] == nil {
            payload[key] = object[key]
        }
        let errorCode = (payload["error_code"] as? Int)
            ?? Int("\(payload["error_code"] ?? 0)")
            ?? 0
        let status = (payload["status"] as? String) ?? "\(payload["status"] ?? "")"
        var redirect: String?
        for key in ["redirect_url", "redirect_uri", "login_url"] {
            if let value = payload[key] as? String {
                if value.hasPrefix("//") {
                    redirect = "https:" + value
                    break
                }
                if value.hasPrefix("https://") || value.hasPrefix("/") {
                    redirect = value
                    break
                }
            }
        }
        return PollResult(redirect: redirect, status: status, errorCode: errorCode, data: payload)
    }

    private func completeLogin(redirect: String) async {
        pollTask?.cancel()
        pollTask = nil
        var url = redirect.isEmpty
            ? URL(string: DouyinPassport.host + "/")!
            : URL(string: redirect, relativeTo: URL(string: DouyinPassport.host))!
        for _ in 0..<6 {
            guard url.host?.hasSuffix("douyin.com") == true else { break }
            let response = await send(
                method: "GET",
                url: url,
                headers: [
                    "Accept": "text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8",
                    "Referer": DouyinPassport.host + "/",
                    "User-Agent": DouyinQueryBuilder.userAgent
                ],
                followRedirect: false
            )
            guard
                (300..<400).contains(response.status),
                let location = response.location,
                let next = URL(string: location, relativeTo: url)
            else {
                break
            }
            url = next
        }
        _ = await send(
            method: "GET",
            url: URL(string: DouyinPassport.host + "/")!,
            headers: [
                "Accept": "text/html,application/xhtml+xml",
                "User-Agent": DouyinQueryBuilder.userAgent
            ],
            followRedirect: true
        )
        if !DouyinNativeTicket.hasTicket {
            await fetchTicketCertificate()
        }
        client.refreshAuthState()
        if loggedIn {
            phase = .done
            mfaData = nil
        } else {
            phase = .failed("登录未完成，请重新扫码")
        }
    }

    private func fetchTicketCertificate() async {
        let path = "/passport/ticket_guard/get_client_cert/"
        let body = "server_data=1&aid=6383"
        var headers = [
            "Accept": "application/json",
            "Content-Type": "application/x-www-form-urlencoded",
            "Referer": DouyinPassport.host + "/",
            "Origin": DouyinPassport.host,
            "User-Agent": DouyinQueryBuilder.userAgent
        ]
        headers["Cookie"] = cookies.header
        _ = await send(
            method: "POST",
            url: URL(string: DouyinPassport.host + path + "?aid=6383&is_from_ttaccountsdk=1")!,
            headers: headers,
            body: body,
            followRedirect: true
        )
    }

    private func beginMFA(_ data: [String: Any]) {
        mfaData = data
        pollTask?.cancel()
        pollTask = nil
        mfaHint = "抖音要求短信验证，正在发送验证码…"
        mfaError = ""
        phase = .requiresMFA
        Task { [weak self] in
            await self?.resendMFACode()
        }
    }

    private func mfaForm(code: String?) -> [(String, String)] {
        guard let mfaData else { return [] }
        var form: [(String, String)] = [
            ("encrypt_uid", "\(mfaData["encrypt_uid"] ?? "")"),
            ("verify_ticket", "\(mfaData["verify_ticket"] ?? "")")
        ]
        if let common = mfaData["common_params"] as? [String: Any] {
            for (key, value) in common.sorted(by: { $0.key < $1.key }) {
                let string: String
                if let value = value as? String {
                    string = value
                } else if JSONSerialization.isValidJSONObject(value),
                          let data = try? JSONSerialization.data(withJSONObject: value) {
                    string = String(decoding: data, as: UTF8.self)
                } else {
                    string = "\(value)"
                }
                if let index = form.firstIndex(where: { $0.0 == key }) {
                    form[index].1 = string
                } else {
                    form.append((key, string))
                }
            }
        }
        var action = "22"
        if let value = smsWay(mfaData)?["act_type"] {
            let string = "\(value)"
            if !string.isEmpty { action = string }
        }
        form += [
            ("type", DouyinPassport.x5(action)),
            ("aid", "6383"),
            ("std_verify_way", "mobile_sms_verify"),
            ("new_authn_sdk_version", "1.0.0.413"),
            ("mix_mode", "1")
        ]
        if let code, !code.isEmpty {
            form.append(("code", DouyinPassport.x5(code)))
        }
        return form
    }

    private func mfaRequest(
        path: String,
        form: [(String, String)]
    ) async -> (ok: Bool, data: [String: Any], error: String) {
        let queryPairs: [(String, String)] = [
            ("passport_jssdk_version", "5.1.2"),
            ("passport_jssdk_type", "lite"),
            ("is_from_ttaccountsdk", "1"),
            ("aid", "6383"),
            ("language", "zh"),
            ("account_app_language", "zh-CN"),
            ("new_authn_sdk_version", "1.0.0.413")
        ]
        let body = form.map {
            "\($0.0)=\(DouyinPassport.encComponent($0.1))"
        }.joined(separator: "&")
        let response = await send(
            method: "POST",
            url: URL(string: DouyinPassport.host + path + "?" + DouyinPassport.query(queryPairs))!,
            headers: [
                "Accept": "application/json, text/javascript",
                "Origin": DouyinPassport.host,
                "Referer": DouyinPassport.host + "/",
                "Content-Type": "application/x-www-form-urlencoded",
                "User-Agent": DouyinQueryBuilder.userAgent,
                "Accept-Language": "zh-CN,zh;q=0.9",
                "Accept-Encoding": "identity"
            ],
            body: body,
            followRedirect: true
        )
        guard
            let data = response.text.data(using: .utf8),
            let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
        else {
            return (false, [:], "验证服务无响应")
        }
        let payload = (object["data"] as? [String: Any]) ?? [:]
        let errorCode = (payload["error_code"] as? Int)
            ?? (object["error_code"] as? Int)
            ?? 0
        if errorCode != 0 {
            let description = (payload["description"] as? String)
                ?? (object["description"] as? String)
                ?? "验证服务返回错误（\(errorCode)）"
            return (false, payload, description)
        }
        return (true, payload, "")
    }

    private func smsWay(_ data: [String: Any]) -> [String: Any]? {
        (data["verify_ways"] as? [[String: Any]])?
            .first { ($0["verify_way"] as? String) == "mobile_sms_verify" }
    }

    private struct LoginResponse {
        let status: Int
        let text: String
        let location: String?
    }

    private func send(
        method: String,
        url: URL,
        headers: [String: String],
        body: String? = nil,
        followRedirect: Bool
    ) async -> LoginResponse {
        var request = URLRequest(url: url)
        request.httpMethod = method
        request.httpBody = body.map { Data($0.utf8) }
        for (name, value) in headers {
            request.setValue(value, forHTTPHeaderField: name)
        }
        if !cookies.header.isEmpty {
            request.setValue(cookies.header, forHTTPHeaderField: "Cookie")
        }
        do {
            let session = followRedirect ? redirectSession : noRedirectSession
            let (data, response) = try await session.data(for: request)
            guard let http = response as? HTTPURLResponse else {
                return LoginResponse(status: -2, text: "", location: nil)
            }
            cookies.merge(http)
            DouyinNativeTicket.capture(http, cookies: cookies)
            client.refreshAuthState()
            return LoginResponse(
                status: http.statusCode,
                text: String(decoding: data, as: UTF8.self),
                location: http.value(forHTTPHeaderField: "Location")
            )
        } catch {
            return LoginResponse(status: -1, text: "", location: nil)
        }
    }
}

private final class LoginNoRedirectDelegate: NSObject, URLSessionTaskDelegate {
    func urlSession(
        _ session: URLSession,
        task: URLSessionTask,
        willPerformHTTPRedirection response: HTTPURLResponse,
        newRequest request: URLRequest
    ) async -> URLRequest? {
        nil
    }
}
