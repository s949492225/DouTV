import Foundation

public enum PlaybackTransportPhase: Equatable, Sendable {
    case hidden
    case focused
    case scrubbing
    case settling
    case seeking
}

public enum PlaybackSeekInput: Equatable, Sendable {
    case directionalTap
    case directionalHold
    case touchPan
    case programmatic
}

public enum PlaybackSeekKind: Equatable, Sendable {
    case preview
    case committed
}

public struct PlaybackSeekRequest: Equatable, Sendable {
    public let targetTime: TimeInterval
    public let tolerance: TimeInterval
    public let kind: PlaybackSeekKind
    public let input: PlaybackSeekInput

    public init(
        targetTime: TimeInterval,
        tolerance: TimeInterval,
        kind: PlaybackSeekKind,
        input: PlaybackSeekInput
    ) {
        self.targetTime = targetTime
        self.tolerance = tolerance
        self.kind = kind
        self.input = input
    }
}

/// Keeps at most one AVPlayer seek in flight. A newer request replaces the
/// pending target instead of building a queue of stale positions.
public struct PlaybackSeekQueue: Equatable, Sendable {
    public private(set) var activeRequest: PlaybackSeekRequest?
    public private(set) var pendingRequest: PlaybackSeekRequest?

    public init() {}

    public var isBusy: Bool {
        activeRequest != nil || pendingRequest != nil
    }

    @discardableResult
    public mutating func submit(
        _ request: PlaybackSeekRequest
    ) -> PlaybackSeekRequest? {
        guard activeRequest != nil else {
            activeRequest = request
            pendingRequest = nil
            return request
        }

        switch (pendingRequest?.kind, request.kind) {
        case (.committed, .preview):
            // A final target cannot be displaced by a late preview update.
            break
        default:
            pendingRequest = request
        }
        return nil
    }

    @discardableResult
    public mutating func finishActive() -> PlaybackSeekRequest? {
        activeRequest = nil
        let next = pendingRequest
        pendingRequest = nil
        activeRequest = next
        return next
    }

    public mutating func cancelPendingPreviews() {
        guard pendingRequest?.kind == .preview else { return }
        pendingRequest = nil
    }

    public mutating func cancelAll() {
        activeRequest = nil
        pendingRequest = nil
    }
}

public enum PlaybackSeekPolicy {
    public static func tapStep(
        duration: TimeInterval,
        isFinite: Bool = true
    ) -> TimeInterval {
        guard isFinite, duration.isFinite, duration > 0 else {
            return 2
        }
        switch duration {
        case ...15:
            return 1
        case ...30:
            return 2
        case ...60:
            return 3
        case ...120:
            return 5
        case ...300:
            return 10
        default:
            return 15
        }
    }

    public static func tolerance(
        for kind: PlaybackSeekKind
    ) -> TimeInterval {
        switch kind {
        case .preview:
            return 0.75
        case .committed:
            return 0.25
        }
    }
}

/// Timeline values owned by the custom transport. Player callbacks may update
/// only the actual-time fields; preview and in-flight targets remain stable
/// until the matching seek completes.
public struct PlaybackTransportState: Equatable, Sendable {
    public private(set) var playerTime: TimeInterval = 0
    public private(set) var previewTime: TimeInterval?
    public private(set) var duration: TimeInterval = 0
    public private(set) var bufferedTime: TimeInterval = 0
    public private(set) var isVisible = false
    public private(set) var isInteractiveScrubActive = false
    public private(set) var isSeekInFlight = false
    public private(set) var isSettling = false

    public init() {}

    public var displayTime: TimeInterval {
        previewTime ?? playerTime
    }

    public var phase: PlaybackTransportPhase {
        guard isVisible else { return .hidden }
        if isSeekInFlight { return .seeking }
        if isInteractiveScrubActive { return .scrubbing }
        if isSettling { return .settling }
        return .focused
    }

    public var freezesPlayerClock: Bool {
        isSeekInFlight || isSettling || isInteractiveScrubActive
    }

    public mutating func show(
        at playerTime: TimeInterval,
        duration: TimeInterval
    ) {
        isVisible = true
        self.playerTime = Self.clampedTime(playerTime, duration: duration)
        self.duration = Self.normalizedDuration(duration)
        previewTime = nil
    }

    public mutating func hide() {
        isVisible = false
        previewTime = nil
    }

    public mutating func reset() {
        self = PlaybackTransportState()
    }

    public mutating func playerTimeDidAdvance(
        _ time: TimeInterval,
        duration: TimeInterval,
        bufferedTime: TimeInterval
    ) {
        self.duration = Self.normalizedDuration(duration)
        self.bufferedTime = Self.clampedTime(
            bufferedTime,
            duration: self.duration
        )
        guard !freezesPlayerClock, time.isFinite else { return }
        playerTime = Self.clampedTime(time, duration: self.duration)
    }

    public mutating func beginInteractiveScrub(
        at time: TimeInterval
    ) {
        isInteractiveScrubActive = true
        previewTime = Self.clampedTime(time, duration: duration)
    }

    public mutating func updateInteractiveScrub(
        to targetTime: TimeInterval
    ) {
        guard isInteractiveScrubActive else { return }
        previewTime = Self.clampedTime(targetTime, duration: duration)
    }

    public mutating func endInteractiveScrub() {
        isInteractiveScrubActive = false
    }

    public mutating func updateSeekTarget(
        to targetTime: TimeInterval
    ) {
        previewTime = Self.clampedTime(targetTime, duration: duration)
    }

    public mutating func beginSeek(
        to targetTime: TimeInterval
    ) {
        isSeekInFlight = true
        isSettling = false
        previewTime = Self.clampedTime(targetTime, duration: duration)
    }

    public mutating func playerSeekCompleted(
        at time: TimeInterval,
        nextTargetTime: TimeInterval?
    ) {
        playerTime = Self.clampedTime(time, duration: duration)
        if let nextTargetTime {
            previewTime = Self.clampedTime(
                nextTargetTime,
                duration: duration
            )
            isSeekInFlight = true
            isSettling = false
        } else {
            previewTime = playerTime
            isSeekInFlight = false
            isSettling = !isInteractiveScrubActive
        }
    }

    public mutating func finishSettling() {
        isSettling = false
        isSeekInFlight = false
        previewTime = nil
    }

    public mutating func cancelInteractiveScrub() {
        isInteractiveScrubActive = false
    }

    private static func normalizedDuration(
        _ duration: TimeInterval
    ) -> TimeInterval {
        duration.isFinite && duration > 0 ? duration : 0
    }

    private static func clampedTime(
        _ time: TimeInterval,
        duration: TimeInterval
    ) -> TimeInterval {
        guard time.isFinite else { return 0 }
        let nonnegative = max(0, time)
        guard duration > 0 else { return nonnegative }
        return min(nonnegative, duration)
    }
}
