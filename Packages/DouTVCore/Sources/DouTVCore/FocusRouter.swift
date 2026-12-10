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
    case navigationMenu
    case progress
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
        move(
            from: target,
            direction: direction,
            progressVisible: true
        )
    }

    public func move(
        from target: TVFocusTarget,
        direction: TVMoveDirection,
        progressVisible: Bool
    ) -> TVFocusTarget? {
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
            return .navigationMenu
        case (.playback, .right):
            return .author
        case (.navigationMenu, .left), (.navigationMenu, .up):
            return .navigationMenu
        case (.navigationMenu, .right), (.navigationMenu, .down):
            return .playback

        case (.progress, .up):
            return .more
        case (.progress, .down):
            return nil
        case (.progress, .left), (.progress, .right):
            return .progress

        case (.author, .down):
            return .like
        case (.author, .left):
            return .playback
        case (.author, .up):
            return .author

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
        case (.comments, .down):
            return .more
        case (.comments, .left):
            return .playback

        case (.more, .up):
            return .comments
        case (.more, .left):
            return .playback
        case (.more, .down):
            return progressVisible ? .progress : nil

        default:
            return nil
        }
    }
}

public enum ShortsFeedCommand: Equatable, Sendable {
    case previousShort
    case nextShort
    case focusLeading
    case focusTrailing
}

public enum ShortsRemoteRouter {
    public static let seekInterval: Double = 15

    public static func command(for direction: TVMoveDirection) -> ShortsFeedCommand? {
        switch direction {
        case .up: return .previousShort
        case .down: return .nextShort
        case .left: return .focusLeading
        case .right: return .focusTrailing
        }
    }
}

public enum ShortsPlaybackScope: Equatable, Sendable {
    case standard
    case authorOnly
}

public enum ShortsVideoFocusRouter {
    public static func destination(
        for direction: TVMoveDirection,
        scope: ShortsPlaybackScope,
        lastActionRailTarget: TVFocusTarget?
    ) -> TVFocusTarget? {
        let actionTarget = actionRailTarget(lastActionRailTarget)
        switch direction {
        case .up, .down:
            return nil
        case .left:
            return scope == .standard ? .navigationMenu : actionTarget
        case .right:
            return actionTarget
        }
    }

    public static func actionRailTarget(
        _ target: TVFocusTarget?
    ) -> TVFocusTarget {
        switch target {
        case .like, .collect, .comments, .more:
            return target ?? .author
        default:
            return .author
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
    case togglePlayback
    case dismiss
}

public enum LivePlayerRemoteRouter {
    public static func command(for input: TVInput) -> LivePlayerCommand? {
        switch input {
        case .up:
            return .openContentFooter
        case .select:
            return .revealControls
        case .playPause:
            return .togglePlayback
        case .menu:
            return .dismiss
        case .left, .right, .down, .swipeUp:
            return nil
        }
    }
}

public enum LivePlaybackControl: Hashable, Sendable {
    case playPause
    case followHost
    case chat
    case browse
}

public enum LivePlaybackControlFocusRouter {
    public static func move(
        from current: LivePlaybackControl,
        direction: TVMoveDirection,
        available: [LivePlaybackControl]
    ) -> LivePlaybackControl? {
        let controls = available.reduce(into: [LivePlaybackControl]()) {
            if !$0.contains($1) {
                $0.append($1)
            }
        }
        guard controls.contains(current) else {
            return controls.first
        }

        let rail = controls.filter { $0 != .playPause }
        switch (current, direction) {
        case (.playPause, .left):
            return nil
        case (.playPause, .right), (.playPause, .up):
            return rail.first
        case (.playPause, .down):
            return rail.last
        case (_, .left):
            return .playPause
        case (_, .right):
            return nil
        case (_, .up):
            guard let index = rail.firstIndex(of: current), index > 0 else {
                return .playPause
            }
            return rail[index - 1]
        case (_, .down):
            guard let index = rail.firstIndex(of: current) else {
                return controls.first
            }
            return index + 1 < rail.count
                ? rail[index + 1]
                : .playPause
        }
    }
}

public enum LivePlaybackPresentation {
    public static func showsLoading(
        isBuffering: Bool,
        hasReadyMedia: Bool
    ) -> Bool {
        isBuffering && !hasReadyMedia
    }
}

public enum LiveBrowserFocusTarget: Hashable, Sendable {
    case refresh
    case followed(String)
    case featured(String)
    case grid(String)
    case retry

    public var roomID: String? {
        switch self {
        case .followed(let id), .featured(let id), .grid(let id):
            return id
        case .refresh, .retry:
            return nil
        }
    }

    public var scrollAnchor: String? {
        switch self {
        case .followed(let id):
            return "live-browser-followed-\(id)"
        case .featured(let id):
            return "live-browser-featured-\(id)"
        case .grid(let id):
            return "live-browser-grid-\(id)"
        case .refresh, .retry:
            return nil
        }
    }
}

public enum LiveBrowserFocusResolver {
    public static let featuredLimit = 8

    public static func preferred(
        currentRoomID: String?,
        followedRoomIDs: [String],
        liveRoomIDs: [String]
    ) -> LiveBrowserFocusTarget {
        if let currentRoomID {
            if followedRoomIDs.contains(currentRoomID) {
                return .followed(currentRoomID)
            }
            if let index = liveRoomIDs.firstIndex(of: currentRoomID) {
                return index < min(featuredLimit, liveRoomIDs.count)
                    ? .featured(currentRoomID)
                    : .grid(currentRoomID)
            }
        }
        if let id = followedRoomIDs.first {
            return .followed(id)
        }
        if let id = liveRoomIDs.first {
            return .featured(id)
        }
        return .refresh
    }

    public static func resolved(
        retaining target: LiveBrowserFocusTarget?,
        currentRoomID: String?,
        followedRoomIDs: [String],
        liveRoomIDs: [String]
    ) -> LiveBrowserFocusTarget {
        if let target,
           isAvailable(
               target,
               followedRoomIDs: followedRoomIDs,
               liveRoomIDs: liveRoomIDs
           ) {
            return target
        }
        if let roomID = target?.roomID,
           followedRoomIDs.contains(roomID) || liveRoomIDs.contains(roomID) {
            let relocated = preferred(
                currentRoomID: roomID,
                followedRoomIDs: followedRoomIDs,
                liveRoomIDs: liveRoomIDs
            )
            if relocated != .refresh {
                return relocated
            }
        }
        return preferred(
            currentRoomID: currentRoomID,
            followedRoomIDs: followedRoomIDs,
            liveRoomIDs: liveRoomIDs
        )
    }

    public static func isAvailable(
        _ target: LiveBrowserFocusTarget,
        followedRoomIDs: [String],
        liveRoomIDs: [String]
    ) -> Bool {
        switch target {
        case .refresh, .retry:
            return true
        case .followed(let id):
            return followedRoomIDs.contains(id)
        case .featured(let id):
            return liveRoomIDs.prefix(featuredLimit).contains(id)
        case .grid(let id):
            return liveRoomIDs.contains(id)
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
