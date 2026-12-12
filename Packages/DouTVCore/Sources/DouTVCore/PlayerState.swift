import Foundation

public enum PlayerCommand: Equatable, Sendable {
    case togglePlayback
    case refreshFeed
    case seekBackward(seconds: Double)
    case seekForward(seconds: Double)
    case revealControls
    case revealControlsPausingPlayback
    case hideControls
    case focusTrailing
    case next
    case previous
    case openComments
    case dismiss
}

public struct PlayerState: Equatable, Sendable {
    public private(set) var isPlaying = false
    public private(set) var progressVisible = false
    public private(set) var playlistVisible = false

    /// Legacy alias retained for live playback, where this value represents
    /// the visible control layer rather than a short-video timeline.
    public var controlsVisible: Bool { progressVisible }

    public init() {}

    public mutating func playingDidChange(
        _ isPlaying: Bool,
        revealingControls: Bool = false
    ) {
        self.isPlaying = isPlaying
        if revealingControls {
            progressVisible = true
        }
    }

    public mutating func apply(_ command: PlayerCommand) {
        switch command {
        case .togglePlayback:
            isPlaying.toggle()
        case .refreshFeed, .seekBackward, .seekForward, .focusTrailing:
            break
        case .revealControls:
            progressVisible = true
        case .revealControlsPausingPlayback:
            isPlaying = false
            progressVisible = true
        case .hideControls:
            progressVisible = false
        case .next, .previous:
            break
        case .openComments:
            break
        case .dismiss:
            if playlistVisible {
                playlistVisible = false
            } else {
                progressVisible = false
            }
        }
    }

    public mutating func togglePlaylist() {
        playlistVisible.toggle()
    }

    public mutating func closePlaylist() {
        playlistVisible = false
    }

    public mutating func dismissControls() {
        progressVisible = false
    }
}

public struct RemoteCommandMap: Sendable {
    public init() {}

    public func command(for input: TVInput) -> PlayerCommand? {
        switch input {
        case .select:
            return .revealControlsPausingPlayback
        case .playPause:
            return .refreshFeed
        case .up:
            return .next
        case .down:
            return .previous
        case .left:
            return nil
        case .right:
            return .focusTrailing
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

public enum ShortsVideoPresentation: Equatable, Sendable {
    case fitCompleteFrame
    case fillAuthorBackdrop

    public var preservesCompleteFrame: Bool {
        self == .fitCompleteFrame
    }
}

public enum ShortsVideoPresentationPolicy {
    public static func presentation(
        authorDetailVisible: Bool
    ) -> ShortsVideoPresentation {
        authorDetailVisible ? .fillAuthorBackdrop : .fitCompleteFrame
    }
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

public enum ShortsProgressTiming {
    public static let autoHideSeconds: Double = 5
    public static let hintSeconds: Double = 1.8

    public static func shouldAutoHide(
        isPlaying: Bool,
        isInteracting: Bool,
        hasPresentedOverlay: Bool
    ) -> Bool {
        isPlaying && !isInteracting && !hasPresentedOverlay
    }
}
