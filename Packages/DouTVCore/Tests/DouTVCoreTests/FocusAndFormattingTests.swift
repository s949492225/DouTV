import XCTest
@testable import DouTVCore

final class FocusAndFormattingTests: XCTestCase {
    func testDemoFixtureUsesNetworkCoverAndAvatarArtwork() throws {
        for item in TVDemoData.items {
            let coverURL = try XCTUnwrap(item.coverURL)
            let avatarURL = try XCTUnwrap(
                item.author.avatar.flatMap(URL.init(string:))
            )

            XCTAssertEqual(coverURL.scheme, "https")
            XCTAssertEqual(avatarURL.scheme, "https")
            XCTAssertFalse(coverURL.isFileURL)
            XCTAssertFalse(avatarURL.isFileURL)
        }
    }

    func testProgressAndActionRailFormAClosedFocusLoop() {
        let router = FocusRouter()
        XCTAssertEqual(
            router.move(from: .progress, direction: .up),
            .author
        )
        XCTAssertEqual(
            router.move(from: .progress, direction: .down),
            .more
        )
        XCTAssertEqual(
            router.move(from: .author, direction: .down),
            .like
        )
        XCTAssertEqual(
            router.move(from: .collect, direction: .down),
            .comments
        )
        XCTAssertEqual(
            router.move(from: .like, direction: .left),
            .progress
        )
        XCTAssertNil(router.move(from: .playback, direction: .left))
        XCTAssertNil(router.move(from: .playback, direction: .right))
        XCTAssertEqual(
            router.move(from: .author, direction: .up),
            .progress
        )
        XCTAssertNil(router.move(from: .author, direction: .right))
        XCTAssertEqual(
            router.move(from: .comments, direction: .down),
            .more
        )
        XCTAssertEqual(
            router.move(from: .more, direction: .up),
            .comments
        )
        XCTAssertEqual(
            router.move(from: .more, direction: .down),
            .progress
        )
        XCTAssertNil(router.move(from: .comments, direction: .right))
    }

    func testVideoDirectionsPageVerticallyAndSeekHorizontally() {
        XCTAssertEqual(ShortsRemoteRouter.command(for: .up), .previousShort)
        XCTAssertEqual(ShortsRemoteRouter.command(for: .down), .nextShort)
        XCTAssertEqual(ShortsRemoteRouter.command(for: .left), .seekBackward(seconds: 10))
        XCTAssertEqual(ShortsRemoteRouter.command(for: .right), .seekForward(seconds: 10))
    }

    func testShortVideoPlayPauseDistinguishesSingleAndDoublePress() {
        var router = ShortsPlayPauseRouter()

        XCTAssertEqual(
            router.action(forPressAt: 10),
            .togglePlayback
        )
        XCTAssertEqual(
            router.action(forPressAt: 10.25),
            .refreshRecommendations
        )
        XCTAssertEqual(
            router.action(forPressAt: 11),
            .togglePlayback
        )
        XCTAssertEqual(
            router.action(
                forPressAt: 11 + ShortsPlayPauseRouter.doublePressInterval + 0.01
            ),
            .togglePlayback
        )
    }

    func testLivePlayerUsesUpForFooterAndHorizontalDirectionsForSeeking() {
        XCTAssertEqual(LivePlayerRemoteRouter.command(for: .up), .openContentFooter)
        XCTAssertEqual(LivePlayerRemoteRouter.command(for: .left), .seekBackward(seconds: 10))
        XCTAssertEqual(LivePlayerRemoteRouter.command(for: .right), .seekForward(seconds: 10))
        XCTAssertEqual(LivePlayerRemoteRouter.command(for: .select), .revealControls)
        XCTAssertEqual(LivePlayerRemoteRouter.command(for: .playPause), .togglePlayback)
        XCTAssertNil(LivePlayerRemoteRouter.command(for: .down))
    }

    func testLiveFooterMovesWithoutSwitchingUntilSelect() {
        XCTAssertEqual(LiveFooterRemoteRouter.command(for: .left), .moveFocus)
        XCTAssertEqual(LiveFooterRemoteRouter.command(for: .right), .moveFocus)
        XCTAssertEqual(LiveFooterRemoteRouter.command(for: .select), .switchChannel)
        XCTAssertEqual(LiveFooterRemoteRouter.command(for: .down), .closeFooter)
        XCTAssertEqual(LiveFooterRemoteRouter.command(for: .menu), .closeFooter)
    }

    func testChannelNavigationStopsAtEdges() {
        let router = FocusRouter()
        XCTAssertNil(router.move(from: .channel(.following), direction: .left))
        XCTAssertEqual(
            router.move(from: .channel(.following), direction: .right),
            .channel(.recommended)
        )
        XCTAssertEqual(router.move(from: .channel(.live), direction: .right), .search)
    }

    func testTopUtilityActionsRemainReachable() {
        let router = FocusRouter()
        XCTAssertEqual(router.move(from: .search, direction: .right), .refresh)
        XCTAssertEqual(router.move(from: .refresh, direction: .right), .account)
        XCTAssertEqual(router.move(from: .account, direction: .left), .refresh)
        XCTAssertEqual(router.move(from: .search, direction: .down), .playback)
    }

    func testCompactCountsAndDurations() {
        XCTAssertEqual(FeedFormatting.compactCount(9_999), "9999")
        XCTAssertEqual(FeedFormatting.compactCount(12_800), "1.3万")
        XCTAssertEqual(FeedFormatting.compactCount(120_000_000), "1.2亿")
        XCTAssertEqual(FeedFormatting.duration(72), "1:12")
        XCTAssertEqual(FeedFormatting.duration(3_661), "1:01:01")
    }

    func testAuthorFeedSnapshotProducesProfileFallback() {
        let author = FeedAuthor(
            name: "fallback-author",
            avatar: "https://cdn.example/avatar.jpg",
            secUid: "fallback-sec",
            uid: "42",
            signature: "公开主页简介",
            followers: 18_600,
            following: 128,
            likes: 1_280_000,
            works: 46,
            ip: "上海"
        )

        XCTAssertTrue(author.hasExtendedProfile)
        let profile = author.profile(followStatus: 1)
        XCTAssertEqual(profile.name, "fallback-author")
        XCTAssertEqual(profile.signature, "公开主页简介")
        XCTAssertEqual(profile.followers, 18_600)
        XCTAssertEqual(profile.following, 128)
        XCTAssertEqual(profile.likes, 1_280_000)
        XCTAssertEqual(profile.works, 46)
        XCTAssertEqual(profile.ip, "上海")
        XCTAssertTrue(profile.isFollowing)
    }
}
