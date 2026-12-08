import DouTVCore
import XCTest

final class RelationModelsTests: XCTestCase {
    func testPagesAdvanceAndDuplicateUsersAreFiltered() {
        let first = FeedRelationPage(
            status: 200,
            items: [
                user("1", "a"),
                user("2", "b")
            ],
            cursor: FeedRelationCursor(offset: 2, maxTime: 90),
            hasMore: true,
            total: 4
        )
        let second = FeedRelationPage(
            status: 200,
            items: [
                user("2", "b"),
                user("3", "c")
            ],
            cursor: FeedRelationCursor(offset: 4, maxTime: 80),
            hasMore: true,
            total: 4
        )

        var pager = FeedRelationsPager()
        XCTAssertEqual(pager.accept(first).count, 2)
        XCTAssertEqual(pager.accept(second).map(\.id), ["3"])
        XCTAssertEqual(pager.items.map(\.id), ["1", "2", "3"])
        XCTAssertEqual(pager.total, 4)
        XCTAssertEqual(pager.cursor, FeedRelationCursor(offset: 4, maxTime: 80))
        XCTAssertTrue(pager.hasMore)
    }

    func testEmptyOrStalledPageStopsPagination() {
        var pager = FeedRelationsPager()
        let first = FeedRelationPage(
            status: 200,
            items: [user("1", "a")],
            cursor: FeedRelationCursor(offset: 1, maxTime: 0),
            hasMore: true
        )
        pager.accept(first)

        let stalled = FeedRelationPage(
            status: 200,
            items: [user("2", "b")],
            cursor: FeedRelationCursor(offset: 1, maxTime: 0),
            hasMore: true
        )
        pager.accept(stalled)

        XCTAssertEqual(pager.items.map(\.id), ["1", "2"])
        XCTAssertFalse(pager.hasMore)
    }

    func testRemovingFollowerUpdatesItemsAndTotal() {
        var pager = FeedRelationsPager()
        pager.accept(
            FeedRelationPage(
                status: 200,
                items: [user("1", "a"), user("2", "b")],
                cursor: FeedRelationCursor(offset: 2),
                hasMore: false,
                total: 2
            )
        )

        pager.remove(id: "1")

        XCTAssertEqual(pager.items.map(\.id), ["2"])
        XCTAssertEqual(pager.total, 1)
    }

    private func user(_ uid: String, _ secUid: String) -> FeedRelationUser {
        FeedRelationUser(
            uid: uid,
            secUid: secUid,
            name: "用户 \(uid)",
            avatar: "https://cdn.example/\(uid).jpg",
            signature: "简介 \(uid)"
        )
    }
}
