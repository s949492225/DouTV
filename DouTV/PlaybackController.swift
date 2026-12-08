import AVFoundation
import Combine
import DouTVCore
import Foundation

@MainActor
final class PlaybackController: ObservableObject {
    let player = AVPlayer()

    @Published private(set) var isPlaying = false
    @Published private(set) var currentTime: Double = 0
    @Published private(set) var duration: Double = 0
    @Published private(set) var isBuffering = false
    @Published private(set) var playbackError: String?
    @Published private(set) var isBehindLive = false
    @Published private(set) var supportsTimeshift = false

    var onEnded: (() -> Void)?

    private var timeObserver: Any?
    private var endObserver: NSObjectProtocol?
    private var loadedItemID: String?
    private var itemStatusObservation: NSKeyValueObservation?
    private var playerTimeControlObservation: NSKeyValueObservation?
    private var loadedFeedItem: FeedItem?
    private var loadedPlaybackURL: URL?
    private var loadedLiveRoom: DouyinLiveRoom?
    private var holdRestoreRate: Float?
    private var holdWasPlaying = false
    private var reverseHoldTask: Task<Void, Never>?
    private var fixtureBufferingOverride = false
    private var fixturePlaybackFailure = false
    private var loadStartedAt: TimeInterval?

    init() {
        player.actionAtItemEnd = .pause
        player.automaticallyWaitsToMinimizeStalling = true
        playerTimeControlObservation = player.observe(
            \.timeControlStatus,
            options: [.initial, .new]
        ) { [weak self] _, _ in
            Task { @MainActor [weak self] in
                self?.updateBufferingState()
            }
        }
        timeObserver = player.addPeriodicTimeObserver(
            forInterval: CMTime(seconds: 0.25, preferredTimescale: 600),
            queue: .main
        ) { [weak self] time in
            Task { @MainActor [weak self] in
                guard let self else { return }
                let seconds = time.seconds
                if seconds.isFinite {
                    self.currentTime = max(0, seconds)
                }
                let itemDuration = self.player.currentItem?.duration.seconds ?? 0
                if itemDuration.isFinite, itemDuration > 0 {
                    self.duration = itemDuration
                }
                self.updateLiveEdge(currentTime: self.currentTime)
                self.isPlaying = self.player.rate > 0
            }
        }
    }

    deinit {
        if let timeObserver {
            player.removeTimeObserver(timeObserver)
        }
        if let endObserver {
            NotificationCenter.default.removeObserver(endObserver)
        }
        playerTimeControlObservation?.invalidate()
    }

    func load(
        _ item: FeedItem,
        playbackURL: URL? = nil,
        autoplay: Bool = true
    ) {
        loadedItemID = item.id
        loadedFeedItem = item
        loadedPlaybackURL = playbackURL ?? item.playbackURL
        loadedLiveRoom = nil
        isBehindLive = false
        supportsTimeshift = false
        currentTime = 0
        duration = item.duration
        fixtureBufferingOverride = false
        fixturePlaybackFailure = false
        isBuffering = false
        playbackError = nil
        loadStartedAt = ProcessInfo.processInfo.systemUptime

        guard let url = loadedPlaybackURL else {
            player.replaceCurrentItem(with: nil)
            isPlaying = false
            loadStartedAt = nil
            return
        }
        if url.host == "example.invalid" {
            player.replaceCurrentItem(with: nil)
            isPlaying = autoplay
            loadStartedAt = nil
            return
        }

        if let endObserver {
            NotificationCenter.default.removeObserver(endObserver)
        }
        let asset = AVURLAsset(
            url: url,
            options: ["AVURLAssetHTTPHeaderFieldsKey": Self.mediaHeaders]
        )
        let playerItem = AVPlayerItem(asset: asset)
        // Match the replicated app's first-frame priority: let AVPlayer use
        // its automatic low-latency target until the item is ready, then
        // extend the forward buffer for uninterrupted short-video playback.
        playerItem.preferredForwardBufferDuration = 0
        observeStatus(of: playerItem)
        player.replaceCurrentItem(with: playerItem)
        endObserver = NotificationCenter.default.addObserver(
            forName: .AVPlayerItemDidPlayToEndTime,
            object: playerItem,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.isPlaying = false
                self?.onEnded?()
            }
        }
        if autoplay {
            player.play()
            isPlaying = true
        }
    }

    func loadLive(_ room: DouyinLiveRoom, autoplay: Bool = true) {
        loadedItemID = "live_" + room.id
        loadedFeedItem = nil
        loadedPlaybackURL = nil
        loadedLiveRoom = room
        isBehindLive = false
        supportsTimeshift = false
        fixtureBufferingOverride = false
        fixturePlaybackFailure = false
        isBuffering = false
        playbackError = nil
        loadStartedAt = nil
        guard let url = room.bestHLS else {
            player.replaceCurrentItem(with: nil)
            isPlaying = false
            return
        }
        if url.host == "example.invalid" {
            player.replaceCurrentItem(with: nil)
            isBuffering = false
            isPlaying = autoplay
            return
        }
        if let endObserver {
            NotificationCenter.default.removeObserver(endObserver)
        }
        let headers = DouyinLivePlaybackHeaders.values(webRID: room.webRID)
        let asset = AVURLAsset(
            url: url,
            options: ["AVURLAssetHTTPHeaderFieldsKey": headers]
        )
        let playerItem = AVPlayerItem(asset: asset)
        playerItem.preferredForwardBufferDuration = 8
        observeStatus(of: playerItem)
        player.replaceCurrentItem(with: playerItem)
        duration = 0
        currentTime = 0
        if autoplay {
            player.play()
            isPlaying = true
        }
    }

    func togglePlayback() {
        guard player.currentItem != nil else {
            isPlaying.toggle()
            return
        }
        if player.rate > 0 {
            player.pause()
            isPlaying = false
        } else {
            if currentTime >= duration - 0.25, duration > 0 {
                seek(to: 0)
            }
            player.play()
            isPlaying = true
        }
    }

    func pause() {
        player.pause()
        isPlaying = false
    }

    func resume() {
        guard loadedItemID != nil, player.currentItem != nil else { return }
        player.play()
        isPlaying = true
    }

    func replay() {
        guard player.currentItem != nil else {
            isPlaying = false
            return
        }
        if loadedLiveRoom != nil {
            seekToLiveEdge()
            player.play()
            isPlaying = true
            return
        }
        seek(to: 0)
        player.play()
        isPlaying = true
    }

    func retryCurrent() {
        if let loadedFeedItem {
            load(loadedFeedItem, playbackURL: loadedPlaybackURL)
        } else if let loadedLiveRoom {
            loadLive(loadedLiveRoom)
        }
    }

    func presentSimulatedBufferingForUITests() {
        fixtureBufferingOverride = true
        isBuffering = true
    }

    func presentSimulatedPlaybackFailureForUITests(_ message: String) {
        fixtureBufferingOverride = false
        fixturePlaybackFailure = true
        isBuffering = false
        playbackError = message
    }

    private func observeStatus(of item: AVPlayerItem) {
        itemStatusObservation = item.observe(\.status, options: [.initial, .new]) { [weak self] item, _ in
            Task { @MainActor [weak self] in
                guard let self, self.player.currentItem === item else { return }
                guard !self.fixturePlaybackFailure else {
                    self.isBuffering = false
                    return
                }
                if item.status == .failed {
                    if self.loadedLiveRoom != nil {
                        self.playbackError = "直播线路暂时无法播放，请重试"
                    } else {
                        self.playbackError = item.error?.localizedDescription ?? "视频加载失败"
                    }
                } else if item.status == .readyToPlay {
                    self.playbackError = nil
                    if item.preferredForwardBufferDuration != 12 {
                        item.preferredForwardBufferDuration = 12
                    }
                    #if DEBUG
                    if let startedAt = self.loadStartedAt {
                        let milliseconds = (
                            ProcessInfo.processInfo.systemUptime - startedAt
                        ) * 1_000
                        print(
                            "[DouTV] playback-ready " +
                            "ms=\(Int(milliseconds.rounded()))"
                        )
                        self.loadStartedAt = nil
                    }
                    #endif
                }
                self.updateBufferingState()
            }
        }
    }

    private func updateBufferingState() {
        guard !fixturePlaybackFailure else {
            isBuffering = false
            return
        }
        guard !fixtureBufferingOverride else {
            isBuffering = true
            return
        }
        guard let item = player.currentItem else {
            isBuffering = false
            return
        }
        isBuffering = item.status == .unknown
            || player.timeControlStatus == .waitingToPlayAtSpecifiedRate
    }

    func seek(by seconds: Double) {
        guard player.currentItem != nil else { return }
        let target = min(max(0, currentTime + seconds), duration > 0 ? duration : .greatestFiniteMagnitude)
        seek(to: target)
    }

    func seek(to seconds: Double) {
        currentTime = max(0, seconds)
        player.seek(
            to: CMTime(seconds: currentTime, preferredTimescale: 600),
            toleranceBefore: .zero,
            toleranceAfter: .zero
        )
    }

    func seekToLiveEdge() {
        guard loadedLiveRoom != nil, let item = player.currentItem else { return }
        let edge = Self.latestSeekableEnd(for: item)
        guard edge.isFinite, edge > 0 else { return }
        seek(to: edge)
        isBehindLive = false
    }

    func setRate(_ rate: Float) {
        if player.currentItem == nil {
            isPlaying = rate > 0
            return
        }
        if rate == 0 {
            player.pause()
        } else {
            player.rate = rate
        }
        isPlaying = rate > 0
    }

    func beginSeekHold(forward: Bool, speed: Float, restoreRate: Float) {
        if holdRestoreRate == nil {
            holdRestoreRate = restoreRate
            holdWasPlaying = isPlaying
        }
        reverseHoldTask?.cancel()
        reverseHoldTask = nil

        guard let item = player.currentItem else {
            isPlaying = holdWasPlaying
            return
        }
        if forward {
            if holdWasPlaying {
                player.playImmediately(atRate: speed)
                isPlaying = true
            }
            return
        }
        if item.canPlayFastReverse, holdWasPlaying {
            player.rate = -speed
            isPlaying = true
            return
        }

        let step = Double(speed) * 0.25
        reverseHoldTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(250))
                guard !Task.isCancelled, let self else { return }
                self.seek(by: -step)
            }
        }
    }

    func updateSeekHold(forward: Bool, speed: Float, restoreRate: Float) {
        beginSeekHold(forward: forward, speed: speed, restoreRate: restoreRate)
    }

    func endSeekHold() {
        reverseHoldTask?.cancel()
        reverseHoldTask = nil
        guard let restoreRate = holdRestoreRate else { return }
        if holdWasPlaying, player.currentItem != nil {
            player.playImmediately(atRate: restoreRate)
            isPlaying = true
        } else if player.currentItem != nil {
            player.pause()
            isPlaying = false
        }
        holdRestoreRate = nil
        holdWasPlaying = false
    }

    func setMuted(_ muted: Bool) {
        player.isMuted = muted
    }

    private func updateLiveEdge(currentTime: Double) {
        guard loadedLiveRoom != nil, let item = player.currentItem else {
            isBehindLive = false
            supportsTimeshift = false
            return
        }
        let edge = Self.latestSeekableEnd(for: item)
        guard edge.isFinite, edge > 0 else {
            isBehindLive = false
            supportsTimeshift = false
            return
        }
        supportsTimeshift = true
        isBehindLive = edge - currentTime > 5
    }

    private static func latestSeekableEnd(for item: AVPlayerItem) -> Double {
        item.seekableTimeRanges
            .map(\.timeRangeValue)
            .map(CMTimeRangeGetEnd)
            .compactMap { range in
                let seconds = range.seconds
                return seconds.isFinite ? seconds : nil
            }
            .max() ?? 0
    }

    private static let mediaHeaders = [
        "User-Agent": "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/26.0 Safari/605.1.15",
        "Referer": "https://www.douyin.com/"
    ]
}
