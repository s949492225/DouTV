import XCTest
@testable import DouTVCore

final class PlayerStateTests: XCTestCase {
    func testRemoteMapUsesVerticalPagingAndHorizontalFocusNavigation() {
        let map = RemoteCommandMap()
        XCTAssertEqual(map.command(for: .up), .next)
        XCTAssertEqual(map.command(for: .down), .previous)
        XCTAssertNil(map.command(for: .left))
        XCTAssertEqual(map.command(for: .right), .focusTrailing)
        XCTAssertEqual(
            map.command(for: .select),
            .revealControlsPausingPlayback
        )
        XCTAssertEqual(map.command(for: .playPause), .refreshFeed)
    }

    func testProgressDefaultsHiddenAndExplicitlyHidesWhilePaused() {
        var state = PlayerState()
        XCTAssertFalse(state.progressVisible)

        state.apply(.hideControls)
        XCTAssertFalse(state.progressVisible)

        state.playingDidChange(false)
        state.apply(.revealControls)
        XCTAssertTrue(state.progressVisible)

        state.apply(.hideControls)
        XCTAssertFalse(state.progressVisible)
    }

    func testSelectRevealsProgressAndPausesPlayback() {
        var state = PlayerState()
        state.playingDidChange(true)

        state.apply(.revealControlsPausingPlayback)

        XCTAssertFalse(state.isPlaying)
        XCTAssertTrue(state.progressVisible)
    }

    func testRefreshFeedPreservesProgressVisibility() {
        var state = PlayerState()
        state.playingDidChange(true)

        state.apply(.refreshFeed)

        XCTAssertTrue(state.isPlaying)
        XCTAssertFalse(state.progressVisible)

        state.apply(.revealControls)
        state.apply(.refreshFeed)
        XCTAssertTrue(state.progressVisible)
    }

    func testSeekingDoesNotRevealHiddenProgress() {
        var state = PlayerState()
        state.playingDidChange(true)
        state.dismissControls()

        state.apply(.seekForward(seconds: 15))
        XCTAssertFalse(state.progressVisible)

        state.apply(.seekBackward(seconds: 15))
        XCTAssertFalse(state.progressVisible)
    }

    func testPagingPreservesHiddenProgress() {
        var state = PlayerState()
        state.playingDidChange(true, revealingControls: false)

        state.apply(.next)
        XCTAssertFalse(state.progressVisible)

        state.apply(.previous)
        XCTAssertFalse(state.progressVisible)
    }

    func testPlaybackReloadPreservesHiddenProgressByDefault() {
        var state = PlayerState()
        state.playingDidChange(true)

        XCTAssertTrue(state.isPlaying)
        XCTAssertFalse(state.progressVisible)
    }

    func testMenuDismissesVisibleProgress() {
        var state = PlayerState()
        state.apply(.revealControls)
        state.apply(.dismiss)
        XCTAssertFalse(state.progressVisible)
    }

    func testTogglePlaybackPreservesProgressVisibility() {
        var state = PlayerState()
        state.playingDidChange(true)
        state.apply(.togglePlayback)
        XCTAssertFalse(state.isPlaying)
        XCTAssertFalse(state.progressVisible)

        state.apply(.revealControls)
        state.apply(.togglePlayback)
        XCTAssertTrue(state.isPlaying)
        XCTAssertTrue(state.progressVisible)
    }

    func testShortsAutoHidePolicyRequiresPlayingAndNoInteractionOrOverlay() {
        XCTAssertTrue(
            ShortsProgressTiming.shouldAutoHide(
                isPlaying: true,
                isInteracting: false,
                hasPresentedOverlay: false
            )
        )
        XCTAssertFalse(
            ShortsProgressTiming.shouldAutoHide(
                isPlaying: false,
                isInteracting: false,
                hasPresentedOverlay: false
            )
        )
        XCTAssertFalse(
            ShortsProgressTiming.shouldAutoHide(
                isPlaying: true,
                isInteracting: true,
                hasPresentedOverlay: false
            )
        )
        XCTAssertFalse(
            ShortsProgressTiming.shouldAutoHide(
                isPlaying: true,
                isInteracting: false,
                hasPresentedOverlay: true
            )
        )
        XCTAssertEqual(ShortsProgressTiming.autoHideSeconds, 5)
        XCTAssertEqual(ShortsProgressTiming.hintSeconds, 1.8)
    }

    func testShortsPlaybackFitsCompleteFrameRegardlessOfOrientation() {
        let presentation = ShortsVideoPresentationPolicy.presentation(
            authorDetailVisible: false
        )

        XCTAssertEqual(presentation, .fitCompleteFrame)
        XCTAssertTrue(presentation.preservesCompleteFrame)
        XCTAssertEqual(
            ShortsVideoPresentationPolicy.presentation(
                authorDetailVisible: true
            ),
            .fillAuthorBackdrop
        )
    }

    func testShortsRepeatByDefault() {
        XCTAssertEqual(
            ShortCompletionPolicy.action(autoAdvanceEnabled: false),
            .replayCurrent
        )
        XCTAssertEqual(
            ShortCompletionPolicy.action(autoAdvanceEnabled: true),
            .advanceToNext
        )
    }

    func testHoldSeekSpeedCyclesTwoThreeFourThenTwo() {
        var speed = HoldSeekSpeed()
        XCTAssertEqual(speed.value, 2)
        speed.advance()
        XCTAssertEqual(speed.value, 3)
        speed.advance()
        XCTAssertEqual(speed.value, 4)
        speed.advance()
        XCTAssertEqual(speed.value, 2)
    }

    func testDirectionalTapStepScalesWithVideoDuration() {
        XCTAssertEqual(
            PlaybackSeekPolicy.tapStep(duration: 12),
            1
        )
        XCTAssertEqual(
            PlaybackSeekPolicy.tapStep(duration: 24),
            2
        )
        XCTAssertEqual(
            PlaybackSeekPolicy.tapStep(duration: 48),
            3
        )
        XCTAssertEqual(
            PlaybackSeekPolicy.tapStep(duration: 90),
            5
        )
        XCTAssertEqual(
            PlaybackSeekPolicy.tapStep(duration: 240),
            10
        )
        XCTAssertEqual(
            PlaybackSeekPolicy.tapStep(duration: 600),
            15
        )
        XCTAssertEqual(
            PlaybackSeekPolicy.tapStep(duration: 20, isFinite: false),
            2
        )
    }

    func testSeekQueueKeepsOneFlightAndLatestTarget() {
        var queue = PlaybackSeekQueue()
        let first = PlaybackSeekRequest(
            targetTime: 10,
            tolerance: 0.25,
            kind: .committed,
            input: .directionalTap
        )
        let older = PlaybackSeekRequest(
            targetTime: 20,
            tolerance: 0.25,
            kind: .committed,
            input: .directionalTap
        )
        let latest = PlaybackSeekRequest(
            targetTime: 30,
            tolerance: 0.25,
            kind: .committed,
            input: .directionalTap
        )

        XCTAssertEqual(queue.submit(first), first)
        XCTAssertNil(queue.submit(older))
        XCTAssertNil(queue.submit(latest))
        XCTAssertEqual(queue.activeRequest?.targetTime, 10)
        XCTAssertEqual(queue.pendingRequest?.targetTime, 30)
        XCTAssertEqual(queue.finishActive()?.targetTime, 30)
        XCTAssertEqual(queue.activeRequest?.targetTime, 30)
        XCTAssertNil(queue.pendingRequest)
    }

    func testSeekQueueDropsLatePreviewBehindCommittedTarget() {
        var queue = PlaybackSeekQueue()
        let activePreview = PlaybackSeekRequest(
            targetTime: 10,
            tolerance: 0.75,
            kind: .preview,
            input: .touchPan
        )
        let final = PlaybackSeekRequest(
            targetTime: 40,
            tolerance: 0.25,
            kind: .committed,
            input: .touchPan
        )
        let latePreview = PlaybackSeekRequest(
            targetTime: 35,
            tolerance: 0.75,
            kind: .preview,
            input: .touchPan
        )

        XCTAssertNotNil(queue.submit(activePreview))
        XCTAssertNil(queue.submit(final))
        XCTAssertNil(queue.submit(latePreview))
        XCTAssertEqual(queue.pendingRequest, final)
        XCTAssertEqual(queue.finishActive(), final)
    }

    func testTransportFreezesPlayerClockUntilFinalSeekSettles() {
        var transport = PlaybackTransportState()
        transport.show(at: 12, duration: 60)
        XCTAssertEqual(transport.phase, .focused)
        XCTAssertEqual(transport.displayTime, 12)

        transport.beginInteractiveScrub(at: 12)
        transport.updateInteractiveScrub(to: 34)
        transport.playerTimeDidAdvance(
            13,
            duration: 60,
            bufferedTime: 45
        )
        XCTAssertEqual(transport.phase, .scrubbing)
        XCTAssertEqual(transport.displayTime, 34)
        XCTAssertEqual(transport.playerTime, 12)
        XCTAssertEqual(transport.bufferedTime, 45)

        transport.endInteractiveScrub()
        transport.beginSeek(to: 34)
        XCTAssertEqual(transport.phase, .seeking)

        transport.playerSeekCompleted(
            at: 33.8,
            nextTargetTime: nil
        )
        XCTAssertEqual(transport.phase, .settling)
        XCTAssertEqual(transport.displayTime, 33.8)

        transport.finishSettling()
        XCTAssertEqual(transport.phase, .focused)
        XCTAssertEqual(transport.displayTime, 33.8)
    }

    func testTransportHideCancelsPreviewWithoutRevealingControls() {
        var transport = PlaybackTransportState()
        transport.show(at: 20, duration: 40)
        transport.beginInteractiveScrub(at: 20)
        transport.updateInteractiveScrub(to: 30)
        transport.hide()

        XCTAssertEqual(transport.phase, .hidden)
        XCTAssertNil(transport.previewTime)
    }

    func testPlaybackScrubberMapsTrackTranslationToSeekDelta() {
        XCTAssertEqual(
            PlaybackScrubber.seekDelta(
                horizontalTranslation: 300,
                trackWidth: 1_800,
                duration: 120
            ),
            90 * pow(1.0 / 6.0, 1.45),
            accuracy: 0.000_001
        )
        XCTAssertEqual(
            PlaybackScrubber.seekDelta(
                horizontalTranslation: -150,
                trackWidth: 1_800,
                duration: 120
            ),
            -90 * pow(1.0 / 12.0, 1.45),
            accuracy: 0.000_001
        )
        XCTAssertEqual(
            PlaybackScrubber.seekDelta(
                horizontalTranslation: 300,
                trackWidth: 0,
                duration: 120
            ),
            0
        )
        XCTAssertEqual(
            PlaybackScrubber.seekTarget(
                startTime: 30,
                horizontalTranslation: 300,
                trackWidth: 1_800,
                duration: 120
            ),
            30 + 90 * pow(1.0 / 6.0, 1.45),
            accuracy: 0.000_001
        )
        XCTAssertEqual(
            PlaybackScrubber.seekTarget(
                startTime: 110,
                horizontalTranslation: 600,
                trackWidth: 1_800,
                duration: 120
            ),
            120
        )
        XCTAssertEqual(
            PlaybackScrubber.seekTarget(
                startTime: 5,
                horizontalTranslation: -600,
                trackWidth: 1_800,
                duration: 120
            ),
            0
        )
        XCTAssertEqual(
            PlaybackScrubber.seekTarget(
                startTime: 30,
                horizontalTranslation: 300,
                trackWidth: 1_800,
                duration: 120
            ),
            30 + 90 * pow(1.0 / 6.0, 1.45),
            accuracy: 0.000_001
        )
        XCTAssertEqual(
            PlaybackScrubber.seekTarget(
                startTime: 20,
                horizontalTranslation: 1_800,
                trackWidth: 1_800,
                duration: 120
            ),
            110
        )
        XCTAssertFalse(
            PlaybackScrubber.shouldCommit(
                startTime: 30,
                targetTime: 30 + PlaybackScrubber.minimumCommitDelta / 2
            )
        )
        XCTAssertTrue(
            PlaybackScrubber.shouldCommit(
                startTime: 30,
                targetTime: 30 + PlaybackScrubber.minimumCommitDelta
            )
        )
        XCTAssertEqual(
            PlaybackScrubber.seekTarget(
                startTime: 5,
                horizontalTranslation: 300,
                trackWidth: 1_800,
                duration: .infinity
            ),
            5
        )
    }
}
