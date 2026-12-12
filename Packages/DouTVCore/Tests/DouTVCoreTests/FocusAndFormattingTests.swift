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

    func testPlaybackSourcesPreferQualityThenFallBackToDefault() {
        let item = FeedItem(
            id: "fallback",
            desc: "Fallback",
            width: 1_920,
            height: 1_080,
            duration: 30,
            play: "https://cdn.example/default.m3u8",
            author: FeedAuthor(name: "Author"),
            gears: [
                FeedVideoGear(
                    resolution: 720,
                    url: "https://cdn.example/720.m3u8"
                ),
                FeedVideoGear(
                    resolution: 1_080,
                    url: "https://cdn.example/1080.m3u8"
                ),
                FeedVideoGear(
                    resolution: 1_080,
                    url: "https://cdn.example/default.m3u8"
                )
            ]
        )

        XCTAssertEqual(
            item.playbackURLs(maxResolution: 1_080).map(
                \.absoluteString
            ),
            [
                "https://cdn.example/1080.m3u8",
                "https://cdn.example/720.m3u8",
                "https://cdn.example/default.m3u8"
            ]
        )
        XCTAssertEqual(
            item.playbackURL(maxResolution: 1_080)?.absoluteString,
            "https://cdn.example/1080.m3u8"
        )
        XCTAssertEqual(
            item.playbackURLs(maxResolution: nil).map(
                \.absoluteString
            ),
            [
                "https://cdn.example/default.m3u8",
                "https://cdn.example/1080.m3u8",
                "https://cdn.example/720.m3u8"
            ]
        )
    }

    func testProgressAndActionRailFormAClosedFocusLoop() {
        let router = FocusRouter()
        XCTAssertEqual(
            router.move(from: .progress, direction: .up),
            .progress
        )
        XCTAssertEqual(
            router.move(from: .more, direction: .up),
            .comments
        )
        XCTAssertEqual(
            router.move(from: .comments, direction: .up),
            .collect
        )
        XCTAssertEqual(
            router.move(from: .collect, direction: .up),
            .like
        )
        XCTAssertEqual(
            router.move(from: .like, direction: .up),
            .author
        )
        XCTAssertEqual(
            router.move(from: .progress, direction: .down),
            .progress
        )
        XCTAssertEqual(
            router.move(from: .author, direction: .down),
            .like
        )
        XCTAssertEqual(
            router.move(from: .like, direction: .down),
            .collect
        )
        XCTAssertEqual(
            router.move(from: .collect, direction: .down),
            .comments
        )
        XCTAssertEqual(
            router.move(from: .comments, direction: .down),
            .more
        )
        XCTAssertNil(router.move(from: .more, direction: .down))
        XCTAssertEqual(
            router.move(from: .like, direction: .left),
            .playback
        )
        XCTAssertNil(router.move(from: .playback, direction: .left))
        XCTAssertEqual(
            router.move(from: .playback, direction: .right),
            .author
        )
        XCTAssertEqual(
            router.move(from: .author, direction: .up),
            .author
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
        XCTAssertNil(router.move(from: .more, direction: .down))
        XCTAssertNil(
            router.move(
                from: .more,
                direction: .down,
                progressVisible: false
            )
        )
        XCTAssertNil(router.move(from: .comments, direction: .right))
    }

    func testVideoDirectionsPageVerticallyAndMoveFocusHorizontally() {
        XCTAssertEqual(ShortsRemoteRouter.command(for: .up), .nextShort)
        XCTAssertEqual(ShortsRemoteRouter.command(for: .down), .previousShort)
        XCTAssertEqual(ShortsRemoteRouter.command(for: .left), .openAuthor)
        XCTAssertEqual(ShortsRemoteRouter.command(for: .right), .focusTrailing)
    }

    func testVideoLeftHasNoLeadingFocusTarget() {
        let router = FocusRouter()
        XCTAssertNil(router.move(from: .playback, direction: .left))
        XCTAssertEqual(
            router.move(from: .playback, direction: .right),
            .author
        )
    }

    func testVideoHorizontalFocusRestoresLastActionWithAuthorDefault() {
        XCTAssertEqual(
            ShortsVideoFocusRouter.destination(
                for: .left,
                scope: .standard,
                lastActionRailTarget: nil
            ),
            .openAuthor
        )
        XCTAssertEqual(
            ShortsVideoFocusRouter.destination(
                for: .right,
                scope: .standard,
                lastActionRailTarget: nil
            ),
            .focus(.author)
        )
        XCTAssertEqual(
            ShortsVideoFocusRouter.destination(
                for: .right,
                scope: .standard,
                lastActionRailTarget: .comments
            ),
            .focus(.comments)
        )
        XCTAssertEqual(
            ShortsVideoFocusRouter.destination(
                for: .left,
                scope: .authorOnly,
                lastActionRailTarget: .collect
            ),
            .openAuthor
        )
        XCTAssertEqual(
            ShortsVideoFocusRouter.destination(
                for: .right,
                scope: .authorOnly,
                lastActionRailTarget: .progress
            ),
            .focus(.author)
        )
        XCTAssertNil(
            ShortsVideoFocusRouter.destination(
                for: .up,
                scope: .standard,
                lastActionRailTarget: .author
            )
        )
        XCTAssertNil(
            ShortsVideoFocusRouter.destination(
                for: .down,
                scope: .authorOnly,
                lastActionRailTarget: .author
            )
        )
    }

    func testAuthorSwipeRequiresHorizontalLeftMotionAndCommitsOnce() {
        XCTAssertEqual(
            TVAuthorSwipePolicy.update(
                isTracking: false,
                translationX: -8,
                translationY: 1
            ),
            .ignore
        )
        XCTAssertEqual(
            TVAuthorSwipePolicy.update(
                isTracking: false,
                translationX: -24,
                translationY: 60
            ),
            .ignore
        )
        XCTAssertEqual(
            TVAuthorSwipePolicy.update(
                isTracking: false,
                translationX: -24,
                translationY: 2
            ),
            .preview(progress: 24.0 / 140.0)
        )
        XCTAssertEqual(
            TVAuthorSwipePolicy.end(
                translationX: -150,
                translationY: 8,
                velocityX: -420,
                velocityY: 20
            ),
            .commit
        )
        XCTAssertEqual(
            TVAuthorSwipePolicy.end(
                translationX: -90,
                translationY: 4,
                velocityX: -700,
                velocityY: 20
            ),
            .commit
        )
        XCTAssertEqual(
            TVAuthorSwipePolicy.end(
                translationX: -90,
                translationY: 4,
                velocityX: -300,
                velocityY: 20
            ),
            .cancel
        )
        XCTAssertEqual(
            TVAuthorSwipePolicy.end(
                translationX: -90,
                translationY: 120,
                velocityX: -900,
                velocityY: 20
            ),
            .cancel
        )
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

    func testLivePlayerUsesUpForFooterWithoutSeeking() {
        XCTAssertEqual(LivePlayerRemoteRouter.command(for: .up), .openContentFooter)
        XCTAssertEqual(LivePlayerRemoteRouter.command(for: .select), .revealControls)
        XCTAssertEqual(LivePlayerRemoteRouter.command(for: .playPause), .togglePlayback)
        XCTAssertNil(LivePlayerRemoteRouter.command(for: .left))
        XCTAssertNil(LivePlayerRemoteRouter.command(for: .right))
        XCTAssertNil(LivePlayerRemoteRouter.command(for: .down))
    }

    func testLiveControlRailMovesThroughQualityToChat() {
        let controls: [LivePlaybackControl] = [
            .followHost,
            .quality,
            .chat,
            .browse
        ]

        XCTAssertEqual(
            LivePlaybackControlFocusRouter.move(
                from: .followHost,
                direction: .down,
                available: controls
            ),
            .quality
        )
        XCTAssertEqual(
            LivePlaybackControlFocusRouter.move(
                from: .quality,
                direction: .down,
                available: controls
            ),
            .chat
        )
        XCTAssertEqual(
            LivePlaybackControlFocusRouter.move(
                from: .chat,
                direction: .down,
                available: controls
            ),
            .browse
        )
        XCTAssertEqual(
            LivePlaybackControlFocusRouter.move(
                from: .browse,
                direction: .down,
                available: controls
            ),
            .browse
        )
        XCTAssertEqual(
            LivePlaybackControlFocusRouter.move(
                from: .quality,
                direction: .left,
                available: controls
            ),
            .quality
        )
        XCTAssertEqual(
            LivePlaybackControlFocusRouter.move(
                from: .followHost,
                direction: .up,
                available: controls
            ),
            .followHost
        )
        XCTAssertEqual(
            LivePlaybackControlFocusRouter.move(
                from: .chat,
                direction: .right,
                available: controls
            ),
            .chat
        )
        XCTAssertNil(
            LivePlaybackControlFocusRouter.move(
                from: .quality,
                direction: .down,
                available: []
            )
        )
    }

    func testLiveLoadingIsInitialOnly() {
        XCTAssertTrue(
            LivePlaybackPresentation.showsLoading(
                isBuffering: true,
                hasReadyMedia: false
            )
        )
        XCTAssertFalse(
            LivePlaybackPresentation.showsLoading(
                isBuffering: true,
                hasReadyMedia: true
            )
        )
        XCTAssertFalse(
            LivePlaybackPresentation.showsLoading(
                isBuffering: false,
                hasReadyMedia: false
            )
        )
    }

    func testLiveBrowserFocusPrefersAndRetainsCurrentRoomAcrossContainers() {
        let followed = ["room-1", "room-2"]
        let live = (1...20).map { "room-\($0)" }

        XCTAssertEqual(
            LiveBrowserFocusResolver.preferred(
                currentRoomID: "room-18",
                followedRoomIDs: followed,
                liveRoomIDs: live
            ),
            .grid("room-18")
        )
        XCTAssertEqual(
            LiveBrowserFocusResolver.resolved(
                retaining: .grid("room-18"),
                currentRoomID: "room-1",
                followedRoomIDs: followed,
                liveRoomIDs: live
            ),
            .grid("room-18")
        )
        XCTAssertEqual(
            LiveBrowserFocusResolver.resolved(
                retaining: .followed("room-2"),
                currentRoomID: "room-18",
                followedRoomIDs: ["room-1"],
                liveRoomIDs: live
            ),
            .featured("room-2")
        )
        XCTAssertEqual(
            LiveBrowserFocusResolver.resolved(
                retaining: .grid("removed-room"),
                currentRoomID: "room-20",
                followedRoomIDs: followed,
                liveRoomIDs: live
            ),
            .grid("room-20")
        )
        XCTAssertEqual(
            LiveBrowserFocusResolver.preferred(
                currentRoomID: nil,
                followedRoomIDs: [],
                liveRoomIDs: []
            ),
            .refresh
        )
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
            douyinID: "fallback_author",
            signature: "公开主页简介",
            cover: "https://cdn.example/profile-cover.jpg",
            followers: 18_600,
            following: 128,
            likes: 1_280_000,
            works: 46,
            ip: "上海"
        )

        XCTAssertTrue(author.hasExtendedProfile)
        let profile = author.profile(followStatus: 1)
        XCTAssertEqual(profile.name, "fallback-author")
        XCTAssertEqual(profile.douyinID, "fallback_author")
        XCTAssertEqual(profile.cover, "https://cdn.example/profile-cover.jpg")
        XCTAssertEqual(profile.signature, "公开主页简介")
        XCTAssertEqual(profile.followers, 18_600)
        XCTAssertEqual(profile.following, 128)
        XCTAssertEqual(profile.likes, 1_280_000)
        XCTAssertEqual(profile.works, 46)
        XCTAssertEqual(profile.ip, "上海")
        XCTAssertTrue(profile.isFollowing)
    }

    func testAuthorProfileDecodesDouyinIDAndCover() throws {
        let data = Data(
            #"""
            {
              "name": "city-author",
              "avatar": "https://cdn.example/avatar.jpg",
              "douyinID": "city_author",
              "cover": "https://cdn.example/cover.jpg"
            }
            """#.utf8
        )
        let author = try JSONDecoder().decode(FeedAuthor.self, from: data)
        XCTAssertEqual(author.douyinID, "city_author")
        XCTAssertEqual(author.cover, "https://cdn.example/cover.jpg")
        XCTAssertEqual(author.profile().douyinID, "city_author")
    }
}
