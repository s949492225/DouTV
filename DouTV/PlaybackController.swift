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
    @Published private(set) var bufferedTime: Double = 0
    @Published private(set) var transport = PlaybackTransportState()
    @Published private(set) var isBuffering = false
    @Published private(set) var hasReadyMedia = false
    @Published private(set) var playbackError: String?
    @Published private(set) var isBehindLive = false
    @Published private(set) var supportsTimeshift = false
    private(set) var usedLivePreload = false
    private(set) var livePreloadHadFrame = false

    var hasPlaybackProgress: Bool {
        player.currentItem != nil
            && displayTime.isFinite
            && displayTime > 0.25
    }

    var currentVideoItemID: String? {
        loadedLiveRoom == nil ? loadedItemID : nil
    }

    var displayTime: Double {
        if transport.isVisible, transport.displayTime.isFinite {
            return transport.displayTime
        }
        return currentTime.isFinite ? currentTime : 0
    }

    var transportPhase: PlaybackTransportPhase {
        transport.phase
    }

    var isTransportBusy: Bool {
        seekQueue.isBusy
            || transport.isSeekInFlight
            || transport.isSettling
            || transport.isInteractiveScrubActive
    }

    var tapSeekStep: Double {
        PlaybackSeekPolicy.tapStep(
            duration: effectiveDuration,
            isFinite: effectiveDuration.isFinite
        )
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
    private var loadedLiveQualityKey: String?
    private var liveFallbackURLs: [URL] = []
    private var liveStartupTask: Task<Void, Never>?
    private var videoFallbackURLs: [URL] = []
    private var videoStartupTask: Task<Void, Never>?
    private var preparedPlayers: [String: PreparedPlayback] = [:]
    private var preferredPreparedSources: [PlaybackSource] = []
    private var preparedPlayerPreparationTask: Task<Void, Never>?
    private var preparedPlayerGeneration = 0
    private var memoryWarningCancellable: AnyCancellable?
    private var seekQueue = PlaybackSeekQueue()
    private var seekGeneration = 0
    private var seekResumePlayback = false
    private var seekResumeRate: Float = 1
    private var settleTask: Task<Void, Never>?
    private var playbackRate: Float = 1
    private var fixtureBufferingOverride = false
    private var fixturePlaybackFailure = false
    private var loadStartedAt: TimeInterval?
    private let observesPreparedPlaybackFailures: Bool

    private struct PreparedPlayback {
        let source: PlaybackSource
        let player: AVPlayer
        let preparedAt: Date
        let retryCount: Int
        var preferredForwardBufferDuration: TimeInterval
        var prerollWhenReady: Bool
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

    init(observesPreparedPlaybackFailures: Bool = true) {
        self.observesPreparedPlaybackFailures =
            observesPreparedPlaybackFailures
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
        settleTask?.cancel()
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
        resetTransport(forItemDuration: item.duration)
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
        bufferedTime = 0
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
        preparedPlayerPreparationTask?.cancel()
        preparedPlayerPreparationTask = nil
        preparedPlayerGeneration &+= 1
        let generation = preparedPlayerGeneration
        var seen = Set<String>()
        let candidates = sources.filter {
            $0 != currentSource
                && $0.url.host != "example.invalid"
                && seen.insert($0.itemID).inserted
        }
        preferredPreparedSources = candidates
        let window = Array(
            candidates.prefix(maximumPreparedPlayers)
        )
        guard let next = window.first else { return }
        installPreparedPlayer(
            source: next,
            index: 0
        )
        let deferred = Array(window.dropFirst())
        guard !deferred.isEmpty else { return }
        preparedPlayerPreparationTask = Task { @MainActor [weak self] in
            for (offset, source) in deferred.enumerated() {
                if offset > 0 {
                    try? await Task.sleep(for: .milliseconds(16))
                }
                guard let self, !Task.isCancelled else { return }
                while self.isPlaying,
                      (!self.hasReadyMedia || self.isBuffering),
                      self.playbackError == nil,
                      !Task.isCancelled {
                    try? await Task.sleep(for: .milliseconds(100))
                    guard generation == self.preparedPlayerGeneration else {
                        return
                    }
                }
                guard
                    generation == self.preparedPlayerGeneration,
                    self.preferredPreparedSources.contains(source),
                    self.preparedPlayers.count
                        < self.maximumPreparedPlayers
                else {
                    continue
                }
                self.installPreparedPlayer(
                    source: source,
                    index: offset + 1
                )
            }
            if let self,
               generation == self.preparedPlayerGeneration {
                self.preparedPlayerPreparationTask = nil
            }
        }
    }

    private func installPreparedPlayer(
        source: PlaybackSource,
        index: Int
    ) {
        if var prepared = preparedPlayers[source.itemID],
           prepared.source == source {
            guard index == 0, !prepared.prerollWhenReady else {
                return
            }
            prepared.observation?.invalidate()
            prepared.preferredForwardBufferDuration = 0
            prepared.prerollWhenReady = true
            prepared.player.currentItem?.preferredForwardBufferDuration = 0
            prepared.observation = observePreparedReadiness(
                of: prepared.player,
                source: source,
                retryCount: prepared.retryCount,
                prerollWhenReady: true
            )
            preparedPlayers[source.itemID] = prepared
            return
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
                    guard self.observesPreparedPlaybackFailures else {
                        return
                    }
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
            maximumPreparedPlayers > 0,
            let previous = preparedPlayers[source.itemID],
            previous.source == source
        else {
            return
        }
        guard previousRetryCount < 1 else {
            discardPreparedPlayer(forItemID: source.itemID)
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
        preparedPlayerGeneration &+= 1
        preparedPlayerPreparationTask?.cancel()
        preparedPlayerPreparationTask = nil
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
                    if !self.isTransportBusy {
                        self.isPlaying = player.rate > 0
                    }
                    return
                }
                let seconds = time.seconds
                if seconds.isFinite, !self.transport.freezesPlayerClock {
                    self.currentTime = max(0, seconds)
                }
                let itemDuration = player.currentItem?.duration.seconds ?? 0
                if itemDuration.isFinite, itemDuration > 0 {
                    self.duration = itemDuration
                }
                self.bufferedTime = self.currentBufferedEnd
                self.transport.playerTimeDidAdvance(
                    self.currentTime,
                    duration: self.duration,
                    bufferedTime: self.bufferedTime
                )
                self.updateLiveEdge(currentTime: self.currentTime)
                if !self.isTransportBusy {
                    self.isPlaying = player.rate > 0
                }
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

    func loadLive(
        _ room: DouyinLiveRoom,
        autoplay: Bool = true,
        preferredQualityKey: String? = nil
    ) {
        liveStartupTask?.cancel()
        liveStartupTask = nil
        videoStartupTask?.cancel()
        videoStartupTask = nil
        liveFallbackURLs = []
        videoFallbackURLs = []
        clearPreparedPlayers()
        detachActivePlayerObservers()
        player.pause()
        resetTransport(forItemDuration: 0)
        player.replaceCurrentItem(with: nil)
        loadedItemID = "live_" + room.id
        loadedFeedItem = nil
        loadedPlaybackURL = nil
        loadedLiveRoom = room
        loadedLiveQualityKey = preferredQualityKey
        isBehindLive = false
        supportsTimeshift = false
        usedLivePreload = false
        livePreloadHadFrame = false
        fixtureBufferingOverride = false
        fixturePlaybackFailure = false
        isBuffering = false
        hasReadyMedia = false
        playbackError = nil
        currentTime = 0
        duration = 0
        bufferedTime = 0
        loadStartedAt = nil
        let urls = room.orderedQualityOptions(
            preferredKey: preferredQualityKey
        ).map(\.url)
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
        resetTransport(forItemDuration: 0)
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
        bufferedTime = 0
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
        resetTransport(forItemDuration: duration)
        loadedPlaybackURL = url
        playbackError = nil
        hasReadyMedia = false
        isBuffering = true
        currentTime = 0
        bufferedTime = 0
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
        let shouldPlay = !isPlaying
        if isTransportBusy {
            isPlaying = shouldPlay
            seekResumePlayback = shouldPlay
            seekResumeRate = playbackRate
            return
        }
        if !shouldPlay {
            player.pause()
            isPlaying = false
        } else {
            if displayTime >= effectiveDuration - 0.25,
               effectiveDuration > 0 {
                requestSeek(
                    to: 0,
                    kind: .committed,
                    input: .programmatic,
                    resumePlayback: true
                )
                return
            }
            player.playImmediately(atRate: playbackRate)
            isPlaying = true
        }
    }

    func pause() {
        if isTransportBusy {
            seekResumePlayback = false
        }
        player.pause()
        isPlaying = false
    }

    func resume() {
        guard loadedItemID != nil else { return }
        guard player.currentItem != nil else {
            if loadedPlaybackURL?.host == "example.invalid" {
                isPlaying = true
            }
            return
        }
        if isTransportBusy {
            seekResumePlayback = true
            seekResumeRate = playbackRate
            isPlaying = true
            return
        }
        player.playImmediately(atRate: playbackRate)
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
        requestSeek(
            to: 0,
            kind: .committed,
            input: .programmatic,
            resumePlayback: true
        )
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
            loadLive(
                loadedLiveRoom,
                preferredQualityKey: loadedLiveQualityKey
            )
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
                    self.updateBufferedTime()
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
        requestSeek(
            to: displayTime + seconds,
            kind: .committed,
            input: .programmatic
        )
    }

    func seek(to seconds: Double) {
        if loadedLiveRoom != nil {
            performImmediateLiveSeek(to: seconds)
            return
        }
        requestSeek(
            to: seconds,
            kind: .committed,
            input: .programmatic
        )
    }

    func seekToLiveEdge() {
        guard loadedLiveRoom != nil, let item = player.currentItem else { return }
        let edge = Self.latestSeekableEnd(for: item)
        guard edge.isFinite, edge > 0 else { return }
        performImmediateLiveSeek(to: edge)
        isBehindLive = false
    }

    func setRate(_ rate: Float) {
        playbackRate = rate
        if isTransportBusy {
            seekResumeRate = rate
            isPlaying = rate > 0
            seekResumePlayback = rate > 0
            return
        }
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

    func setPreferredRate(_ rate: Float) {
        playbackRate = rate
        if isTransportBusy {
            seekResumeRate = rate
        }
    }

    func showTransport() {
        transport.show(
            at: displayTime,
            duration: effectiveDuration
        )
    }

    func hideTransport() {
        cancelInteractiveScrub()
        transport.hide()
    }

    func beginInteractiveScrub() {
        guard !transport.isInteractiveScrubActive else { return }
        captureResumeStateIfNeeded()
        player.pause()
        transport.beginInteractiveScrub(at: displayTime)
    }

    func updateInteractiveScrub(to targetTime: TimeInterval) {
        transport.updateInteractiveScrub(to: targetTime)
    }

    func previewSeek(to targetTime: TimeInterval) {
        guard transport.isInteractiveScrubActive else { return }
        transport.updateInteractiveScrub(to: targetTime)
        requestSeek(
            to: targetTime,
            kind: .preview,
            input: .touchPan
        )
    }

    func commitInteractiveScrub(to targetTime: TimeInterval) {
        transport.updateInteractiveScrub(to: targetTime)
        transport.endInteractiveScrub()
        requestSeek(
            to: targetTime,
            kind: .committed,
            input: .touchPan
        )
    }

    func cancelInteractiveScrub() {
        guard transport.isInteractiveScrubActive else { return }
        transport.endInteractiveScrub()
        seekQueue.cancelPendingPreviews()
        if !seekQueue.isBusy {
            finishSeekInteraction()
        }
    }

    private func requestSeek(
        to requestedTime: TimeInterval,
        kind: PlaybackSeekKind,
        input: PlaybackSeekInput,
        resumePlayback: Bool? = nil
    ) {
        let target = clampedTime(requestedTime)
        transport.updateSeekTarget(to: target)

        guard
            loadedLiveRoom == nil,
            player.currentItem != nil
        else {
            currentTime = target
            return
        }

        settleTask?.cancel()
        settleTask = nil
        if !isTransportBusy {
            captureResumeStateIfNeeded()
        }
        if let resumePlayback {
            seekResumePlayback = resumePlayback
            seekResumeRate = playbackRate
        }
        player.pause()

        let request = PlaybackSeekRequest(
            targetTime: target,
            tolerance: PlaybackSeekPolicy.tolerance(for: kind),
            kind: kind,
            input: input
        )
        if let started = seekQueue.submit(request) {
            startActiveSeek(started)
        }
    }

    private func startActiveSeek(_ request: PlaybackSeekRequest) {
        guard let item = player.currentItem else {
            finishFinishedSeek(
                request,
                actualTime: request.targetTime,
                generation: seekGeneration,
                expectedItem: nil
            )
            return
        }
        let expectedPlayer = player
        let generation = seekGeneration
        let tolerance = CMTime(
            seconds: request.tolerance,
            preferredTimescale: 600
        )
        transport.beginSeek(to: request.targetTime)
        expectedPlayer.seek(
            to: CMTime(
                seconds: request.targetTime,
                preferredTimescale: 600
            ),
            toleranceBefore: tolerance,
            toleranceAfter: tolerance
        ) { [weak self, weak expectedPlayer, weak item] _ in
            Task { @MainActor [weak self, weak expectedPlayer, weak item] in
                guard
                    let self,
                    let expectedPlayer,
                    generation == self.seekGeneration,
                    self.player === expectedPlayer,
                    expectedPlayer.currentItem === item
                else {
                    return
                }
                let actual = expectedPlayer.currentTime().seconds
                self.finishFinishedSeek(
                    request,
                    actualTime: actual.isFinite
                        ? actual
                        : request.targetTime,
                    generation: generation,
                    expectedItem: item
                )
            }
        }
    }

    private func finishFinishedSeek(
        _ request: PlaybackSeekRequest,
        actualTime: TimeInterval,
        generation: Int,
        expectedItem: AVPlayerItem?
    ) {
        guard generation == seekGeneration else { return }
        if let expectedItem, player.currentItem !== expectedItem {
            return
        }
        guard seekQueue.activeRequest == request else {
            return
        }

        let next = seekQueue.finishActive()
        let landed = clampedTime(actualTime)
        currentTime = landed
        transport.playerSeekCompleted(
            at: landed,
            nextTargetTime: next?.targetTime
        )
        updateBufferedTime()

        if let next {
            startActiveSeek(next)
            return
        }
        guard !transport.isInteractiveScrubActive else { return }
        scheduleSeekSettlement(generation: generation)
    }

    private func scheduleSeekSettlement(generation: Int) {
        settleTask?.cancel()
        settleTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(90))
            guard
                !Task.isCancelled,
                let self,
                generation == self.seekGeneration,
                !self.seekQueue.isBusy,
                !self.transport.isInteractiveScrubActive
            else {
                return
            }
            self.transport.finishSettling()
            self.finishSeekInteraction()
        }
    }

    private func finishSeekInteraction() {
        transport.finishSettling()
        if seekResumePlayback, player.currentItem != nil {
            player.playImmediately(atRate: seekResumeRate)
            isPlaying = true
        } else if player.currentItem != nil {
            player.pause()
            isPlaying = false
        }
        seekResumePlayback = false
    }

    private func captureResumeStateIfNeeded() {
        guard !isTransportBusy else { return }
        seekResumePlayback = isPlaying
        seekResumeRate = playbackRate
    }

    private func performImmediateLiveSeek(to seconds: Double) {
        let target = clampedTime(seconds)
        currentTime = target
        player.seek(
            to: CMTime(seconds: target, preferredTimescale: 600),
            toleranceBefore: .zero,
            toleranceAfter: .zero
        )
    }

    private func resetTransport(forItemDuration itemDuration: Double) {
        seekGeneration &+= 1
        settleTask?.cancel()
        settleTask = nil
        seekQueue.cancelAll()
        seekResumePlayback = false
        seekResumeRate = playbackRate
        transport.reset()
        transport.playerTimeDidAdvance(
            0,
            duration: itemDuration,
            bufferedTime: 0
        )
    }

    private var effectiveDuration: Double {
        if duration.isFinite, duration > 0 {
            return duration
        }
        return max(0, loadedFeedItem?.duration ?? 0)
    }

    private func clampedTime(_ time: TimeInterval) -> TimeInterval {
        guard time.isFinite else { return 0 }
        let value = max(0, time)
        return effectiveDuration > 0
            ? min(value, effectiveDuration)
            : value
    }

    private var currentBufferedEnd: Double {
        guard let item = player.currentItem else { return 0 }
        return item.loadedTimeRanges
            .map(\.timeRangeValue)
            .map(CMTimeRangeGetEnd)
            .compactMap { time in
                let seconds = time.seconds
                return seconds.isFinite ? seconds : nil
            }
            .max() ?? 0
    }

    private func updateBufferedTime() {
        bufferedTime = currentBufferedEnd
        transport.playerTimeDidAdvance(
            currentTime,
            duration: effectiveDuration,
            bufferedTime: bufferedTime
        )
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
