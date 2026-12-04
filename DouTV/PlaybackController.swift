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

    var onEnded: (() -> Void)?

    private var timeObserver: Any?
    private var endObserver: NSObjectProtocol?
    private var loadedItemID: String?

    init() {
        player.actionAtItemEnd = .pause
        player.automaticallyWaitsToMinimizeStalling = true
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
    }

    func load(_ item: FeedItem, autoplay: Bool = true) {
        loadedItemID = item.id
        currentTime = 0
        duration = item.duration

        guard let url = item.playbackURL else {
            player.replaceCurrentItem(with: nil)
            isPlaying = false
            return
        }
        if url.host == "example.invalid" {
            player.replaceCurrentItem(with: nil)
            isPlaying = autoplay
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
        playerItem.preferredForwardBufferDuration = 12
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
        guard let url = room.bestHLS else {
            player.replaceCurrentItem(with: nil)
            isPlaying = false
            return
        }
        if let endObserver {
            NotificationCenter.default.removeObserver(endObserver)
        }
        let asset = AVURLAsset(
            url: url,
            options: [
                "AVURLAssetHTTPHeaderFieldsKey": [
                    "User-Agent": DouyinQueryBuilder.userAgent,
                    "Referer": "https://live.douyin.com/"
                ]
            ]
        )
        let playerItem = AVPlayerItem(asset: asset)
        playerItem.preferredForwardBufferDuration = 8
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

    func setMuted(_ muted: Bool) {
        player.isMuted = muted
    }

    private static let mediaHeaders = [
        "User-Agent": "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/26.0 Safari/605.1.15",
        "Referer": "https://www.douyin.com/"
    ]
}
