import DouTVCore
import XCTest

final class FeedPlaybackCheckpointTests: XCTestCase {
    func testCheckpointRestoresOnlyTheMatchingWorkInItsChannel() {
        var store = FeedPlaybackCheckpointStore()
        store.save(
            channel: .recommended,
            itemID: "recommended-a",
            time: 18.5,
            wasPlaying: true
        )
        store.save(
            channel: .following,
            itemID: "following-a",
            time: 7,
            wasPlaying: false
        )

        XCTAssertEqual(
            store.checkpoint(
                for: .recommended,
                itemID: "recommended-a"
            ),
            FeedPlaybackCheckpoint(
                itemID: "recommended-a",
                time: 18.5,
                wasPlaying: true
            )
        )
        XCTAssertEqual(
            store.checkpoint(
                for: .following,
                itemID: "following-a"
            )?.wasPlaying,
            false
        )
        XCTAssertNil(
            store.checkpoint(
                for: .recommended,
                itemID: "following-a"
            )
        )
        XCTAssertNil(
            store.checkpoint(
                for: .live,
                itemID: "recommended-a"
            )
        )
    }

    func testLatestCheckpointReplacesThePreviousPosition() {
        var store = FeedPlaybackCheckpointStore()
        store.save(
            channel: .recommended,
            itemID: "a",
            time: 2,
            wasPlaying: true
        )
        store.save(
            channel: .recommended,
            itemID: "a",
            time: 12,
            wasPlaying: false
        )

        XCTAssertEqual(
            store.checkpoint(for: .recommended, itemID: "a"),
            FeedPlaybackCheckpoint(
                itemID: "a",
                time: 12,
                wasPlaying: false
            )
        )
    }

    func testInvalidTimesAreSanitized() {
        XCTAssertEqual(
            FeedPlaybackCheckpoint(
                itemID: "negative",
                time: -4,
                wasPlaying: true
            ).time,
            0
        )
        XCTAssertEqual(
            FeedPlaybackCheckpoint(
                itemID: "nan",
                time: .nan,
                wasPlaying: false
            ).time,
            0
        )
    }
}
