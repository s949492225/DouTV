import DouTVCore
import XCTest
@testable import DouTV

final class TVPreloadCacheTests: XCTestCase {
    @MainActor
    func testMessageFriendsCacheDoesNotCrossAccountScope() {
        let firstScope = "prewarm-\(UUID().uuidString)"
        let secondScope = "prewarm-\(UUID().uuidString)"
        let friends = [
            FeedRelationUser(
                uid: "friend-1",
                secUid: "sec-friend-1",
                name: "好友",
                avatar: "https://cdn.example/avatar.jpg"
            )
        ]

        TVMessagePrewarm.shared.storeFriends(
            friends,
            scope: firstScope
        )

        XCTAssertEqual(
            TVMessagePrewarm.shared.friends(scope: firstScope),
            friends
        )
        XCTAssertNil(
            TVMessagePrewarm.shared.friends(scope: secondScope)
        )
    }

    @MainActor
    func testNoticePrewarmCacheKeepsCursorAndScope() {
        let scope = "notice-prewarm-\(UUID().uuidString)"
        let cutoff = Date().timeIntervalSince1970
        let item = DouyinNoticeItem(
            id: "notice-\(UUID().uuidString)",
            type: 31,
            name: "好友",
            avatar: nil,
            action: "评论了你",
            detail: "测试",
            cover: nil,
            images: nil,
            awemeID: "7000000000000000001",
            time: cutoff,
            hasRead: false
        )

        TVMessagesMemory.shared.store(
            scope: scope,
            group: .all,
            items: [item],
            maxTime: cutoff,
            hasMore: true
        )

        let cached = TVMessagesMemory.shared.entry(
            scope: scope,
            group: .all
        )
        XCTAssertEqual(cached?.items, [item])
        XCTAssertEqual(cached?.maxTime, cutoff)
        XCTAssertEqual(cached?.hasMore, true)
        XCTAssertNil(
            TVMessagesMemory.shared.entry(
                scope: scope + "-other",
                group: .all
            )
        )
    }
}
