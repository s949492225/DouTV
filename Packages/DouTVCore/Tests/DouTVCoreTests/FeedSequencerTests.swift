import XCTest
@testable import DouTVCore

final class FeedSequencerTests: XCTestCase {
    func testFiltersUnplayableAndDuplicateItems() {
        let playable = item("a")
        let unplayable = FeedItem(
            id: "b",
            desc: "",
            width: 1,
            height: 1,
            duration: 1,
            author: FeedAuthor(name: "x")
        )
        let sequence = FeedSequencer(items: [playable, unplayable, playable])
        XCTAssertEqual(sequence.items.map(\.id), ["a"])
        XCTAssertEqual(sequence.currentID, "a")
    }

    func testPlayableRequiresHTTPMediaURL() {
        let author = FeedAuthor(name: "author")
        let local = FeedItem(
            id: "local",
            desc: "",
            width: 1,
            height: 1,
            duration: 1,
            play: "file:///tmp/video.mp4",
            author: author
        )
        let remote = FeedItem(
            id: "remote",
            desc: "",
            width: 1,
            height: 1,
            duration: 1,
            play: "https://cdn.example/video.mp4",
            author: author
        )

        XCTAssertFalse(local.isPlayable)
        XCTAssertTrue(remote.isPlayable)
    }

    func testAppendPreservesCurrentAndDeduplicates() {
        var sequence = FeedSequencer(items: [item("a"), item("b")])
        let refreshedB = FeedItem(
            id: "b",
            desc: "fresh-b",
            width: 1_080,
            height: 1_920,
            duration: 20,
            play: "https://example.com/fresh-b.mp4",
            author: FeedAuthor(name: "author")
        )
        XCTAssertEqual(sequence.append([refreshedB, item("c")]), 1)
        XCTAssertEqual(sequence.currentID, "a")
        XCTAssertEqual(sequence.items.map(\.id), ["a", "b", "c"])
        XCTAssertEqual(sequence.items[1].play, refreshedB.play)
    }

    func testMoveStopsAtFeedEdges() {
        var sequence = FeedSequencer(items: [item("a"), item("b")])
        XCTAssertNil(sequence.move(.previous))
        XCTAssertEqual(sequence.move(.next)?.id, "b")
        XCTAssertNil(sequence.move(.next))
        XCTAssertEqual(sequence.currentID, "b")
    }

    func testNeedsMorePrefetchesBeforeTail() {
        var sequence = FeedSequencer(
            items: [item("a"), item("b"), item("c"), item("d"), item("e"), item("f")]
        )
        XCTAssertFalse(sequence.needsMore)
        sequence.move(.next)
        XCTAssertFalse(sequence.needsMore)
        sequence.move(.next)
        XCTAssertTrue(sequence.needsMore)
    }

    func testPlaybackCompletionUsesNinetyFivePercentThreshold() {
        XCTAssertFalse(
            PlaybackCompletionPolicy.didComplete(
                currentTime: 18.9,
                duration: 20
            )
        )
        XCTAssertTrue(
            PlaybackCompletionPolicy.didComplete(
                currentTime: 19,
                duration: 20
            )
        )
        XCTAssertTrue(
            PlaybackCompletionPolicy.didComplete(
                currentTime: 19,
                duration: 0,
                fallbackDuration: 20
            )
        )
        XCTAssertFalse(
            PlaybackCompletionPolicy.didComplete(
                currentTime: 20,
                duration: 0
            )
        )
    }

    func testQualityUsesHighestGearAtOrBelowPreference() {
        let item = FeedItem(
            id: "quality",
            desc: "",
            width: 1_080,
            height: 1_920,
            duration: 20,
            play: "https://example.com/default.mp4",
            author: FeedAuthor(name: "author"),
            gears: [
                FeedVideoGear(
                    resolution: 1_080,
                    url: "https://example.com/1080.mp4"
                ),
                FeedVideoGear(
                    resolution: 720,
                    url: "https://example.com/720.mp4"
                ),
                FeedVideoGear(
                    resolution: 540,
                    url: "https://example.com/540.mp4"
                )
            ]
        )

        XCTAssertEqual(
            item.playbackURL(maxResolution: 720)?.lastPathComponent,
            "720.mp4"
        )
        XCTAssertEqual(
            item.playbackURL(maxResolution: 1_080)?.lastPathComponent,
            "1080.mp4"
        )
        XCTAssertEqual(
            item.playbackURL(maxResolution: 360)?.lastPathComponent,
            "default.mp4"
        )
    }

    func testPlayablePageFillContinuesUntilMediaOrBudget() {
        XCTAssertTrue(
            PlayablePageFillPolicy.shouldContinue(
                pagesFetched: 1,
                freshPlayableCount: 0,
                pageHasMore: true,
                requestedCursor: "0",
                nextCursor: "10"
            )
        )
        XCTAssertFalse(
            PlayablePageFillPolicy.shouldContinue(
                pagesFetched: 2,
                freshPlayableCount: 1,
                pageHasMore: true,
                requestedCursor: "10",
                nextCursor: "20"
            )
        )
        XCTAssertFalse(
            PlayablePageFillPolicy.shouldContinue(
                pagesFetched: 2,
                freshPlayableCount: 0,
                pageHasMore: true,
                requestedCursor: "10",
                nextCursor: "10"
            )
        )
        XCTAssertTrue(
            PlayablePageFillPolicy.reachedBudgetWithoutPlayableContent(
                pagesFetched: PlayablePageFillPolicy.maximumPagesPerFill,
                freshPlayableCount: 0,
                pageHasMore: true,
                requestedCursor: "70",
                nextCursor: "80"
            )
        )
    }

    func testCommentLikeMutationUpdatesCountAndState() {
        let comment = CommentItem(
            id: "c1",
            text: "不错",
            name: "用户",
            digg: 8,
            uid: "u1",
            isDigged: 0
        )

        let liked = comment.updatingLiked(true)
        XCTAssertTrue(liked.likedByViewer)
        XCTAssertEqual(liked.digg, 9)

        let unlikedAgain = liked.updatingLiked(true)
        XCTAssertEqual(unlikedAgain.digg, 9)
        XCTAssertEqual(unlikedAgain.updatingLiked(false).digg, 8)
    }

    private func item(_ id: String) -> FeedItem {
        FeedItem(
            id: id,
            desc: id,
            width: 1_080,
            height: 1_920,
            duration: 20,
            play: "https://example.com/\(id).mp4",
            author: FeedAuthor(name: "author")
        )
    }
}
