import Foundation

public enum PlayerCommand: Equatable, Sendable {
    case togglePlayback
    case refreshFeed
    case seekBackward(seconds: Double)
    case seekForward(seconds: Double)
    case revealControls
    case hideControls
    case next
    case previous
    case openComments
    case dismiss
}

public struct PlayerState: Equatable, Sendable {
    public private(set) var isPlaying = false
    public private(set) var controlsVisible = true
    public private(set) var playlistVisible = false

    public init() {}

    public mutating func playingDidChange(
        _ isPlaying: Bool,
        revealingControls: Bool = true
    ) {
        self.isPlaying = isPlaying
        if revealingControls {
            controlsVisible = true
        }
    }

    public mutating func apply(_ command: PlayerCommand) {
        switch command {
        case .togglePlayback:
            isPlaying.toggle()
            controlsVisible = true
        case .refreshFeed:
            controlsVisible = true
        case .seekBackward, .seekForward:
            controlsVisible = true
        case .revealControls:
            controlsVisible = true
        case .hideControls:
            if isPlaying { controlsVisible = false }
        case .next, .previous:
            break
        case .openComments:
            controlsVisible = true
        case .dismiss:
            if playlistVisible {
                playlistVisible = false
            } else if controlsVisible {
                controlsVisible = false
            }
        }
    }

    public mutating func togglePlaylist() {
        playlistVisible.toggle()
        controlsVisible = true
    }

    public mutating func closePlaylist() {
        playlistVisible = false
    }

    public mutating func dismissControls() {
        controlsVisible = false
    }
}

public struct RemoteCommandMap: Sendable {
    public init() {}

    public func command(for input: TVInput) -> PlayerCommand {
        switch input {
        case .select:
            return .revealControls
        case .playPause:
            return .refreshFeed
        case .up:
            return .previous
        case .down:
            return .next
        case .left:
            return .seekBackward(seconds: ShortsRemoteRouter.seekInterval)
        case .right:
            return .seekForward(seconds: ShortsRemoteRouter.seekInterval)
        case .swipeUp:
            return .revealControls
        case .menu:
            return .dismiss
        }
    }
}

public enum TVInput: Equatable, Sendable {
    case select
    case playPause
    case left
    case right
    case up
    case down
    case swipeUp
    case menu
}

public enum ShortCompletionAction: Equatable, Sendable {
    case replayCurrent
    case advanceToNext
}

public enum ShortCompletionPolicy {
    public static func action(autoAdvanceEnabled: Bool) -> ShortCompletionAction {
        autoAdvanceEnabled ? .advanceToNext : .replayCurrent
    }
}

public struct HoldSeekSpeed: Equatable, Sendable {
    public private(set) var value: Float

    public init(start: Float = 2) {
        value = start
    }

    public mutating func advance() {
        value = value >= 4 ? 2 : value + 1
    }
}
