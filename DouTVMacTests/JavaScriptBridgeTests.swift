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

    func testAuthorPostsScriptMapsWorksAndCursor() async throws {
        let engine = DouyinJavaScriptEngine()
        let fixture = #"""
        {
          "status_code": 0,
          "has_more": true,
          "max_cursor": 12345,
          "aweme_list": [{
            "aweme_id": "7123456789012345679",
            "desc": "作者作品",
            "video": {
              "width": 1080,
              "height": 1920,
              "duration": 12000,
              "play_addr": {"url_list": ["https://cdn.example/author.mp4"]},
              "cover": {"url_list": ["https://cdn.example/author-cover.jpg"]}
            },
            "author": {
              "nickname": "author-fixture",
              "sec_uid": "sec-author",
              "avatar_thumb": {"url_list": ["https://cdn.example/author-avatar.jpg"]}
            },
            "statistics": {"digg_count": 12}
          }]
        }
        """#

        let data = try await engine.run(
            prelude: DouyinScripts.prelude,
            body: DouyinScripts.authorPosts,
            arguments: ["secUid": "sec-author", "cursor": "0"],
            requestHandler: { request in
                XCTAssertEqual(request.method, "GET")
                XCTAssertTrue(request.path.hasPrefix("/aweme/v1/web/aweme/post/?"))
                XCTAssertTrue(request.path.contains("sec_user_id=sec-author"))
                XCTAssertTrue(request.path.contains("version_code=290100"))
                XCTAssertTrue(request.path.contains("from_user_page=1"))
                XCTAssertTrue(request.path.contains("whale_cut_token="))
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
        XCTAssertEqual(page.cursor, "12345")
        XCTAssertTrue(page.hasMore)
        XCTAssertEqual(page.items.first?.id, "7123456789012345679")
        XCTAssertEqual(page.items.first?.author.secUid, "sec-author")
    }

    func testAuthorPostsScriptTreatsEmptyResponseAsBlocked() async throws {
        let engine = DouyinJavaScriptEngine()
        let data = try await engine.run(
            prelude: DouyinScripts.prelude,
            body: DouyinScripts.authorPosts,
            arguments: ["secUid": "sec-author", "cursor": "0"],
            requestHandler: { request in
                DouyinJSResponse(
                    status: 200,
                    body: "",
                    url: "https://www.douyin.com" + request.path,
                    headers: ""
                )
            }
        )
        let page = try JSONDecoder().decode(FeedPage.self, from: data)

        XCTAssertEqual(page.status, 403)
        XCTAssertTrue(page.items.isEmpty)
    }

    func testAuthorProfileMapsBannerBioAndMetrics() async throws {
        let engine = DouyinJavaScriptEngine()
        let fixture = #"""
        {
          "status_code": 0,
          "user": {
            "nickname": "资料作者",
            "signature": "记录海岸、城市和日常光影。",
            "sec_uid": "sec-profile",
            "uid": 123456789,
            "avatar_larger": {"url_list": ["https://cdn.example/avatar-large.jpg"]},
            "cover_url": [{"url_list": ["https://cdn.example/author-banner.jpg"]}],
            "follower_count": 246800,
            "following_count": 55,
            "total_favorited": 2162000,
            "aweme_count": 46,
            "ip_location": "IP 属地：上海",
            "follow_status": 1,
            "is_block": false
          }
        }
        """#

        let data = try await engine.run(
            prelude: DouyinScripts.prelude,
            body: DouyinScripts.authorProfile,
            arguments: ["secUid": "sec-profile"],
            requestHandler: { request in
                XCTAssertEqual(request.method, "GET")
                XCTAssertTrue(
                    request.path.hasPrefix("/aweme/v1/web/user/profile/other/?")
                )
                XCTAssertTrue(request.path.contains("sec_user_id=sec-profile"))
                return DouyinJSResponse(
                    status: 200,
                    body: fixture,
                    url: "https://www.douyin.com" + request.path,
                    headers: ""
                )
            }
        )
        let object = try XCTUnwrap(
            JSONSerialization.jsonObject(with: data) as? [String: Any]
        )
        let userData = try JSONSerialization.data(
            withJSONObject: try XCTUnwrap(object["user"])
        )
        let profile = try JSONDecoder().decode(FeedUserProfile.self, from: userData)

        XCTAssertEqual(profile.name, "资料作者")
        XCTAssertEqual(profile.signature, "记录海岸、城市和日常光影。")
        XCTAssertEqual(profile.cover, "https://cdn.example/author-banner.jpg")
        XCTAssertEqual(profile.followers, 246_800)
        XCTAssertEqual(profile.following, 55)
        XCTAssertEqual(profile.likes, 2_162_000)
        XCTAssertEqual(profile.works, 46)
        XCTAssertTrue(profile.isFollowing)
    }

    func testLegacyAuthorProfileMapsBioCountersAndAvatar() throws {
        let data = Data(
            #"""
            {
              "status_code": 0,
              "user_info": {
                "nickname": "legacy-author",
                "signature": "记录公开主页里的日常。",
                "sec_uid": "legacy-sec",
                "avatar_medium": {
                  "url_list": ["https://cdn.example/legacy-avatar.jpg"]
                },
                "following_count": 96,
                "mplatform_followers_count": 186000,
                "total_favorited": "1280000",
                "aweme_count": 42,
                "follow_status": 1
              }
            }
            """#.utf8
        )

        let profile = try DouyinClient.parseLegacyAuthorProfile(
            data,
            fallbackSecUid: "fallback-sec"
        )

        XCTAssertEqual(profile.name, "legacy-author")
        XCTAssertEqual(profile.signature, "记录公开主页里的日常。")
        XCTAssertEqual(profile.avatar, "https://cdn.example/legacy-avatar.jpg")
        XCTAssertEqual(profile.following, 96)
        XCTAssertEqual(profile.followers, 186_000)
        XCTAssertEqual(profile.likes, 1_280_000)
        XCTAssertEqual(profile.works, 42)
        XCTAssertTrue(profile.isFollowing)
    }

    func testCommentScriptMapsNestedReplyTarget() async throws {
        let engine = DouyinJavaScriptEngine()
        let fixture = #"""
        {
          "status_code": 0,
          "comments": [{
            "cid": "7300000000000000001",
            "text": "回复内容",
            "create_time": 1765000000,
            "reply_comment_total": 0,
            "reply_to_username": "原评论作者",
            "user": {
              "nickname": "回复者",
              "avatar_thumb": {"url_list": ["https://cdn.example/replier.jpg"]}
            }
          }],
          "cursor": 1,
          "has_more": false,
          "total": 1
        }
        """#

        let data = try await engine.run(
            prelude: DouyinScripts.prelude,
            body: DouyinScripts.comments,
            arguments: ["id": "7300000000000000000", "cursor": "0"],
            requestHandler: { request in
                XCTAssertTrue(request.path.hasPrefix("/aweme/v1/web/comment/list/?"))
                return DouyinJSResponse(
                    status: 200,
                    body: fixture,
                    url: "https://www.douyin.com" + request.path,
                    headers: ""
                )
            }
        )
        let page = try JSONDecoder().decode(CommentPage.self, from: data)

        XCTAssertEqual(page.items.first?.name, "回复者")
        XCTAssertEqual(page.items.first?.replyToName, "原评论作者")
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

    func testLiveAuthorProfileFallsBackToFeedDetailsWhenEnabled() async throws {
        guard ProcessInfo.processInfo.environment["DOUTV_LIVE_TEST"] == "1" else {
            throw XCTSkip("Set DOUTV_LIVE_TEST=1 to run the live Douyin integration test")
        }
        let client = DouyinClient()
        let page = try await client.fetchFeed()

        var enrichedProfile: FeedUserProfile?
        for item in page.items.prefix(8) {
            guard
                let secUid = item.author.secUid,
                let profile = try? await client.fetchAuthorProfile(secUid: secUid)
            else {
                continue
            }
            if profile.avatar?.isEmpty == false, !profile.signature.isEmpty {
                enrichedProfile = profile
                break
            }
        }

        let profile = try XCTUnwrap(
            enrichedProfile,
            "Expected live feed author data to provide profile fallback details"
        )
        XCTAssertFalse(profile.name.isEmpty)
        XCTAssertFalse(profile.secUid.isEmpty)
        XCTAssertTrue(profile.followers > 0 || profile.following > 0)
        XCTAssertTrue(profile.likes > 0 || profile.works > 0)
    }

    func testLiveAuthorWorksWithSecSDKWhenEnabled() async throws {
        guard ProcessInfo.processInfo.environment["DOUTV_LIVE_TEST"] == "1" else {
            throw XCTSkip("Set DOUTV_LIVE_TEST=1 to run the live Douyin integration test")
        }
        let client = DouyinClient()
        guard client.isLoggedIn else {
            throw XCTSkip(
                "Author works require an authenticated Douyin web session"
            )
        }
        let page = try await client.fetchFeed()
        for item in page.items.prefix(6) {
            guard let secUid = item.author.secUid else { continue }
            let first = try await client.fetchAuthorPosts(secUid: secUid)
            guard first.status == 200,
                  !first.items.isEmpty,
                  first.hasMore,
                  let cursor = first.cursor else {
                continue
            }

            try await Task.sleep(for: .seconds(1))
            let second = try await client.fetchAuthorPosts(
                secUid: secUid,
                cursor: cursor
            )
            XCTAssertEqual(second.status, 200)
            XCTAssertFalse(second.items.isEmpty)
            XCTAssertNotEqual(second.cursor, cursor)
            XCTAssertTrue(
                Set(first.items.map(\.id))
                    .isDisjoint(with: Set(second.items.map { $0.id }))
            )
            return
        }
        XCTFail("No authenticated author returned two non-empty work pages")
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
        let room = try XCTUnwrap(page.items.first)

        XCTAssertEqual(page.status, 200)
        XCTAssertFalse(page.items.isEmpty)
        XCTAssertNotNil(room.bestHLS)

        let resolved = await DouyinLiveStreamResolver.shared.resolve(room)
        let upgraded = try XCTUnwrap(
            resolved,
            "The live enter endpoint should provide a current HLS map"
        )
        let manifestURL = try XCTUnwrap(upgraded.bestHLS)
        var request = URLRequest(url: manifestURL)
        for (name, value) in DouyinLivePlaybackHeaders.values(webRID: upgraded.webRID) {
            request.setValue(value, forHTTPHeaderField: name)
        }
        let (data, response) = try await URLSession.shared.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? -1
        let body = String(decoding: data.prefix(64), as: UTF8.self)

        XCTAssertTrue(status == 200 || status == 206, "Unexpected HLS status \(status)")
        XCTAssertTrue(body.contains("#EXTM3U"), "Live HLS manifest was not returned")
    }

}
