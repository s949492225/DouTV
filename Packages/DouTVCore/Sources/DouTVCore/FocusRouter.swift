import Foundation

public enum FeedChannel: Int, CaseIterable, Codable, Sendable {
    case following
    case recommended
    case live

    public var title: String {
        switch self {
        case .following: return "关注"
        case .recommended: return "推荐"
        case .live: return "直播"
        }
    }
}

public enum TVFocusTarget: Equatable, Hashable, Sendable {
    case channel(FeedChannel)
    case refresh
    case search
    case account
    case playback
    case like
    case comments
    case collect
    case more
}

public enum TVMoveDirection: Equatable, Sendable {
    case up
    case down
    case left
    case right
}

public struct FocusRouter: Sendable {
    public init() {}

    public func move(from target: TVFocusTarget, direction: TVMoveDirection) -> TVFocusTarget? {
        switch (target, direction) {
        case (.channel(let channel), .left):
            guard let previous = FeedChannel(rawValue: channel.rawValue - 1) else { return nil }
            return .channel(previous)
        case (.channel(let channel), .right):
            if let next = FeedChannel(rawValue: channel.rawValue + 1) {
                return .channel(next)
            }
            return .refresh
        case (.channel, .down):
            return .playback
        case (.refresh, .left):
            return .channel(.live)
        case (.refresh, .right):
            return .search
        case (.refresh, .down):
            return .playback
        case (.search, .left):
            return .refresh
        case (.search, .right):
            return .account
        case (.search, .down):
            return .playback
        case (.account, .left):
            return .search
        case (.account, .down):
            return .playback

        case (.playback, .up):
            return .channel(.recommended)
        case (.playback, .down):
            return .like

        case (.like, .up):
            return .playback
        case (.like, .down):
            return .comments
        case (.like, .left):
            return .playback

        case (.comments, .up):
            return .like
        case (.comments, .down):
            return .collect
        case (.comments, .left):
            return .playback

        case (.collect, .up):
            return .comments
        case (.collect, .down):
            return .more
        case (.collect, .left):
            return .playback

        case (.more, .up):
            return .collect
        case (.more, .left):
            return .playback

        default:
            return nil
        }
    }
}
