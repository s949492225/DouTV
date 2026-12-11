import Foundation

/// Bounds the number of consecutive network pages inspected while looking for
/// fresh playable media. Cursor progress and server termination remain the
/// semantic stop conditions; the budget only prevents an unbounded request
/// loop when many pages contain galleries, unavailable media, or duplicates.
public enum PlayablePageFillPolicy {
    public static let maximumPagesPerFill = 8

    public static func shouldContinue(
        pagesFetched: Int,
        freshPlayableCount: Int,
        pageHasMore: Bool,
        requestedCursor: String,
        nextCursor: String
    ) -> Bool {
        guard pagesFetched < maximumPagesPerFill else {
            return false
        }
        guard freshPlayableCount == 0 else {
            return false
        }
        return pageHasMore && requestedCursor != nextCursor
    }

    public static func reachedBudgetWithoutPlayableContent(
        pagesFetched: Int,
        freshPlayableCount: Int,
        pageHasMore: Bool,
        requestedCursor: String,
        nextCursor: String
    ) -> Bool {
        pagesFetched >= maximumPagesPerFill
            && freshPlayableCount == 0
            && pageHasMore
            && requestedCursor != nextCursor
    }
}
