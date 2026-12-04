import XCTest
@testable import DouTVCore

final class FocusAndFormattingTests: XCTestCase {
    func testFocusMovesBetweenChannelAndActionRail() {
        let router = FocusRouter()
        XCTAssertEqual(
            router.move(from: .channel(.recommended), direction: .down),
            .playback
        )
        XCTAssertEqual(
            router.move(from: .playback, direction: .right),
            .like
        )
        XCTAssertEqual(
            router.move(from: .comments, direction: .down),
            .collect
        )
        XCTAssertEqual(
            router.move(from: .like, direction: .left),
            .playback
        )
    }

    func testVerticalDirectionsAlwaysMapToShortFeedPaging() {
        XCTAssertEqual(ShortsRemoteRouter.command(for: .up), .previousShort)
        XCTAssertEqual(ShortsRemoteRouter.command(for: .down), .nextShort)
        XCTAssertEqual(ShortsRemoteRouter.command(for: .left), .focusChannels)
        XCTAssertEqual(ShortsRemoteRouter.command(for: .right), .focusActions)
    }

    func testChannelNavigationStopsAtEdges() {
        let router = FocusRouter()
        XCTAssertNil(router.move(from: .channel(.following), direction: .left))
        XCTAssertEqual(
            router.move(from: .channel(.following), direction: .right),
            .channel(.recommended)
        )
        XCTAssertEqual(router.move(from: .channel(.live), direction: .right), .refresh)
    }

    func testTopUtilityActionsRemainReachable() {
        let router = FocusRouter()
        XCTAssertEqual(router.move(from: .refresh, direction: .right), .search)
        XCTAssertEqual(router.move(from: .search, direction: .right), .account)
        XCTAssertEqual(router.move(from: .account, direction: .left), .search)
        XCTAssertEqual(router.move(from: .search, direction: .down), .playback)
    }

    func testCompactCountsAndDurations() {
        XCTAssertEqual(FeedFormatting.compactCount(9_999), "9999")
        XCTAssertEqual(FeedFormatting.compactCount(12_800), "1.3万")
        XCTAssertEqual(FeedFormatting.compactCount(120_000_000), "1.2亿")
        XCTAssertEqual(FeedFormatting.duration(72), "1:12")
        XCTAssertEqual(FeedFormatting.duration(3_661), "1:01:01")
    }
}
