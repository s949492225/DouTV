import AppleTVWebViewKit
import Darwin
import DouTVCore
import Foundation
import UIKit

enum DouyinWebKitCrawlerError: LocalizedError {
    case unavailable
    case navigation(String)
    case pageTimeout
    case securityTimeout
    case scriptTimeout
    case script(String)
    case malformedPage

    var errorDescription: String? {
        switch self {
        case .unavailable:
            return "当前 tvOS 运行时没有可用的 WebKit"
        case .navigation(let reason):
            return "WebKit 页面加载失败：\(reason)"
        case .pageTimeout:
            return "WebKit 页面加载超时"
        case .securityTimeout:
            return "抖音页面安全组件尚未就绪"
        case .scriptTimeout:
            return "WebKit 请求脚本超时"
        case .script(let reason):
            return "WebKit 请求脚本失败：\(reason)"
        case .malformedPage:
            return "WebKit 返回了无法识别的作者作品"
        }
    }
}

/// Hidden WebKit crawler used only after the native signature path is rejected.
///
/// `AppleTVWebViewKit` loads the private WebKit framework that ships with
/// tvOS. The business layer remains `URLSession` + bundled JavaScriptCore
/// scripts; this context exists to run Douyin's own page security SDK.
@MainActor
final class DouyinWebKitCrawler {
    static let shared = DouyinWebKitCrawler()

    private var webViewObject: AnyObject?
    private var webView: UIView?
    private var hostWindow: UIWindow?
    private var loadedPageURL: String?
    private var generation = 0
    private var idleReleaseTask: Task<Void, Never>?
    private var isReadLeaseHeld = false
    private var readWaiters: [CheckedContinuation<Void, Never>] = []
    private let browserChallengeCookieNames: Set<String> = [
        "__ac_nonce",
        "__ac_signature"
    ]

    private init() {}

    func fetchAuthorPosts(
        secUid: String,
        cursor: String,
        cookies: DouyinCookieStore
    ) async throws -> FeedPage {
        let data = try await runRead(
            pageURL: DouyinQueryBuilder.host + "/user/" + secUid,
            cookies: cookies,
            prelude: DouyinScripts.prelude,
            body: DouyinScripts.authorPosts,
            arguments: [
                "secUid": secUid,
                "cursor": cursor,
                "dtrait": DouTVDeviceTrait.session
            ]
        )
        let page = try JSONDecoder().decode(FeedPage.self, from: data)
        return page
    }

    func pollLiveChat(
        webRID: String,
        cookies: DouyinCookieStore
    ) async throws -> [DouyinLiveChatSeed] {
        let data = try await runRead(
            pageURL: "https://live.douyin.com/\(webRID)",
            cookies: cookies,
            prelude: "",
            body: DouyinScripts.liveChatPoll,
            arguments: [:],
            reuseCurrentPage: true,
            requiresSecuritySDK: false
        )
        return try JSONDecoder().decode(
            [DouyinLiveChatSeed].self,
            from: data
        )
    }

    func runRead(
        pageURL: String,
        cookies: DouyinCookieStore,
        prelude: String,
        body: String,
        arguments: [String: String],
        reuseCurrentPage: Bool = false,
        requiresSecuritySDK: Bool = true
    ) async throws -> Data {
        await acquireReadLease()
        defer { releaseReadLease() }
        try Task.checkCancellation()
        do {
            do {
                try await prepare(
                    pageURL: pageURL,
                    cookies: cookies,
                    reuseCurrentPage: reuseCurrentPage,
                    requiresSecuritySDK: requiresSecuritySDK
                )
            } catch let error as DouyinWebKitCrawlerError
                where requiresSecuritySDK
                    && shouldRetryOnHomepage(
                    error,
                    requestedPageURL: pageURL
                ) {
                await clearBrowserCookies()
                releaseCachedPage()
                try await Task.sleep(for: .milliseconds(650))
                try Task.checkCancellation()
                try await prepare(
                    pageURL: DouyinQueryBuilder.host + "/",
                    cookies: cookies,
                    reuseCurrentPage: false,
                    requiresSecuritySDK: requiresSecuritySDK
                )
            }
            let data = try await runWithTransientRetry(
                prelude: prelude,
                body: body,
                arguments: arguments
            )
            await mergeBrowserCookies(into: cookies)
            scheduleIdleRelease()
            return data
        } catch {
            scheduleIdleRelease()
            throw error
        }
    }

    private func runWithTransientRetry(
        prelude: String,
        body: String,
        arguments: [String: String]
    ) async throws -> Data {
        var lastData: Data?
        for attempt in 0..<3 {
            let data = try await run(
                prelude: prelude,
                body: body,
                arguments: arguments
            )
            lastData = data
            if attempt == 0, transientFailure(in: data) {
                try await Task.sleep(for: .milliseconds(600))
                continue
            }
            if attempt == 1, transientFailure(in: data) {
                try await Task.sleep(for: .milliseconds(1_200))
                continue
            }
            return data
        }
        return lastData ?? Data()
    }

    private func transientFailure(in data: Data) -> Bool {
        guard
            let object = try? JSONSerialization.jsonObject(with: data)
                as? [String: Any],
            let status = object["status"] as? NSNumber
        else {
            return false
        }
        return status.intValue < 0
    }

    private func shouldRetryOnHomepage(
        _ error: DouyinWebKitCrawlerError,
        requestedPageURL: String
    ) -> Bool {
        guard
            case .navigation(let reason) = error,
            reason.contains("验证码"),
            requestedPageURL != DouyinQueryBuilder.host + "/"
        else {
            return false
        }
        return true
    }

    func probePage() async -> String {
        guard webViewObject != nil else { return "" }
        return (try? await evaluate(pageProbeScript)) ?? ""
    }

    func resetForTesting() {
        generation += 1
        idleReleaseTask?.cancel()
        idleReleaseTask = nil
        releaseCachedPage()
    }

    func clearSessionCookies() async {
        await acquireReadLease()
        defer { releaseReadLease() }
        await clearBrowserCookies()
        releaseCachedPage()
    }

    private func acquireReadLease() async {
        if !isReadLeaseHeld {
            isReadLeaseHeld = true
            return
        }
        await withCheckedContinuation { continuation in
            readWaiters.append(continuation)
        }
    }

    private func releaseReadLease() {
        if readWaiters.isEmpty {
            isReadLeaseHeld = false
        } else {
            readWaiters.removeFirst().resume()
        }
    }

    private func prepare(
        pageURL: String,
        cookies: DouyinCookieStore,
        reuseCurrentPage: Bool,
        requiresSecuritySDK: Bool
    ) async throws {
        idleReleaseTask?.cancel()
        idleReleaseTask = nil
        if reuseCurrentPage, await pageIsReady(expectedURL: pageURL) {
            await syncCookies(cookies)
            if requiresSecuritySDK {
                try await waitForSecuritySDK()
                _ = try await evaluate(requestBridgeScript)
            }
            return
        }
        let samePage = loadedPageURL == pageURL
        let pageReady = samePage
            ? await pageIsReady(expectedURL: pageURL)
            : false
        if !(samePage && pageReady) {
            let created = try await ensureWebView()
            await syncCookies(cookies)
            generation += 1
            let currentGeneration = generation
            loadedPageURL = pageURL
            guard let url = URL(string: pageURL) else {
                throw DouyinWebKitCrawlerError.navigation("无效 URL")
            }
            guard let webViewObject else {
                throw DouyinWebKitCrawlerError.unavailable
            }
            if created {
                _ = webViewObject.perform(
                    NSSelectorFromString("loadRequest:"),
                    with: URLRequest(url: url)
                )
            } else {
                try await Task.sleep(for: .milliseconds(120))
                _ = webViewObject.perform(NSSelectorFromString("stopLoading"))
                _ = webViewObject.perform(
                    NSSelectorFromString("loadRequest:"),
                    with: URLRequest(url: url)
                )
            }
            try await waitForDocument(
                generation: currentGeneration,
                expectedURL: pageURL
            )
        }

        await syncCookies(cookies)
        if requiresSecuritySDK {
            try await waitForSecuritySDK()
            _ = try await evaluate(requestBridgeScript)
        }
    }

    private func ensureWebView() async throws -> Bool {
        if webViewObject != nil {
            return false
        }
        guard WebViewSupport.isAvailable,
              let webViewClass = NSClassFromString("WKWebView") as? NSObject.Type,
              let configurationClass = NSClassFromString("WKWebViewConfiguration") as? NSObject.Type,
              let messageSend = dlsym(
                  UnsafeMutableRawPointer(bitPattern: -2),
                  "objc_msgSend"
              ) else {
            throw DouyinWebKitCrawlerError.unavailable
        }

        let configuration = configurationClass.init()
        disableImageResources(in: configuration)
        typealias Initialize = @convention(c) (
            AnyObject,
            Selector,
            CGRect,
            AnyObject
        ) -> AnyObject
        let initialize = unsafeBitCast(messageSend, to: Initialize.self)
        guard let allocated = webViewClass.perform(
            NSSelectorFromString("alloc")
        )?.takeUnretainedValue() else {
            throw DouyinWebKitCrawlerError.unavailable
        }
        let object = initialize(
            allocated,
            NSSelectorFromString("initWithFrame:configuration:"),
            // Match DouDuo's signed desktop page environment. The view remains
            // hidden and non-interactive; only the page security SDK uses it.
            CGRect(x: 0, y: 0, width: 1_200, height: 800),
            configuration
        )
        guard let view = object as? UIView else {
            throw DouyinWebKitCrawlerError.unavailable
        }

        if object.responds(to: NSSelectorFromString("setCustomUserAgent:")) {
            _ = object.perform(
                NSSelectorFromString("setCustomUserAgent:"),
                with: DouyinQueryBuilder.userAgent
            )
        }
        let host = try crawlerHostView()
        // Keep the page in the active render tree. A hidden WKWebView can pause
        // live-page timers and WebSocket delivery; DouDuo likewise keeps its
        // chat page at 0.01 alpha inside a non-interactive host.
        view.alpha = 0.01
        view.isUserInteractionEnabled = false
        view.accessibilityElementsHidden = true
        host.addSubview(view)

        webViewObject = object
        webView = view
        return true
    }

    private func disableImageResources(in configuration: AnyObject) {
        guard let preferences = configuration.value(forKey: "preferences") as AnyObject?
        else {
            return
        }
        if preferences.responds(to: NSSelectorFromString("setImagesEnabled:")) {
            preferences.setValue(false, forKey: "imagesEnabled")
        }
        if preferences.responds(to: NSSelectorFromString("_setImagesEnabled:")) {
            preferences.setValue(false, forKey: "_imagesEnabled")
        }
    }

    private func crawlerHostView() throws -> UIView {
        if let host = hostWindow?.rootViewController?.view {
            return host
        }
        guard let scene = UIApplication.shared.connectedScenes
            .compactMap({ $0 as? UIWindowScene })
            .first else {
            throw DouyinWebKitCrawlerError.unavailable
        }
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 2, height: 2))
        window.windowScene = scene
        window.windowLevel = .normal - 1
        window.backgroundColor = .clear
        window.isUserInteractionEnabled = false
        let controller = UIViewController()
        controller.view.backgroundColor = .clear
        window.rootViewController = controller
        window.isHidden = false
        hostWindow = window
        return controller.view
    }

    private func scheduleIdleRelease(
        after delay: Duration = .seconds(120)
    ) {
        idleReleaseTask?.cancel()
        idleReleaseTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: delay)
            guard !Task.isCancelled else { return }
            self?.releaseCachedPage()
        }
    }

    func releaseCachedPage() {
        idleReleaseTask?.cancel()
        idleReleaseTask = nil
        generation += 1

        guard let object = webViewObject, let view = webView else {
            hostWindow?.isHidden = true
            hostWindow = nil
            loadedPageURL = nil
            return
        }
        _ = object.perform(NSSelectorFromString("stopLoading"))
        webViewObject = nil
        webView = nil
        loadedPageURL = nil
        hostWindow?.isHidden = true
        hostWindow = nil

        // Keep the private WebView alive briefly after stopping. Releasing a
        // WebContent process during a navigation transition can trigger
        // WebKit's InvalidTransition assertion.
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(500))
            view.removeFromSuperview()
            _ = object
        }
    }

    private func pageIsReady(expectedURL: String) async -> Bool {
        guard
            let raw = try? await evaluate(pageProbeScript),
            let object = decodeObject(raw)
        else {
            return false
        }
        let title = object["title"] as? String ?? ""
        let bodyLength = (object["bodyLength"] as? NSNumber)?.intValue ?? 0
        let currentURL = object["url"] as? String ?? ""
        let minimumBodyLength: Int
        if expectedURL.contains("/search/") {
            minimumBodyLength = 20
        } else if expectedURL.contains("live.douyin.com/") {
            minimumBodyLength = 20
        } else {
            minimumBodyLength = 500
        }
        return object["ready"] as? String == "complete"
            && bodyLength > minimumBodyLength
            && !title.isEmpty
            && currentURL.hasPrefix(expectedURL)
    }

    private func waitForDocument(
        generation expectedGeneration: Int,
        expectedURL: String
    ) async throws {
        let deadline = Date().addingTimeInterval(28)
        while Date() < deadline {
            try Task.checkCancellation()
            guard expectedGeneration == generation else { return }
            if let raw = try? await evaluate(pageProbeScript),
               let object = decodeObject(raw),
               (object["title"] as? String)?.contains("验证码中间页") == true {
                throw DouyinWebKitCrawlerError.navigation("需要完成验证码")
            }
            if await pageIsReady(expectedURL: expectedURL) {
                return
            }
            try await Task.sleep(for: .milliseconds(250))
        }
        #if DEBUG
        let probe = (try? await evaluate(pageProbeScript)) ?? ""
        print("DOUTV_WEBKIT_PAGE_TIMEOUT expected=\(expectedURL) probe=\(probe)")
        #endif
        throw DouyinWebKitCrawlerError.pageTimeout
    }

    private func waitForSecuritySDK() async throws {
        let deadline = Date().addingTimeInterval(18)
        while Date() < deadline {
            try Task.checkCancellation()
            guard
                let raw = try? await evaluate(securityProbeScript),
                let object = decodeObject(raw)
            else {
                try await Task.sleep(for: .milliseconds(250))
                continue
            }
            let xhrHooked = (object["xhrHooked"] as? NSNumber)?.boolValue == true
            let crawlerReady = (object["crawler"] as? NSNumber)?.boolValue == true
            // The bundled bridge sends reads through XMLHttpRequest. Waiting
            // only for fetch can hand back a page whose XHR calls are unsigned.
            if crawlerReady, xhrHooked {
                return
            }
            try await Task.sleep(for: .milliseconds(250))
        }
        throw DouyinWebKitCrawlerError.securityTimeout
    }

    private func run(
        prelude: String,
        body: String,
        arguments: [String: String]
    ) async throws -> Data {
        guard webViewObject != nil else {
            throw DouyinWebKitCrawlerError.unavailable
        }
        let names = arguments.keys.sorted()
        let values = try names.map { try jsLiteral(arguments[$0] ?? "") }
        let source = """
        window.__doutvWebKitResult = null;
        (async function(\(names.joined(separator: ","))) {
          const req = window.__doutvWebKitRequest;
          \(prelude)
          \(body)
        })(\(values.joined(separator: ","))).then(function(value) {
          window.__doutvWebKitResult = { ok: true, value: String(value) };
        }).catch(function(error) {
          window.__doutvWebKitResult = {
            ok: false,
            value: String(error && error.stack || error)
          };
        });
        true;
        """
        _ = try await evaluate(source)

        let deadline = Date().addingTimeInterval(25)
        while Date() < deadline {
            try Task.checkCancellation()
            guard
                let raw = try? await evaluate(resultProbeScript),
                let object = decodeObject(raw)
            else {
                try await Task.sleep(for: .milliseconds(120))
                continue
            }
            guard let ok = object["ok"] as? Bool else {
                try await Task.sleep(for: .milliseconds(120))
                continue
            }
            guard ok, let value = object["value"] as? String else {
                _ = try? await evaluate("window.__doutvWebKitResult = null; true")
                throw DouyinWebKitCrawlerError.script(
                    object["value"] as? String ?? "未知错误"
                )
            }
            guard let payload = value.data(using: .utf8) else {
                throw DouyinWebKitCrawlerError.malformedPage
            }
            _ = try? await evaluate("window.__doutvWebKitResult = null; true")
            return payload
        }
        throw DouyinWebKitCrawlerError.scriptTimeout
    }

    private func evaluate(_ script: String) async throws -> String? {
        guard let webViewObject,
              let messageSend = dlsym(
                  UnsafeMutableRawPointer(bitPattern: -2),
                  "objc_msgSend"
              ) else {
            throw DouyinWebKitCrawlerError.unavailable
        }
        typealias Completion = @convention(block) (AnyObject?, NSError?) -> Void
        typealias Evaluate = @convention(c) (
            AnyObject,
            Selector,
            String,
            Completion
        ) -> Void
        let evaluate = unsafeBitCast(messageSend, to: Evaluate.self)
        let result: (AnyObject?, NSError?) = await withCheckedContinuation {
            continuation in
            let completion: Completion = { value, error in
                continuation.resume(returning: (value, error))
            }
            evaluate(
                webViewObject,
                NSSelectorFromString("evaluateJavaScript:completionHandler:"),
                script,
                completion
            )
        }
        if let error = result.1 {
            throw DouyinWebKitCrawlerError.script(error.localizedDescription)
        }
        if let string = result.0 as? String {
            return string
        }
        return result.0.map { String(describing: $0) }
    }

    private func syncCookies(_ cookies: DouyinCookieStore) async {
        guard let store = cookieStoreObject() else { return }
        for (name, value) in cookies.values
            where !value.isEmpty
                && !browserChallengeCookieNames.contains(name) {
            guard let cookie = HTTPCookie(properties: [
                .domain: ".douyin.com",
                .path: "/",
                .name: name,
                .value: value,
                .secure: "TRUE",
                .expires: Date().addingTimeInterval(86_400)
            ]) else {
                continue
            }
            await setCookie(cookie, on: store)
        }
    }

    private func clearBrowserCookies() async {
        guard let store = cookieStoreObject() else { return }
        for cookie in await allCookies(from: store) {
            await deleteCookie(cookie, on: store)
        }
    }

    private func mergeBrowserCookies(into cookies: DouyinCookieStore) async {
        guard let store = cookieStoreObject() else { return }
        let browserCookies = await allCookies(from: store)
        cookies.merge(browserCookies)
    }

    private func cookieStoreObject() -> AnyObject? {
        guard let dataStoreClass = NSClassFromString("WKWebsiteDataStore") as? NSObject.Type,
              let dataStore = dataStoreClass.perform(
                  NSSelectorFromString("defaultDataStore")
              )?.takeUnretainedValue() else {
            return nil
        }
        return dataStore.value(forKey: "httpCookieStore") as AnyObject?
    }

    private func setCookie(_ cookie: HTTPCookie, on store: AnyObject) async {
        guard let messageSend = dlsym(
            UnsafeMutableRawPointer(bitPattern: -2),
            "objc_msgSend"
        ) else {
            return
        }
        typealias Completion = @convention(block) () -> Void
        typealias SetCookie = @convention(c) (
            AnyObject,
            Selector,
            HTTPCookie,
            Completion
        ) -> Void
        let setCookie = unsafeBitCast(messageSend, to: SetCookie.self)
        await withCheckedContinuation { continuation in
            let completion: Completion = {
                continuation.resume()
            }
            setCookie(
                store,
                NSSelectorFromString("setCookie:completionHandler:"),
                cookie,
                completion
            )
        }
    }

    private func deleteCookie(_ cookie: HTTPCookie, on store: AnyObject) async {
        guard let messageSend = dlsym(
            UnsafeMutableRawPointer(bitPattern: -2),
            "objc_msgSend"
        ) else {
            return
        }
        typealias Completion = @convention(block) () -> Void
        typealias DeleteCookie = @convention(c) (
            AnyObject,
            Selector,
            HTTPCookie,
            Completion
        ) -> Void
        let deleteCookie = unsafeBitCast(messageSend, to: DeleteCookie.self)
        await withCheckedContinuation { continuation in
            let completion: Completion = {
                continuation.resume()
            }
            deleteCookie(
                store,
                NSSelectorFromString("deleteCookie:completionHandler:"),
                cookie,
                completion
            )
        }
    }

    private func allCookies(from store: AnyObject) async -> [HTTPCookie] {
        guard let messageSend = dlsym(
            UnsafeMutableRawPointer(bitPattern: -2),
            "objc_msgSend"
        ) else {
            return []
        }
        typealias Completion = @convention(block) (NSArray) -> Void
        typealias GetAllCookies = @convention(c) (
            AnyObject,
            Selector,
            Completion
        ) -> Void
        let getAllCookies = unsafeBitCast(messageSend, to: GetAllCookies.self)
        return await withCheckedContinuation { continuation in
            let completion: Completion = { cookies in
                continuation.resume(returning: cookies as? [HTTPCookie] ?? [])
            }
            getAllCookies(
                store,
                NSSelectorFromString("getAllCookies:"),
                completion
            )
        }
    }

    private func decodeObject(_ raw: String) -> [String: Any]? {
        guard let data = raw.data(using: .utf8) else { return nil }
        return try? JSONSerialization.jsonObject(with: data) as? [String: Any]
    }

    private func jsLiteral(_ value: String) throws -> String {
        let data = try JSONSerialization.data(
            withJSONObject: value,
            options: [.fragmentsAllowed]
        )
        guard let literal = String(data: data, encoding: .utf8) else {
            throw DouyinWebKitCrawlerError.malformedPage
        }
        return literal
    }

    private let pageProbeScript = #"""
    (function() {
      var body = document.body && document.body.innerText || '';
      return JSON.stringify({
        ready: document.readyState || '',
        title: document.title || '',
        bodyLength: body.length,
        url: location.href || '',
        userAgent: navigator.userAgent || ''
      });
    })()
    """#

    private let securityProbeScript = #"""
    (function() {
      var xhrHooked = false;
      var fetchHooked = false;
      try {
        xhrHooked = !/native code/.test(XMLHttpRequest.prototype.send.toString());
      } catch (e) {}
      try {
        fetchHooked = typeof fetch === 'function'
          && !/native code/.test(window.fetch.toString());
      } catch (e) {}
      return JSON.stringify({
        xhrHooked: xhrHooked,
        fetchHooked: fetchHooked,
        crawler: typeof window.byted_acrawler !== 'undefined',
        title: document.title || ''
      });
    })()
    """#

    private let requestBridgeScript = #"""
    (function() {
      if (window.__doutvWebKitRequest) return true;
      window.__doutvWebKitRequest = function(method, path, body, headers) {
        return new Promise(function(resolve) {
          var xhr = new XMLHttpRequest();
          var finished = false;
          function finish(value) {
            if (finished) return;
            finished = true;
            resolve(value);
          }
          xhr.timeout = 15000;
          xhr.ontimeout = function() {
            finish({ s: -2, t: '', u: '', h: '' });
          };
          setTimeout(function() {
            try { xhr.abort(); } catch (e) {}
            finish({ s: -3, t: '', u: '', h: '' });
          }, 14000);
          xhr.open(method, path, true);
          xhr.withCredentials = true;
          Object.keys(headers || {}).forEach(function(name) {
            xhr.setRequestHeader(name, String(headers[name]));
          });
          if (method === 'POST') {
            xhr.setRequestHeader(
              'Content-Type',
              'application/x-www-form-urlencoded; charset=UTF-8'
            );
          }
          xhr.onload = function() {
            var responseHeaders = '';
            try { responseHeaders = xhr.getAllResponseHeaders() || ''; } catch (e) {}
            finish({
              s: xhr.status,
              t: xhr.responseText || '',
              u: String(xhr.responseURL || ''),
              h: responseHeaders
            });
          };
          xhr.onerror = function() {
            finish({ s: -1, t: '', u: '', h: '' });
          };
          xhr.send(body == null ? null : body);
        });
      };
      return true;
    })()
    """#

    private let resultProbeScript = #"""
    JSON.stringify(window.__doutvWebKitResult || null)
    """#
}
