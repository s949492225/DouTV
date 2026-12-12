import Foundation
import XCTest
@testable import DouTVCore

@MainActor
final class RecommendationSeenHistoryTests: XCTestCase {
    func testSeenHistoryIsAccountScopedDeduplicatedAndPersistent() throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: directory) }

        let history = RecommendationSeenHistory(directory: directory)
        history.activate(scope: "guest")
        history.mark("a")
        history.mark("b")
        history.mark("a")

        XCTAssertEqual(history.count, 2)
        XCTAssertTrue(history.contains("a"))
        XCTAssertTrue(history.contains("b"))
        history.flush()

        let reloaded = RecommendationSeenHistory(directory: directory)
        reloaded.activate(scope: "guest")
        XCTAssertTrue(reloaded.contains("a"))
        XCTAssertTrue(reloaded.contains("b"))

        reloaded.activate(scope: "account-1")
        XCTAssertFalse(reloaded.contains("a"))
        reloaded.mark("c")
        reloaded.flush()

        let accountReloaded = RecommendationSeenHistory(directory: directory)
        accountReloaded.activate(scope: "account-1")
        XCTAssertTrue(accountReloaded.contains("c"))
        XCTAssertFalse(accountReloaded.contains("a"))
    }

    func testSeenHistoryCapsOldestEntries() {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: directory) }

        let history = RecommendationSeenHistory(
            directory: directory,
            capacity: 3
        )
        history.activate(scope: "guest")
        history.mark("a")
        history.mark("b")
        history.mark("c")
        history.mark("d")

        XCTAssertEqual(history.count, 3)
        XCTAssertFalse(history.contains("a"))
        XCTAssertTrue(history.contains("b"))
        XCTAssertTrue(history.contains("c"))
        XCTAssertTrue(history.contains("d"))
    }

    func testSeenHistorySurvivesRelaunchBeforeCompaction() throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: directory) }

        let history = RecommendationSeenHistory(directory: directory)
        history.activate(scope: "guest")
        history.mark("watched-before-suspend")

        // Do not call flush(): tvOS can terminate before the delayed compaction.
        let reloaded = RecommendationSeenHistory(directory: directory)
        reloaded.activate(scope: "guest")

        XCTAssertTrue(reloaded.contains("watched-before-suspend"))
    }

    func testSeenHistoryClearRemovesPendingWrites() throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: directory) }

        let history = RecommendationSeenHistory(directory: directory)
        history.activate(scope: "guest")
        history.mark("temporary")
        history.clear()

        let reloaded = RecommendationSeenHistory(directory: directory)
        reloaded.activate(scope: "guest")

        XCTAssertFalse(reloaded.contains("temporary"))
        XCTAssertEqual(reloaded.count, 0)
    }

    func testSeenHistoryMigratesLegacyScopeOnce() throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: directory) }

        let history = RecommendationSeenHistory(directory: directory)
        history.activate(scope: "legacy-session")
        history.mark("a")
        history.mark("b")

        history.activate(
            scope: "stable-account",
            migratingScopes: ["legacy-session"]
        )
        XCTAssertTrue(history.contains("a"))
        XCTAssertTrue(history.contains("b"))
        history.flush()

        history.clear()
        history.activate(
            scope: "legacy-session",
            migratingScopes: ["stable-account"]
        )
        history.activate(
            scope: "stable-account",
            migratingScopes: ["legacy-session"]
        )
        XCTAssertEqual(
            history.count,
            0,
            "An existing destination file must not be repopulated after clear"
        )

        let reloaded = RecommendationSeenHistory(directory: directory)
        reloaded.activate(scope: "stable-account")
        XCTAssertEqual(reloaded.count, 0)
    }

    func testRecommendationEligibilityRemovesSeenAndCurrentIDs() {
        let candidates = [
            item("seen"),
            item("current"),
            item("fresh"),
            item("fresh"),
            item("")
        ]

        let eligible = RecommendationFeedPolicy.eligible(
            candidates,
            excluding: ["seen", "current"]
        )

        XCTAssertEqual(eligible.map(\.id), ["fresh"])
    }

    func testRecommendationFetchStopsAtFreshTargetOrFreshnessBudget() {
        XCTAssertTrue(
            RecommendationFeedPolicy.shouldContinueFetching(
                pagesFetched: 1,
                collectedCount: 2,
                targetCount: 6,
                pageItemCount: 12,
                pageHasMore: true,
                consecutivePagesWithoutFreshItems: 0
            )
        )
        XCTAssertFalse(
            RecommendationFeedPolicy.shouldContinueFetching(
                pagesFetched: 2,
                collectedCount: 6,
                targetCount: 6,
                pageItemCount: 12,
                pageHasMore: true,
                consecutivePagesWithoutFreshItems: 0
            )
        )
        XCTAssertFalse(
            RecommendationFeedPolicy.shouldContinueFetching(
                pagesFetched: 4,
                collectedCount: 1,
                targetCount: 6,
                pageItemCount: 12,
                pageHasMore: true,
                consecutivePagesWithoutFreshItems: 3
            )
        )
        XCTAssertTrue(
            RecommendationFeedPolicy.shouldContinueFetching(
                pagesFetched: 1,
                collectedCount: 1,
                targetCount: 6,
                pageItemCount: 12,
                pageHasMore: false,
                consecutivePagesWithoutFreshItems: 0
            )
        )
    }

    func testRecommendationFetchContinuesNonemptyRefreshIndexPages() {
        XCTAssertTrue(
            RecommendationFeedPolicy.shouldContinueFetching(
                pagesFetched: 1,
                collectedCount: 2,
                targetCount: RecommendationFeedPolicy.targetQueueAhead,
                pageItemCount: 10,
                pageHasMore: false,
                consecutivePagesWithoutFreshItems: 0
            )
        )
        XCTAssertFalse(
            RecommendationFeedPolicy.shouldContinueFetching(
                pagesFetched: 1,
                collectedCount: 2,
                targetCount: RecommendationFeedPolicy.targetQueueAhead,
                pageItemCount: 0,
                pageHasMore: true,
                consecutivePagesWithoutFreshItems: 0
            )
        )
    }

    func testFollowingPagingRequiresContentAndCursorProgress() {
        XCTAssertTrue(
            FollowingFeedPolicy.requiresSessionValidation(cursor: "0")
        )
        XCTAssertFalse(
            FollowingFeedPolicy.requiresSessionValidation(cursor: "20")
        )
        XCTAssertTrue(
            FollowingFeedPolicy.hasMore(
                requestedCursor: "0",
                nextCursor: "20",
                pageItemCount: 20,
                serverHasMore: true
            )
        )
        XCTAssertFalse(
            FollowingFeedPolicy.hasMore(
                requestedCursor: "20",
                nextCursor: "20",
                pageItemCount: 20,
                serverHasMore: true
            )
        )
        XCTAssertFalse(
            FollowingFeedPolicy.hasMore(
                requestedCursor: "0",
                nextCursor: "20",
                pageItemCount: 0,
                serverHasMore: true
            )
        )
    }

    func testDanmakuDensityMatchesReplicaLimits() {
        XCTAssertEqual(FeedDanmakuDensity.light.maxLanes, 2)
        XCTAssertEqual(FeedDanmakuDensity.light.maxPerSecond, 3)
        XCTAssertEqual(FeedDanmakuDensity.standard.maxLanes, 4)
        XCTAssertEqual(FeedDanmakuDensity.standard.maxPerSecond, 6)
        XCTAssertEqual(FeedDanmakuDensity.high.maxLanes, 5)
        XCTAssertEqual(FeedDanmakuDensity.high.maxPerSecond, 12)
    }

    private func item(_ id: String) -> FeedItem {
        FeedItem(
            id: id,
            desc: id,
            width: 1_080,
            height: 1_920,
            duration: 20,
            play: id.isEmpty ? nil : "https://example.com/\(id).mp4",
            author: FeedAuthor(name: "author")
        )
    }
}
