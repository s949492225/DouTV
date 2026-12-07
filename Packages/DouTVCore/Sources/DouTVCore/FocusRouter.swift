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
    case author
    case like
    case collect
    case comments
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
            return .search
        case (.channel, .down):
            return .playback
        case (.search, .left):
            return .channel(.live)
        case (.search, .right):
            return .refresh
        case (.search, .down):
            return .playback
        case (.refresh, .left):
            return .search
        case (.refresh, .right):
            return .account
        case (.refresh, .down):
            return .playback
        case (.account, .left):
            return .refresh
        case (.account, .down):
            return .playback

        case (.playback, .left):
            return .channel(.recommended)
        case (.playback, .right):
            return .author

        case (.author, .down):
            return .like
        case (.author, .left):
            return .playback

        case (.like, .up):
            return .author
        case (.like, .down):
            return .collect
        case (.like, .left):
            return .playback

        case (.collect, .up):
            return .like
        case (.collect, .down):
            return .comments
        case (.collect, .left):
            return .playback

        case (.comments, .up):
            return .collect
        case (.comments, .left):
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

public enum ShortsFeedCommand: Equatable, Sendable {
    case previousShort
    case nextShort
    case seekBackward(seconds: Double)
    case seekForward(seconds: Double)
}

public enum ShortsRemoteRouter {
    public static let seekInterval: Double = 10

    public static func command(for direction: TVMoveDirection) -> ShortsFeedCommand? {
        switch direction {
        case .up: return .previousShort
        case .down: return .nextShort
        case .left: return .seekBackward(seconds: seekInterval)
        case .right: return .seekForward(seconds: seekInterval)
        }
    }
}

public enum LivePlayerFocus {
    case player
    case footer
    case chat
    case controls
}

public enum LivePlayerCommand: Equatable, Sendable {
    case openContentFooter
    case revealControls
    case seekBackward(seconds: Double)
    case seekForward(seconds: Double)
    case togglePlayback
    case dismiss
}

public enum LivePlayerRemoteRouter {
    public static let seekInterval: Double = 10

    public static func command(for input: TVInput) -> LivePlayerCommand? {
        switch input {
        case .up:
            return .openContentFooter
        case .select:
            return .revealControls
        case .left:
            return .seekBackward(seconds: seekInterval)
        case .right:
            return .seekForward(seconds: seekInterval)
        case .playPause:
            return .togglePlayback
        case .menu:
            return .dismiss
        case .down, .swipeUp:
            return nil
        }
    }
}

public enum LiveFooterCommand: Equatable, Sendable {
    case moveFocus
    case switchChannel
    case closeFooter
}

public enum LiveFooterRemoteRouter {
    public static func command(for input: TVInput) -> LiveFooterCommand? {
        switch input {
        case .left, .right:
            return .moveFocus
        case .select:
            return .switchChannel
        case .down, .menu:
            return .closeFooter
        case .up, .playPause, .swipeUp:
            return nil
        }
    }
}
