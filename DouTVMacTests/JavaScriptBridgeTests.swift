import DouTVCore
import XCTest

@MainActor
final class JavaScriptBridgeTests: XCTestCase {
    func testFeedScriptBuildsSignedQueryAndMapsPlaybackURL() async throws {
        let engine = DouyinJavaScriptEngine()
        let fixture = #"""
        {
          "status_code": 0,
          "has_more": 1,
          "aweme_list": [{
            "aweme_id": "7123456789012345678",
            "desc": "JavaScriptCore bridge fixture",
            "create_time": 1765000000,
            "video": {
              "width": 1080,
              "height": 1920,
              "duration": 32000,
              "play_addr": {"url_list": ["https://cdn.example/video.mp4"]},
              "origin_cover": {"url_list": ["https://cdn.example/cover.jpg"]}
            },
            "author": {
              "nickname": "bridge-author",
              "sec_uid": "sec-fixture",
              "avatar_thumb": {"url_list": ["https://cdn.example/avatar.jpg"]}
            },
            "statistics": {
              "digg_count": 42,
              "comment_count": 7,
              "collect_count": 3,
              "share_count": 1
            },
            "music": {"title": "fixture music"}
          }]
        }
        """#

        let data = try await engine.run(
            prelude: DouyinScripts.prelude,
            body: DouyinScripts.feed,
            arguments: ["refresh": "3", "pull": "2"],
            requestHandler: { request in
                XCTAssertEqual(request.method, "GET")
                XCTAssertTrue(request.path.hasPrefix("/aweme/v1/web/tab/feed/?"))
                XCTAssertTrue(request.path.contains("browser_name=Chrome"))
                return DouyinJSResponse(
                    status: 200,
                    body: fixture,
                    url: "https://www.douyin.com" + request.path,
                    headers: ""
                )
            }
        )
        let page = try JSONDecoder().decode(FeedPage.self, from: data)

        XCTAssertEqual(page.status, 200)
        XCTAssertTrue(page.hasMore)
        XCTAssertEqual(page.items.first?.id, "7123456789012345678")
        XCTAssertEqual(page.items.first?.duration, 32)
        XCTAssertEqual(page.items.first?.author.name, "bridge-author")
        XCTAssertEqual(page.items.first?.play, "https://cdn.example/video.mp4")
    }

    func testJavaScriptExceptionIsSurfaced() async {
        let engine = DouyinJavaScriptEngine()

        do {
            _ = try await engine.run(
                prelude: "",
                body: "throw new Error('intentional');",
                arguments: [:],
                requestHandler: { _ in
                    DouyinJSResponse(status: 200, body: "", url: "", headers: "")
                }
            )
            XCTFail("Expected the JavaScript exception to be surfaced")
        } catch {
            XCTAssertNotNil(error.localizedDescription)
        }
    }

    func testSearchScriptMapsResultsAndCursor() async throws {
        let engine = DouyinJavaScriptEngine()
        let fixture = #"""
        {
          "status_code": 0,
          "has_more": true,
          "cursor": 20,
          "log_pb": {"impr_id": "search-fixture"},
          "data": [{
            "type": 1,
            "aweme_info": {
              "aweme_id": "7000000000000000002",
              "desc": "搜索测试作品",
              "video": {
                "width": 1920,
                "height": 1080,
                "duration": 15000,
                "play_addr": {"url_list": ["https://cdn.example/search.mp4"]}
              },
              "author": {"nickname": "search-author"},
              "statistics": {"digg_count": 9}
            }
          }]
        }
        """#

        let data = try await engine.run(
            prelude: DouyinScripts.prelude,
            body: DouyinScripts.search,
            arguments: ["keyword": "风景", "cursor": "0"],
            requestHandler: { request in
                XCTAssertTrue(request.path.contains("/aweme/v1/web/general/search/single/?"))
                XCTAssertTrue(request.path.contains("keyword=%E9%A3%8E%E6%99%AF"))
                return DouyinJSResponse(
                    status: 200,
                    body: fixture,
                    url: "https://www.douyin.com" + request.path,
                    headers: ""
                )
            }
        )
        let page = try JSONDecoder().decode(DouyinSearchPage.self, from: data)

        XCTAssertEqual(page.items.first?.id, "7000000000000000002")
        XCTAssertEqual(page.cursor, "20|search-fixture")
        XCTAssertTrue(page.hasMore)
    }

    func testCookieStoreCapturesAnonymousIdentity() throws {
        let response = try XCTUnwrap(HTTPURLResponse(
            url: URL(string: "https://www.douyin.com/")!,
            statusCode: 200,
            httpVersion: "HTTP/2",
            headerFields: [
                "Set-Cookie": "__ac_nonce=abc123; Path=/; Secure",
                "X-Ms-Token": "token-from-header"
            ]
        ))
        let store = DouyinCookieStore()

        store.merge(response)

        XCTAssertEqual(store.value("__ac_nonce"), "abc123")
        XCTAssertEqual(store.value("msToken"), "token-from-header")
        XCTAssertTrue(store.header.contains("__ac_nonce=abc123"))
    }

    func testAnonymousFingerprintUsesExpectedShape() {
        let fingerprint = DouyinRandom.verifyFingerprint()

        XCTAssertNotNil(
            fingerprint.range(
                of: #"^verify_[A-Za-z0-9]{8}_[A-Za-z0-9]{8}_[A-Za-z0-9]{4}_[A-Za-z0-9]{4}_[A-Za-z0-9]{11}$"#,
                options: .regularExpression
            )
        )
    }

    func testLiveRecommendationFeedWhenEnabled() async throws {
        guard ProcessInfo.processInfo.environment["DOUTV_LIVE_TEST"] == "1" else {
            throw XCTSkip("Set DOUTV_LIVE_TEST=1 to run the live Douyin integration test")
        }
        let client = DouyinClient()

        let page = try await client.fetchFeed()

        XCTAssertEqual(page.status, 200)
        XCTAssertFalse(page.items.isEmpty)
        XCTAssertNotNil(page.items.first?.playbackURL)
        XCTAssertFalse(page.items.first?.id.isEmpty ?? true)
        if client.isLoggedIn, let first = page.items.first {
            let comments = try await client.fetchComments(first)
            XCTAssertEqual(comments.status, 200)
            XCTAssertGreaterThanOrEqual(comments.total, comments.items.count)
        }

        if let mediaURL = page.items.first?.playbackURL {
            var request = URLRequest(url: mediaURL)
            request.setValue(
                "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36",
                forHTTPHeaderField: "User-Agent"
            )
            request.setValue("https://www.douyin.com/", forHTTPHeaderField: "Referer")
            request.setValue("bytes=0-2047", forHTTPHeaderField: "Range")
            let (mediaData, response) = try await URLSession.shared.data(for: request)
            let status = (response as? HTTPURLResponse)?.statusCode ?? -1
            XCTAssertTrue(status == 200 || status == 206, "Unexpected media status \(status)")
            XCTAssertFalse(mediaData.isEmpty)
        }
    }

    func testLiveLoginQRCodeWhenEnabled() async throws {
        guard ProcessInfo.processInfo.environment["DOUTV_LIVE_TEST"] == "1" else {
            throw XCTSkip("Set DOUTV_LIVE_TEST=1 to run the live Douyin integration test")
        }
        let client = DouyinClient()
        let login = DouyinLoginCoordinator(client: client)

        await login.start()

        XCTAssertEqual(login.phase, .waiting)
        XCTAssertNotNil(login.qrImageData)
        XCTAssertGreaterThan(login.qrImageData?.count ?? 0, 100)
        login.cancel()
    }

    func testLiveRoomsWhenEnabled() async throws {
        guard ProcessInfo.processInfo.environment["DOUTV_LIVE_TEST"] == "1" else {
            throw XCTSkip("Set DOUTV_LIVE_TEST=1 to run the live Douyin integration test")
        }
        let client = DouyinClient()

        let page = try await client.fetchLive()

        XCTAssertEqual(page.status, 200)
        XCTAssertFalse(page.items.isEmpty)
        XCTAssertNotNil(page.items.first?.bestHLS)
    }

}
