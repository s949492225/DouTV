import DouTVCore
import XCTest

final class AuthorWorksPagerTests: XCTestCase {
    func testPagesAdvanceAndDuplicateWorksAreFiltered() {
        let author = FeedAuthor(name: "author")
        let first = work(id: "a", author: author)
        let duplicate = work(id: "b", author: author)
        let next = work(id: "c", author: author)
        var pager = AuthorWorksPager()

        XCTAssertEqual(
            pager.accept(
                FeedPage(
                    status: 200,
                    items: [first, duplicate, first],
                    hasMore: true,
                    cursor: "10"
                )
            ),
            2
        )
        XCTAssertEqual(pager.items.map(\.id), ["a", "b"])
        XCTAssertEqual(pager.cursor, "10")
        XCTAssertTrue(pager.hasMore)

        XCTAssertEqual(
            pager.accept(
                FeedPage(
                    status: 200,
                    items: [duplicate, next],
                    hasMore: true,
                    cursor: "20"
                )
            ),
            1
        )
        XCTAssertEqual(pager.items.map(\.id), ["a", "b", "c"])
        XCTAssertEqual(pager.cursor, "20")
        XCTAssertTrue(pager.hasMore)
    }

    func testRepeatedCursorStopsPagination() {
        var pager = AuthorWorksPager()

        pager.accept(
            FeedPage(
                status: 200,
                items: [work(id: "a")],
                hasMore: true,
                cursor: "1"
            )
        )
        pager.accept(
            FeedPage(
                status: 200,
                items: [work(id: "b")],
                hasMore: true,
                cursor: "1"
            )
        )

        XCTAssertEqual(pager.cursor, "1")
        XCTAssertFalse(pager.hasMore)
    }

    func testCursorProgressSurvivesPageWithoutPlayableWorks() {
        let unavailable = FeedItem(
            id: "gallery",
            desc: "",
            width: 0,
            height: 0,
            duration: 0,
            author: FeedAuthor(name: "author")
        )
        var pager = AuthorWorksPager()

        XCTAssertEqual(
            pager.accept(
                FeedPage(
                    status: 200,
                    items: [unavailable],
                    hasMore: true,
                    cursor: "10"
                )
            ),
            0
        )

        XCTAssertTrue(pager.items.isEmpty)
        XCTAssertEqual(pager.cursor, "10")
        XCTAssertTrue(
            pager.hasMore,
            "A cursor-advancing page with no playable work must allow the next request"
        )
    }

    func testFallbackKeepsOnlyPlayableCurrentWork() {
        let playable = work(id: "playable")
        let unavailable = FeedItem(
            id: "unavailable",
            desc: "",
            width: 0,
            height: 0,
            duration: 0,
            author: FeedAuthor(name: "author")
        )
        var pager = AuthorWorksPager()

        pager.showFallback(playable)
        XCTAssertEqual(pager.items.map(\.id), ["playable"])
        XCTAssertFalse(pager.hasMore)

        pager.showFallback(unavailable)
        XCTAssertTrue(pager.items.isEmpty)
    }

    func testPlayerLoadedItemsMergeWithoutDuplicatesAndKeepPagination() {
        var pager = AuthorWorksPager()
        let first = work(id: "a")
        let second = work(id: "b")

        pager.merge([first], cursor: "10", hasMore: true)
        XCTAssertEqual(
            pager.merge(
                [first, second],
                cursor: "20",
                hasMore: false
            ),
            1
        )
        XCTAssertEqual(pager.items.map(\.id), ["a", "b"])
        XCTAssertEqual(pager.cursor, "20")
        XCTAssertFalse(pager.hasMore)
    }

    private func work(
        id: String,
        author: FeedAuthor = FeedAuthor(name: "author")
    ) -> FeedItem {
        FeedItem(
            id: id,
            desc: id,
            width: 1080,
            height: 1920,
            duration: 15,
            play: "https://cdn.example/\(id).mp4",
            author: author
        )
    }
}
