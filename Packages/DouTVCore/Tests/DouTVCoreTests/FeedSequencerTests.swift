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
