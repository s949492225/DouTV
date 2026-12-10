import AVFoundation
import Combine
import DouTVCore
import Foundation
import UIKit

struct PlaybackSource: Equatable {
    let itemID: String
    let url: URL
}

@MainActor
final class PlaybackController: ObservableObject {
    @Published private(set) var player = AVPlayer()

    @Published private(set) var isPlaying = false
    @Published private(set) var currentTime: Double = 0
    @Published private(set) var duration: Double = 0
    @Published private(set) var isBuffering = false
    @Published private(set) var hasReadyMedia = false
    @Published private(set) var playbackError: String?
    @Published private(set) var isBehindLive = false
    @Published private(set) var supportsTimeshift = false
    private(set) var usedLivePreload = false
    private(set) var livePreloadHadFrame = false

    var hasPlaybackProgress: Bool {
        player.currentItem != nil
            && currentTime.isFinite
            && currentTime > 0.25
    }

    var onEnded: (() -> Void)?

    private var activeTimeObserver: Any?
    private var activePlayerTimeControlObservation: NSKeyValueObservation?
    private var endObserver: NSObjectProtocol?
    private var loadedItemID: String?
    private var itemStatusObservation: NSKeyValueObservation?
    private var loadedFeedItem: FeedItem?
    private var loadedPlaybackURL: URL?
    private var loadedLiveRoom: DouyinLiveRoom?
    private var liveFallbackURLs: [URL] = []
    private var liveStartupTask: Task<Void, Never>?
    private var videoFallbackURLs: [URL] = []
    private var videoStartupTask: Task<Void, Never>?
    private var preparedPlayers: [String: PreparedPlayback] = [:]
    private var preferredPreparedSources: [PlaybackSource] = []
    private var memoryWarningCancellable: AnyCancellable?
    private var holdRestoreRate: Float?
    private var holdWasPlaying = false
    private var reverseHoldTask: Task<Void, Never>?
    private var fixtureBufferingOverride = false
    private var fixturePlaybackFailure = false
    private var loadStartedAt: TimeInterval?

    private struct PreparedPlayback {
        let source: PlaybackSource
        let player: AVPlayer
        let preparedAt: Date
        let retryCount: Int
        let preferredForwardBufferDuration: TimeInterval
        let prerollWhenReady: Bool
        var observation: NSKeyValueObservation?
    }

    var preparedPlaybackItemIDs: Set<String> {
        Set(preparedPlayers.keys)
    }

    #if DEBUG
    var preparedPlayerObjectIdentifiersForTesting: [String: ObjectIdentifier] {
        preparedPlayers.mapValues { ObjectIdentifier($0.player) }
    }

    var preparedForwardBufferDurationsForTesting: [String: TimeInterval] {
        preparedPlayers.mapValues(\.preferredForwardBufferDuration)
    }

    var preparedPrerollEligibilityForTesting: [String: Bool] {
        preparedPlayers.mapValues(\.prerollWhenReady)
    }
    #endif

    init() {
        player.actionAtItemEnd = .pause
        player.automaticallyWaitsToMinimizeStalling = true
        memoryWarningCancellable = NotificationCenter.default.publisher(
            for: UIApplication.didReceiveMemoryWarningNotification
        )
        .receive(on: RunLoop.main)
        .sink { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.cancelPreloading()
            }
        }
    }

    isolated deinit {
        liveStartupTask?.cancel()
        videoStartupTask?.cancel()
        clearPreparedPlayers()
        if let activeTimeObserver {
            player.removeTimeObserver(activeTimeObserver)
        }
        if let endObserver {
            NotificationCenter.default.removeObserver(endObserver)
        }
        activePlayerTimeControlObservation?.invalidate()
        itemStatusObservation?.invalidate()
    }

    func load(
        _ item: FeedItem,
        playbackURL: URL? = nil,
        autoplay: Bool = true,
        upcoming: PlaybackSource? = nil,
        upcomingSources: [PlaybackSource] = [],
        fallbackPlaybackURLs: [URL] = [],
        reusePreparedItem: Bool = false,
        restartPreparedItem: Bool = false
    ) {
        liveStartupTask?.cancel()
        liveStartupTask = nil
        videoStartupTask?.cancel()
        videoStartupTask = nil
        liveFallbackURLs = []
        videoFallbackURLs = []
        let outgoingVideo = currentVideoItem()
        detachActivePlayerObservers()
        player.pause()
        loadedItemID = item.id
        loadedFeedItem = item
        loadedPlaybackURL = playbackURL ?? item.playbackURL
        loadedLiveRoom = nil
        isBehindLive = false
        supportsTimeshift = false
        usedLivePreload = false
        livePreloadHadFrame = false
        currentTime = 0
        duration = item.duration
        fixtureBufferingOverride = false
        fixturePlaybackFailure = false
        isBuffering = false
        hasReadyMedia = false
        playbackError = nil
        loadStartedAt = ProcessInfo.processInfo.systemUptime

        guard let url = loadedPlaybackURL else {
            replaceActivePlayer(with: AVPlayer())
            isPlaying = false
            loadStartedAt = nil
            clearPreparedPlayers()
            outgoingVideo?.player.replaceCurrentItem(with: nil)
            return
        }
        let source = PlaybackSource(itemID: item.id, url: url)
        videoFallbackURLs = fallbackPlaybackURLs.filter {
            $0 != source.url
        }
        if url.host == "example.invalid" {
            replaceActivePlayer(with: AVPlayer())
            isPlaying = autoplay
            hasReadyMedia = true
            loadStartedAt = nil
            clearPreparedPlayers()
            outgoingVideo?.player.replaceCurrentItem(with: nil)
            return
        }

        let prepared = reusePreparedItem
            ? takePreparedPlayer(matching: source)
            : nil
        if !reusePreparedItem {
            discardPreparedPlayer(forItemID: source.itemID)
        }
        if let outgoingVideo, outgoingVideo.source != source {
            retainForFastReturn(outgoingVideo)
        } else {
            outgoingVideo?.player.replaceCurrentItem(with: nil)
        }

        let activePlayer = prepared ?? makeVideoPlayer(
            source: source,
            preferredForwardBufferDuration: 0,
            muted: false
        )
        replaceActivePlayer(with: activePlayer)
        observeStatus(of: activePlayer)
        installEndObserver(for: activePlayer)
        armVideoStartupTimeout()
        var prefetchedSources = upcomingSources
        if let upcoming,
           !prefetchedSources.contains(where: { $0.itemID == upcoming.itemID }) {
            prefetchedSources.insert(upcoming, at: 0)
        }
        prefetch(prefetchedSources, excluding: source)
        trimPreparedPlayers(
            preferring: [outgoingVideo?.source].compactMap { $0 }
                + prefetchedSources
        )
        if restartPreparedItem {
            player.seek(
                to: .zero,
                toleranceBefore: .zero,
                toleranceAfter: .zero
            )
        }
        if autoplay {
            player.play()
            isPlaying = true
        }
    }

    private func currentVideoItem() -> CurrentVideo? {
        guard
            loadedLiveRoom == nil,
            let loadedItemID,
            let loadedPlaybackURL,
            player.currentItem != nil
        else {
            return nil
        }
        return CurrentVideo(
            source: PlaybackSource(
                itemID: loadedItemID,
                url: loadedPlaybackURL
            ),
            player: player
        )
    }

    private struct CurrentVideo {
        let source: PlaybackSource
        let player: AVPlayer
    }

    private func makeVideoPlayer(
        source: PlaybackSource,
        preferredForwardBufferDuration: TimeInterval,
        muted: Bool
    ) -> AVPlayer {
        let asset = AVURLAsset(
            url: source.url,
            options: ["AVURLAssetHTTPHeaderFieldsKey": Self.mediaHeaders]
        )
        let item = AVPlayerItem(asset: asset)
        item.preferredForwardBufferDuration = preferredForwardBufferDuration
        let player = AVPlayer(playerItem: item)
        player.actionAtItemEnd = .pause
        player.automaticallyWaitsToMinimizeStalling = true
        player.isMuted = muted
        return player
    }

    private func prefetch(
        _ sources: [PlaybackSource],
        excluding currentSource: PlaybackSource
    ) {
        guard maximumPreparedPlayers > 0 else { return }
        var seen = Set<String>()
        let candidates = sources.filter {
            $0 != currentSource
                && $0.url.host != "example.invalid"
                && seen.insert($0.itemID).inserted
        }
        preferredPreparedSources = candidates
        for (index, source) in candidates.prefix(maximumPreparedPlayers).enumerated() {
            if preparedPlayers[source.itemID]?.source == source {
                continue
            }
            discardPreparedPlayer(forItemID: source.itemID)
            let preferredForwardBufferDuration: TimeInterval =
                index == 0 ? 0 : 15
            let prerollWhenReady = index == 0
            let nextPlayer = makeVideoPlayer(
                source: source,
                preferredForwardBufferDuration:
                    preferredForwardBufferDuration,
                muted: true
            )
            preparedPlayers[source.itemID] = PreparedPlayback(
                source: source,
                player: nextPlayer,
                preparedAt: Date(),
                retryCount: 0,
                preferredForwardBufferDuration:
                    preferredForwardBufferDuration,
                prerollWhenReady: prerollWhenReady,
                observation: observePreparedReadiness(
                    of: nextPlayer,
                    source: source,
                    retryCount: 0,
                    prerollWhenReady: prerollWhenReady
                )
            )
        }
    }

    private func retainForFastReturn(_ current: CurrentVideo) {
        guard current.player.currentItem?.status != .failed else {
            current.player.replaceCurrentItem(with: nil)
            return
        }
        current.player.pause()
        current.player.isMuted = true
        discardPreparedPlayer(forItemID: current.source.itemID)
        preparedPlayers[current.source.itemID] = PreparedPlayback(
            source: current.source,
            player: current.player,
            preparedAt: Date(),
            retryCount: 0,
            preferredForwardBufferDuration: 15,
            prerollWhenReady: false,
            observation: observePreparedReadiness(
                of: current.player,
                source: current.source,
                retryCount: 0,
                prerollWhenReady: false
            )
        )
    }

    private func takePreparedPlayer(
        matching source: PlaybackSource
    ) -> AVPlayer? {
        guard
            let prepared = preparedPlayers.removeValue(
                forKey: source.itemID
            )
        else {
            return nil
        }
        prepared.observation?.invalidate()
        guard
            prepared.source == source,
            prepared.player.currentItem?.status != AVPlayerItem.Status.failed
        else {
            prepared.player.replaceCurrentItem(with: nil)
            return nil
        }
        prepared.player.pause()
        return prepared.player
    }

    private func observePreparedReadiness(
        of player: AVPlayer,
        source: PlaybackSource,
        retryCount: Int,
        prerollWhenReady: Bool
    ) -> NSKeyValueObservation? {
        guard let item = player.currentItem else { return nil }
        let observation = item.observe(
            \.status,
            options: [.initial, .new]
        ) { [weak self, weak player] item, _ in
            Task { @MainActor [weak self, weak player] in
                guard
                    let self,
                    let player,
                    self.preparedPlayers[source.itemID]?.player === player
                else {
                    return
                }
                if item.status == .readyToPlay, prerollWhenReady {
                    player.preroll(atRate: 1) { _ in }
                } else if item.status == .failed {
                    self.retryPreparedPlayer(
                        source,
                        previousRetryCount: retryCount
                    )
                }
            }
        }
        return observation
    }

    private func retryPreparedPlayer(
        _ source: PlaybackSource,
        previousRetryCount: Int
    ) {
        guard
            previousRetryCount < 1,
            maximumPreparedPlayers > 0,
            let previous = preparedPlayers[source.itemID],
            previous.source == source
        else {
            return
        }
        discardPreparedPlayer(forItemID: source.itemID)
        let player = makeVideoPlayer(
            source: source,
            preferredForwardBufferDuration:
                previous.preferredForwardBufferDuration,
            muted: true
        )
        let retryCount = previousRetryCount + 1
        preparedPlayers[source.itemID] = PreparedPlayback(
            source: source,
            player: player,
            preparedAt: Date(),
            retryCount: retryCount,
            preferredForwardBufferDuration:
                previous.preferredForwardBufferDuration,
            prerollWhenReady: previous.prerollWhenReady,
            observation: observePreparedReadiness(
                of: player,
                source: source,
                retryCount: retryCount,
                prerollWhenReady: previous.prerollWhenReady
            )
        )
    }

    private func trimPreparedPlayers(
        preferring sources: [PlaybackSource],
        maximumCount: Int? = nil
    ) {
        let maximumCount = min(
            maximumCount ?? maximumPreparedPlayers,
            maximumPreparedPlayers
        )
        var keptItemIDs: [String] = []
        for source in sources
        where keptItemIDs.count < maximumCount {
            guard
                !keptItemIDs.contains(source.itemID),
                preparedPlayers[source.itemID]?.source == source
            else {
                continue
            }
            keptItemIDs.append(source.itemID)
        }
        if keptItemIDs.count < maximumCount {
            let recentExtras = preparedPlayers
                .filter { !keptItemIDs.contains($0.key) }
                .sorted { $0.value.preparedAt > $1.value.preparedAt }
            for (itemID, _) in recentExtras
            where keptItemIDs.count < maximumCount {
                keptItemIDs.append(itemID)
            }
        }
        let staleItemIDs = preparedPlayers.keys.filter {
            !keptItemIDs.contains($0)
        }
        for itemID in staleItemIDs {
            guard let prepared = preparedPlayers.removeValue(
                forKey: itemID
            ) else {
                continue
            }
            prepared.observation?.invalidate()
            prepared.player.pause()
            prepared.player.replaceCurrentItem(with: nil)
        }
    }

    private func discardPreparedPlayer(forItemID itemID: String) {
        guard let prepared = preparedPlayers.removeValue(forKey: itemID) else {
            return
        }
        prepared.observation?.invalidate()
        prepared.player.pause()
        prepared.player.replaceCurrentItem(with: nil)
    }

    private func clearPreparedPlayers() {
        for prepared in preparedPlayers.values {
            prepared.observation?.invalidate()
            prepared.player.pause()
            prepared.player.replaceCurrentItem(with: nil)
        }
        preparedPlayers.removeAll()
        preferredPreparedSources = []
    }

    private var maximumPreparedPlayers: Int {
        3
    }

    func cancelPreloading() {
        clearPreparedPlayers()
    }

    func updateUpcoming(_ source: PlaybackSource?) {
        updateUpcoming([source].compactMap { $0 })
    }

    func updateUpcoming(_ sources: [PlaybackSource]) {
        guard
            loadedLiveRoom == nil,
            let loadedItemID,
            let loadedPlaybackURL,
            player.currentItem != nil
        else {
            return
        }
        let currentSource = PlaybackSource(
            itemID: loadedItemID,
            url: loadedPlaybackURL
        )
        prefetch(sources, excluding: currentSource)
        trimPreparedPlayers(preferring: sources)
    }

    private func replaceActivePlayer(with nextPlayer: AVPlayer) {
        detachActivePlayerObservers()
        nextPlayer.actionAtItemEnd = .pause
        nextPlayer.automaticallyWaitsToMinimizeStalling = true
        player = nextPlayer
        installActivePlayerObservers(on: nextPlayer)
    }

    private func installActivePlayerObservers(on player: AVPlayer) {
        activePlayerTimeControlObservation = player.observe(
            \.timeControlStatus,
            options: [.initial, .new]
        ) { [weak self] _, _ in
            Task { @MainActor [weak self] in
                self?.updateBufferingState()
            }
        }
        activeTimeObserver = player.addPeriodicTimeObserver(
            forInterval: CMTime(seconds: 0.25, preferredTimescale: 600),
            queue: .main
        ) { [weak self, weak player] time in
            Task { @MainActor [weak self, weak player] in
                guard
                    let self,
                    let player,
                    self.player === player
                else {
                    return
                }
                guard player.currentItem != nil else {
                    self.isPlaying = player.rate > 0
                    return
                }
                let seconds = time.seconds
                if seconds.isFinite {
                    self.currentTime = max(0, seconds)
                }
                let itemDuration = player.currentItem?.duration.seconds ?? 0
                if itemDuration.isFinite, itemDuration > 0 {
                    self.duration = itemDuration
                }
                self.updateLiveEdge(currentTime: self.currentTime)
                self.isPlaying = player.rate > 0
            }
        }
    }

    private func detachActivePlayerObservers() {
        if let activeTimeObserver {
            player.removeTimeObserver(activeTimeObserver)
            self.activeTimeObserver = nil
        }
        activePlayerTimeControlObservation?.invalidate()
        activePlayerTimeControlObservation = nil
        itemStatusObservation?.invalidate()
        itemStatusObservation = nil
        if let endObserver {
            NotificationCenter.default.removeObserver(endObserver)
            self.endObserver = nil
        }
    }

    private func installEndObserver(for player: AVPlayer) {
        guard let item = player.currentItem else { return }
        if let endObserver {
            NotificationCenter.default.removeObserver(endObserver)
        }
        endObserver = NotificationCenter.default.addObserver(
            forName: .AVPlayerItemDidPlayToEndTime,
            object: item,
            queue: .main
        ) { [weak self, weak item, weak player] _ in
            Task { @MainActor in
                guard
                    let self,
                    let item,
                    let player,
                    self.player === player,
                    self.player.currentItem === item
                else {
                    return
                }
                self.isPlaying = false
                self.onEnded?()
            }
        }
    }

    func loadLive(_ room: DouyinLiveRoom, autoplay: Bool = true) {
        liveStartupTask?.cancel()
        liveStartupTask = nil
        videoStartupTask?.cancel()
        videoStartupTask = nil
        liveFallbackURLs = []
        videoFallbackURLs = []
        clearPreparedPlayers()
        detachActivePlayerObservers()
        player.pause()
        player.replaceCurrentItem(with: nil)
        loadedItemID = "live_" + room.id
        loadedFeedItem = nil
        loadedPlaybackURL = nil
        loadedLiveRoom = room
        isBehindLive = false
        supportsTimeshift = false
        usedLivePreload = false
        livePreloadHadFrame = false
        fixtureBufferingOverride = false
        fixturePlaybackFailure = false
        isBuffering = false
        hasReadyMedia = false
        playbackError = nil
        loadStartedAt = nil
        let urls = room.orderedHLSURLs
        guard let url = urls.first else {
            replaceActivePlayer(with: AVPlayer())
            isPlaying = false
            return
        }
        if let prepared = TVLiveWarmController.shared.take(
            roomID: room.id,
            source: url
        ) {
            usedLivePreload = true
            livePreloadHadFrame = prepared.hasFrame
            liveFallbackURLs = urls.filter {
                $0 != prepared.source
            }
            prepared.player.volume = 1
            replaceActivePlayer(with: prepared.player)
            observeStatus(of: prepared.player)
            duration = 0
            currentTime = 0
            hasReadyMedia = prepared.player.currentItem?.status
                == .readyToPlay
            if autoplay {
                prepared.player.play()
                isPlaying = true
            } else {
                prepared.player.pause()
                isPlaying = false
            }
            if !hasReadyMedia, let item = prepared.player.currentItem {
                armLiveStartupTimeout(item: item)
            }
            return
        }
        if url.host == "example.invalid" {
            replaceActivePlayer(with: AVPlayer())
            isBuffering = false
            isPlaying = autoplay
            hasReadyMedia = true
            return
        }
        liveFallbackURLs = Array(urls.dropFirst())
        startLiveSource(url, autoplay: autoplay)
    }

    private func startLiveSource(_ url: URL, autoplay: Bool) {
        let headers = DouyinLivePlaybackHeaders.values(
            webRID: loadedLiveRoom?.webRID ?? ""
        )
        let asset = AVURLAsset(
            url: url,
            options: ["AVURLAssetHTTPHeaderFieldsKey": headers]
        )
        let playerItem = AVPlayerItem(asset: asset)
        playerItem.preferredForwardBufferDuration = 8
        let livePlayer = AVPlayer(playerItem: playerItem)
        livePlayer.actionAtItemEnd = .pause
        livePlayer.automaticallyWaitsToMinimizeStalling = true
        replaceActivePlayer(with: livePlayer)
        observeStatus(of: livePlayer)
        duration = 0
        currentTime = 0
        if autoplay {
            player.play()
            isPlaying = true
        }
        armLiveStartupTimeout(item: playerItem)
    }

    private func armLiveStartupTimeout(item: AVPlayerItem) {
        liveStartupTask?.cancel()
        liveStartupTask = Task { [weak self, weak item] in
            try? await Task.sleep(for: .seconds(8))
            guard
                !Task.isCancelled,
                let self,
                let item,
                self.loadedLiveRoom != nil,
                self.player.currentItem === item,
                !self.hasReadyMedia,
                self.playbackError == nil
            else {
                return
            }
            if !self.playNextLiveFallback() {
                self.hasReadyMedia = false
                self.isBuffering = false
                self.playbackError = "直播线路连接超时，请重新连接"
            }
        }
    }

    @discardableResult
    private func playNextLiveFallback() -> Bool {
        guard !liveFallbackURLs.isEmpty else { return false }
        liveStartupTask?.cancel()
        liveStartupTask = nil
        playbackError = nil
        hasReadyMedia = false
        isBuffering = true
        let next = liveFallbackURLs.removeFirst()
        startLiveSource(next, autoplay: true)
        return true
    }

    private func startVideoSource(_ url: URL, autoplay: Bool) {
        videoStartupTask?.cancel()
        videoStartupTask = nil
        loadedPlaybackURL = url
        playbackError = nil
        hasReadyMedia = false
        isBuffering = true
        currentTime = 0
        let nextPlayer = makeVideoPlayer(
            source: PlaybackSource(
                itemID: loadedItemID ?? "",
                url: url
            ),
            preferredForwardBufferDuration: 0,
            muted: false
        )
        replaceActivePlayer(with: nextPlayer)
        observeStatus(of: nextPlayer)
        installEndObserver(for: nextPlayer)
        if autoplay {
            nextPlayer.play()
            isPlaying = true
        }
        armVideoStartupTimeout()
    }

    @discardableResult
    private func playNextVideoFallback() -> Bool {
        guard !videoFallbackURLs.isEmpty else { return false }
        let next = videoFallbackURLs.removeFirst()
        startVideoSource(next, autoplay: true)
        return true
    }

    private func armVideoStartupTimeout() {
        videoStartupTask?.cancel()
        guard
            loadedLiveRoom == nil,
            player.currentItem?.status != .readyToPlay
        else {
            return
        }
        let expectedPlayer = player
        videoStartupTask = Task { [weak self, weak expectedPlayer] in
            try? await Task.sleep(for: .seconds(10))
            guard
                !Task.isCancelled,
                let self,
                let expectedPlayer,
                self.player === expectedPlayer,
                self.loadedLiveRoom == nil,
                !self.hasReadyMedia,
                self.playbackError == nil
            else {
                return
            }
            if self.playNextVideoFallback() {
                return
            }
            self.isBuffering = false
            self.playbackError = "视频加载超时，请重试"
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
            let urls = loadedFeedItem.playbackURLs(
                maxResolution: nil
            )
            load(
                loadedFeedItem,
                playbackURL: urls.first ?? loadedPlaybackURL,
                fallbackPlaybackURLs: Array(urls.dropFirst())
            )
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

    private func observeStatus(of observedPlayer: AVPlayer) {
        guard let item = observedPlayer.currentItem else { return }
        itemStatusObservation = item.observe(\.status, options: [.initial, .new]) { [weak self, weak observedPlayer] item, _ in
            Task { @MainActor [weak self] in
                guard
                    let self,
                    let observedPlayer,
                    self.player === observedPlayer,
                    self.player.currentItem === item
                else {
                    return
                }
                guard !self.fixturePlaybackFailure else {
                    self.isBuffering = false
                    return
                }
                if item.status == .failed {
                    self.hasReadyMedia = false
                    if self.loadedLiveRoom != nil {
                        if !self.playNextLiveFallback() {
                            self.isBuffering = false
                            self.playbackError = "直播线路暂时无法播放，请重试"
                        }
                    } else if !self.playNextVideoFallback() {
                        self.isBuffering = false
                        self.playbackError = item.error?.localizedDescription ?? "视频加载失败"
                    }
                } else if item.status == .readyToPlay {
                    self.liveStartupTask?.cancel()
                    self.liveStartupTask = nil
                    self.videoStartupTask?.cancel()
                    self.videoStartupTask = nil
                    self.hasReadyMedia = true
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
        let target = min(max(0, currentTime + seconds), duration > 0 ? duration : .greatestFiniteMagnitude)
        guard player.currentItem != nil else {
            currentTime = target
            return
        }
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
