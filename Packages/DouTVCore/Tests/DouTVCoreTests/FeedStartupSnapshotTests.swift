import XCTest
@testable import DouTVCore

final class FeedStartupSnapshotTests: XCTestCase {
    func testFreshSnapshotRestoresCurrentItem() throws {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let first = item("a")
        let second = item("b")
        let snapshot = FeedStartupSnapshot(
            items: [first, second],
            currentID: second.id,
            cachedAt: now.addingTimeInterval(-30)
        )

        XCTAssertTrue(snapshot.isUsable(now: now, maximumAge: 600))
        XCTAssertEqual(snapshot.sequence?.currentID, second.id)
    }

    func testExpiredOrVersionedSnapshotIsRejected() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let expired = FeedStartupSnapshot(
            items: [item("a")],
            currentID: "a",
            cachedAt: now.addingTimeInterval(-601)
        )
        let oldVersion = FeedStartupSnapshot(
            version: 0,
            items: [item("a")],
            currentID: "a",
            cachedAt: now
        )

        XCTAssertFalse(expired.isUsable(now: now, maximumAge: 600))
        XCTAssertFalse(oldVersion.isUsable(now: now, maximumAge: 600))
    }

    func testSnapshotRejectsMissingCurrentItem() {
        let snapshot = FeedStartupSnapshot(
            items: [item("a")],
            currentID: "missing",
            cachedAt: Date()
        )

        XCTAssertFalse(snapshot.isUsable(maximumAge: 600))
        XCTAssertNil(snapshot.sequence)
    }

    func testSnapshotNeverRestoresCurrentOrWatchedItemsAsUnseen() {
        let current = item("current")
        let watched = item("watched")
        let fresh = item("fresh")
        let snapshot = FeedStartupSnapshot(
            items: [current, watched, fresh],
            currentID: current.id,
            watchedIDs: [watched.id],
            cachedAt: Date()
        )

        XCTAssertEqual(
            snapshot.unseenItems(seenIDs: []).map(\.id),
            [fresh.id]
        )
        XCTAssertEqual(
            snapshot.unseenItems(seenIDs: [fresh.id]).map(\.id),
            []
        )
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
