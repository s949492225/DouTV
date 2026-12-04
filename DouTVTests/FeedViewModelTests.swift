import DouTVCore
import XCTest
@testable import DouTV

final class FeedViewModelTests: XCTestCase {
    @MainActor
    func testFixtureProvidesPlayableDefaultFeed() async {
        let model = FeedViewModel(usesFixture: true)
        await model.start()

        XCTAssertEqual(model.sequence.items.count, TVDemoData.items.count)
        XCTAssertEqual(model.current?.id, TVDemoData.items.first?.id)
        XCTAssertTrue(model.controlsVisible)
        XCTAssertNil(model.errorMessage)
        XCTAssertFalse(model.isLoggedIn)
    }

    @MainActor
    func testLikeIsOptimisticInFixtureMode() async {
        let model = FeedViewModel(usesFixture: true)
        await model.start()
        let id = try! XCTUnwrap(model.current?.id)

        model.toggleLike()

        XCTAssertTrue(model.liked.contains(id))
    }

    @MainActor
    func testNonRecommendationChannelExplainsTVLimitation() async {
        let model = FeedViewModel(usesFixture: true)
        await model.start()

        model.selectChannel(.following)

        XCTAssertEqual(model.selectedChannel, .following)
        XCTAssertNotNil(model.channelMessage)
    }

    @MainActor
    func testSelectingAnotherItemLoadsIt() async {
        let model = FeedViewModel(usesFixture: true)
        await model.start()
        let target = try! XCTUnwrap(model.sequence.items.dropFirst().first?.id)

        model.select(id: target)

        XCTAssertEqual(model.current?.id, target)
    }

    @MainActor
    func testFixtureSearchKeepsInputFlowAvailable() async {
        let model = FeedViewModel(usesFixture: true)
        await model.start()

        await model.search("城市")

        XCTAssertEqual(model.searchKeyword, "城市")
        XCTAssertFalse(model.searchResults.isEmpty)
        XCTAssertEqual(model.searchHistory.first, "城市")
        XCTAssertNil(model.searchError)
    }

    @MainActor
    func testSearchResultSurvivesReturnToRecommendationSidebar() async {
        let model = FeedViewModel(usesFixture: true)
        await model.start()
        await model.search("城市")
        let result = try! XCTUnwrap(model.searchResults.first)

        model.playSearchResult(result)
        model.selectChannel(.recommended)

        XCTAssertEqual(model.current?.id, result.id)
    }

    @MainActor
    func testFixtureLoginProducesScannableQRCodeState() async {
        let model = FeedViewModel(usesFixture: true)
        await model.start()

        await model.login.start()

        XCTAssertEqual(model.login.phase, .waiting)
        XCTAssertNotNil(model.login.qrImageData)
        model.login.cancel()
    }

    @MainActor
    func testLiveBrowserLoadsRoomsWithoutAutoplayingAChannel() async {
        let model = FeedViewModel(usesFixture: true)
        await model.start()

        await model.loadLiveRooms()

        XCTAssertEqual(model.liveRooms.count, 2)
        XCTAssertNil(model.currentLiveRoom)
        XCTAssertNil(model.currentLiveIndex)
    }

    @MainActor
    func testSelectingLiveSidebarDoesNotEnterAPlayer() async {
        let model = FeedViewModel(usesFixture: true)
        await model.start()

        model.selectChannel(.live)

        XCTAssertEqual(model.selectedChannel, .live)
        XCTAssertTrue(model.liveRooms.isEmpty)
        XCTAssertNil(model.currentLiveRoom)
    }

    @MainActor
    func testFixtureLiveChatHasMessagesAvailableToTheSidePanel() async {
        let model = FeedViewModel(usesFixture: true)
        await model.loadLiveRooms()
        let room = try! XCTUnwrap(model.liveRooms.first)

        model.playLive(room)
        model.prepareLiveChat(for: room)

        XCTAssertEqual(model.currentLiveRoom?.id, room.id)
        XCTAssertFalse(model.liveChatMessages.isEmpty)
        XCTAssertNil(model.liveChatError)
    }

    func testQueryEncodingMatchesDouyinSignerContract() {
        let query = DouyinQueryBuilder.query([
            ("browser_language", "zh-CN"),
            ("screen_width", "1920"),
            ("empty", "")
        ])

        XCTAssertEqual(
            query,
            "browser_language=zh-CN&screen_width=1920&empty="
        )
        XCTAssertEqual(DouyinQueryBuilder.enc("a b+c/d"), "a%20b%2Bc%2Fd")
    }

    func testSM3MatchesPublishedVector() {
        let digest = DYSm3.hash(Array("abc".utf8))
            .map { String(format: "%02x", $0) }
            .joined()

        XCTAssertEqual(
            digest,
            "66c7f0f462eeedd9d1f2d46bdc10e4e24167c4875cf2f7a2297da02b8f4ba8e0"
        )
    }

    @MainActor
    func testJavaScriptCoreBridgeRunsBundledFeedMapping() async throws {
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

    @MainActor
    func testJavaScriptCoreBridgeReturnsScriptErrors() async {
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
}
