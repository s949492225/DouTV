import AVFoundation
import Combine
import UIKit

/// Keeps the next live room continuously muted and decoding in a hidden
/// window surface. Selecting that room hands the already-running player to
/// the visible live page, so its first frame is available immediately.
@MainActor
final class TVLiveWarmController: ObservableObject {
    static let shared = TVLiveWarmController()

    @Published private(set) var nextRoomReady = false

    struct PreparedLive {
        let roomID: String
        let source: URL
        let player: AVPlayer
        let hasFrame: Bool
    }

    private struct Slot {
        let roomID: String
        let source: URL
        let player: AVPlayer
        let view: UIView
        let layer: AVPlayerLayer
        let startedAt: Date
        let observation: NSKeyValueObservation?
        let videoOutput: AVPlayerItemVideoOutput
    }

    private var slot: Slot?
    private var lastCurrent: DouyinLiveRoom?
    private var lastNext: DouyinLiveRoom?
    private var preferredQualityKey: String?
    private var observers: [NSObjectProtocol] = []
    private var warmFailureRetries = Set<String>()
    private var recoveryTask: Task<Void, Never>?
    private var frameProbeTask: Task<Void, Never>?
    private var hasDecodedFrame = false

    private init() {
        let center = NotificationCenter.default
        observers.append(
            center.addObserver(
                forName: UIApplication.didEnterBackgroundNotification,
                object: nil,
                queue: .main
            ) { [weak self] _ in
                Task { @MainActor [weak self] in
                    self?.release(reason: "background")
                }
            }
        )
        observers.append(
            center.addObserver(
                forName: UIApplication.didBecomeActiveNotification,
                object: nil,
                queue: .main
            ) { [weak self] _ in
                Task { @MainActor [weak self] in
                    self?.refreshTarget()
                }
            }
        )
        observers.append(
            center.addObserver(
                forName: UIApplication.didReceiveMemoryWarningNotification,
                object: nil,
                queue: .main
            ) { [weak self] _ in
                Task { @MainActor [weak self] in
                    self?.release(reason: "memory")
                    self?.scheduleRecovery()
                }
            }
        )
    }

    func update(
        current: DouyinLiveRoom?,
        next: DouyinLiveRoom?,
        preferredQualityKey: String? = nil
    ) {
        lastCurrent = current
        lastNext = next
        self.preferredQualityKey = preferredQualityKey
        refreshTarget()
    }

    func take(roomID: String, source: URL) -> PreparedLive? {
        guard
            let warm = slot,
            warm.roomID == roomID,
            warm.source == source,
            warm.player.currentItem?.status != .failed
        else {
            return nil
        }
        nextRoomReady = false
        recoveryTask?.cancel()
        recoveryTask = nil
        slot = nil
        warm.observation?.invalidate()
        let hasFrame = hasDecodedFrame || warm.layer.isReadyForDisplay
        frameProbeTask?.cancel()
        frameProbeTask = nil
        hasDecodedFrame = false
        warm.layer.player = nil
        warm.view.removeFromSuperview()
        warm.player.volume = 1
        warm.player.isMuted = false
        debugLog(
            "take room=\(roomID) warmed_ms=\(warmMilliseconds(warm)) " +
            "frame=\(hasFrame ? 1 : 0)"
        )
        return PreparedLive(
            roomID: warm.roomID,
            source: warm.source,
            player: warm.player,
            hasFrame: hasFrame
        )
    }

    func release(reason: String) {
        nextRoomReady = false
        recoveryTask?.cancel()
        recoveryTask = nil
        guard let warm = slot else { return }
        slot = nil
        frameProbeTask?.cancel()
        frameProbeTask = nil
        hasDecodedFrame = false
        warm.observation?.invalidate()
        warm.player.pause()
        warm.layer.player = nil
        warm.view.removeFromSuperview()
        warm.player.replaceCurrentItem(with: nil)
        debugLog(
            "release room=\(warm.roomID) reason=\(reason) " +
            "warmed_ms=\(warmMilliseconds(warm))"
        )
    }

    func clear() {
        release(reason: "clear")
        lastCurrent = nil
        lastNext = nil
    }

    private func refreshTarget() {
        guard
            UIApplication.shared.applicationState == .active,
            let current = lastCurrent,
            let next = lastNext,
            current.id != next.id,
            let source = next.orderedQualityOptions(
                preferredKey: preferredQualityKey
            ).first?.url
        else {
            release(reason: "no-target")
            return
        }
        if
            let warm = slot,
            warm.roomID == next.id,
            warm.source == source
        {
            if warm.player.currentItem?.status == .failed {
                handleWarmFailure(
                    roomID: warm.roomID,
                    source: warm.source
                )
            }
            return
        }
        release(reason: "switch")
        begin(room: next, source: source)
    }

    private func begin(room: DouyinLiveRoom, source: URL) {
        nextRoomReady = false
        let headers = DouyinLivePlaybackHeaders.values(
            webRID: room.webRID
        )
        let asset = AVURLAsset(
            url: source,
            options: ["AVURLAssetHTTPHeaderFieldsKey": headers]
        )
        let item = AVPlayerItem(asset: asset)
        item.preferredForwardBufferDuration = 8
        let videoOutput = AVPlayerItemVideoOutput(
            pixelBufferAttributes: [
                kCVPixelBufferPixelFormatTypeKey as String:
                    kCVPixelFormatType_32BGRA
            ]
        )
        item.add(videoOutput)
        let player = AVPlayer(playerItem: item)
        player.actionAtItemEnd = .pause
        player.automaticallyWaitsToMinimizeStalling = true
        player.volume = 0
        player.isMuted = false

        let window = keyWindow
        let frame = window?.bounds
            ?? CGRect(x: 0, y: 0, width: 1_920, height: 1_080)
        let view = UIView(frame: frame)
        view.backgroundColor = .black
        view.isOpaque = true
        view.isUserInteractionEnabled = false
        view.isAccessibilityElement = false
        view.accessibilityElementsHidden = true
        view.alpha = 1
        view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        let layer = AVPlayerLayer(player: player)
        layer.frame = view.bounds
        layer.videoGravity = .resizeAspect
        view.layer.addSublayer(layer)
        window?.insertSubview(view, at: 0)

        let observation = item.observe(
            \.status,
            options: [.new]
        ) { [weak self, weak player] item, _ in
            Task { @MainActor [weak self, weak player] in
                guard let self, let player else { return }
                if item.status == .failed {
                    self.handleWarmFailure(
                        roomID: room.id,
                        source: source
                    )
                    return
                }
                guard item.status == .readyToPlay, player.rate == 0 else {
                    return
                }
                player.play()
            }
        }
        player.play()
        hasDecodedFrame = false
        slot = Slot(
            roomID: room.id,
            source: source,
            player: player,
            view: view,
            layer: layer,
            startedAt: Date(),
            observation: observation,
            videoOutput: videoOutput
        )
        frameProbeTask?.cancel()
        frameProbeTask = Task { @MainActor [weak self, weak player] in
            guard let self, let player else { return }
            let deadline = Date().addingTimeInterval(15)
            while !Task.isCancelled, Date() < deadline {
                let itemTime = videoOutput.itemTime(
                    forHostTime: CACurrentMediaTime()
                )
                if itemTime.isValid,
                   videoOutput.hasNewPixelBuffer(forItemTime: itemTime),
                   videoOutput.copyPixelBuffer(
                       forItemTime: itemTime,
                       itemTimeForDisplay: nil
                   ) != nil {
                    self.hasDecodedFrame = true
                    self.nextRoomReady = true
                    self.frameProbeTask = nil
                    self.debugLog("frame room=\(room.id)")
                    return
                }
                if player.currentItem?.status == .failed {
                    return
                }
                try? await Task.sleep(for: .milliseconds(100))
            }
        }
        debugLog("start room=\(room.id)")
    }

    private func handleWarmFailure(roomID: String, source: URL) {
        guard
            slot?.roomID == roomID,
            let room = lastNext,
            room.id == roomID
        else {
            return
        }
        release(reason: "failed")
        guard warmFailureRetries.insert(roomID).inserted else {
            return
        }
        begin(room: room, source: source)
        debugLog("retry room=\(roomID)")
    }

    private func scheduleRecovery() {
        recoveryTask?.cancel()
        recoveryTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(5))
            guard !Task.isCancelled else { return }
            self?.refreshTarget()
        }
    }

    private func warmMilliseconds(_ warm: Slot) -> Int {
        Int(Date().timeIntervalSince(warm.startedAt) * 1_000)
    }

    private var keyWindow: UIWindow? {
        UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap(\.windows)
            .first(where: \.isKeyWindow)
    }

    private func debugLog(_ message: String) {
        #if DEBUG
        print("[DouTV] live-warm \(message)")
        #endif
    }
}
