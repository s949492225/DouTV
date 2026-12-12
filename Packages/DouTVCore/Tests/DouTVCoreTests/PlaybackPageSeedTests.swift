import XCTest
@testable import DouTVCore

final class PlaybackPageSeedTests: XCTestCase {
    func testSeedResolvesCurrentWorkByStableIDAndDropsForeignWorks() {
        let item = TVDemoData.items[0]
        let duplicate = item
        let foreign = TVDemoData.items[1]
        let seed = TVPlaybackPageSeed(
            sourcePageInstanceID: UUID(),
            author: item.author,
            authorName: "Seed Author",
            sourceItem: item,
            works: [item, duplicate, foreign],
            currentWorkID: "missing",
            selectedChannel: .recommended
        )

        XCTAssertEqual(seed.eligibleWorks.map(\.id), [item.id])
        XCTAssertEqual(seed.resolvedCurrentWorkID, item.id)
        XCTAssertEqual(seed.authorName, "Seed Author")
        XCTAssertEqual(seed.initialPlaybackTime, 0)
        XCTAssertTrue(seed.autoplay)
    }

    func testSeedPreservesRequestedWorkAndClampsNegativeTime() {
        let item = TVDemoData.items[1]
        let seed = TVPlaybackPageSeed(
            sourcePageInstanceID: UUID(),
            author: item.author,
            sourceItem: item,
            works: [item],
            currentWorkID: item.id,
            cursor: "next-page",
            hasMore: true,
            selectedChannel: .following,
            initialPlaybackTime: -12,
            autoplay: false
        )

        XCTAssertEqual(seed.resolvedCurrentWorkID, item.id)
        XCTAssertEqual(seed.cursor, "next-page")
        XCTAssertTrue(seed.hasMore)
        XCTAssertEqual(seed.selectedChannel, .following)
        XCTAssertEqual(seed.initialPlaybackTime, 0)
        XCTAssertFalse(seed.autoplay)
    }
}
