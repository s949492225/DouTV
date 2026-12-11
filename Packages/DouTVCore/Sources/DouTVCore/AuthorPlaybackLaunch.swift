import Foundation

/// Immutable snapshot of the relation list that launched author playback.
///
/// The list view remains mounted while the full-screen player covers it. This
/// snapshot keeps the routing intent and account-scoped paging state explicit,
/// so returning to the list can be verified without recreating or refetching it.
public struct FeedRelationListReturnState: Equatable, Sendable {
    public let kind: FeedRelationKind
    public let pager: FeedRelationsPager
    public let focusedUserID: String?

    public init(
        kind: FeedRelationKind,
        pager: FeedRelationsPager,
        focusedUserID: String?
    ) {
        self.kind = kind
        self.pager = pager
        self.focusedUserID = focusedUserID
    }
}

/// Context for entering the existing author-only full-screen playback route
/// from a following or followers list.
public struct AuthorPlaybackLaunchContext: Equatable, Sendable {
    public let author: FeedAuthor
    public let sourceItem: FeedItem
    public let relationKind: FeedRelationKind
    public let relationUserID: String
    public let relationReturnState: FeedRelationListReturnState
    public let opensAuthorPanel: Bool

    public init(
        author: FeedAuthor,
        sourceItem: FeedItem,
        relationKind: FeedRelationKind,
        relationUserID: String,
        relationReturnState: FeedRelationListReturnState,
        opensAuthorPanel: Bool = true
    ) {
        self.author = author
        self.sourceItem = sourceItem
        self.relationKind = relationKind
        self.relationUserID = relationUserID
        self.relationReturnState = relationReturnState
        self.opensAuthorPanel = opensAuthorPanel
    }

    public var authorIdentifier: String? {
        let secUid = author.secUid?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if !secUid.isEmpty {
            return secUid
        }
        let uid = author.uid?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return uid.isEmpty ? nil : uid
    }
}

extension FeedAuthor {
    /// Author identity match used before any relationship-originated works are
    /// admitted into the author-scoped playback queue.
    public func matchesAuthor(of item: FeedItem) -> Bool {
        if let secUid, !secUid.isEmpty {
            return item.author.secUid == secUid
        }
        if let uid, !uid.isEmpty {
            return item.author.uid == uid
        }
        return item.author.name == name
    }
}
