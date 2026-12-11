import XCTest
@testable import DouTVCore

final class AuthorPlaybackLaunchTests: XCTestCase {
    func testRelationLaunchPreservesIdentityPagingAndFocusedUser() throws {
        let author = FeedAuthor(
            name: "关系作者",
            avatar: "https://cdn.example/avatar.jpg",
            secUid: "",
            uid: "uid-42"
        )
        let source = FeedItem(
            id: "relation-auid-42",
            desc: "",
            width: 0,
            height: 0,
            duration: 0,
            author: author
        )
        var pager = FeedRelationsPager()
        pager.accept(
            FeedRelationPage(
                status: 200,
                items: [
                    FeedRelationUser(
                        uid: "uid-42",
                        secUid: "",
                        name: "关系作者"
                    ),
                    FeedRelationUser(
                        uid: "uid-43",
                        secUid: "sec-43",
                        name: "另一位作者"
                    )
                ],
                cursor: FeedRelationCursor(
                    offset: 2,
                    maxTime: 9,
                    minTime: 1
                ),
                hasMore: true,
                total: 12
            )
        )
        let returnState = FeedRelationListReturnState(
            kind: .followers,
            pager: pager,
            focusedUserID: "uid-42"
        )

        let launch = AuthorPlaybackLaunchContext(
            author: author,
            sourceItem: source,
            relationKind: .followers,
            relationUserID: "uid-42",
            relationReturnState: returnState
        )

        XCTAssertEqual(launch.authorIdentifier, "uid-42")
        XCTAssertEqual(launch.relationKind, .followers)
        XCTAssertEqual(launch.relationUserID, "uid-42")
        XCTAssertTrue(launch.opensAuthorPanel)
        XCTAssertEqual(launch.relationReturnState.pager.items.count, 2)
        XCTAssertEqual(launch.relationReturnState.pager.cursor.offset, 2)
        XCTAssertTrue(launch.relationReturnState.pager.hasMore)
        XCTAssertEqual(
            launch.relationReturnState.focusedUserID,
            "uid-42"
        )
    }

    func testAuthorMatchingPrefersSecUidThenUidThenName() {
        let bySec = FeedAuthor(
            name: "one",
            secUid: "sec-1",
            uid: "uid-1"
        )
        let byUid = FeedAuthor(name: "two", uid: "uid-2")
        let byName = FeedAuthor(name: "three")

        XCTAssertTrue(
            bySec.matchesAuthor(
                of: Self.item(
                    author: FeedAuthor(name: "renamed", secUid: "sec-1")
                )
            )
        )
        XCTAssertTrue(
            byUid.matchesAuthor(
                of: Self.item(author: FeedAuthor(name: "renamed", uid: "uid-2"))
            )
        )
        XCTAssertTrue(
            byName.matchesAuthor(
                of: Self.item(author: FeedAuthor(name: "three"))
            )
        )
        XCTAssertFalse(
            bySec.matchesAuthor(
                of: Self.item(author: FeedAuthor(name: "one", uid: "uid-1"))
            )
        )
    }

    private static func item(author: FeedAuthor) -> FeedItem {
        FeedItem(
            id: "work",
            desc: "work",
            width: 1080,
            height: 1920,
            duration: 12,
            play: "https://cdn.example/work.mp4",
            author: author
        )
    }
}
