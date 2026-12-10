import XCTest
@testable import DouTVCore

final class PlayerStateTests: XCTestCase {
    func testRemoteMapUsesVerticalPagingAndHorizontalFocusNavigation() {
        let map = RemoteCommandMap()
        XCTAssertEqual(map.command(for: .up), .previous)
        XCTAssertEqual(map.command(for: .down), .next)
        XCTAssertEqual(map.command(for: .left), .focusLeading)
        XCTAssertEqual(map.command(for: .right), .focusTrailing)
        XCTAssertEqual(map.command(for: .select), .revealControls)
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

    func testPlaybackScrubberMapsTrackTranslationToSeekDelta() {
        XCTAssertEqual(
            PlaybackScrubber.seekDelta(
                horizontalTranslation: 300,
                trackWidth: 1_800,
                duration: 120
            ),
            20
        )
        XCTAssertEqual(
            PlaybackScrubber.seekDelta(
                horizontalTranslation: -150,
                trackWidth: 1_800,
                duration: 120
            ),
            -10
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
            50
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
                duration: 120,
                sensitivity: PlaybackScrubber.tvOSDragSensitivity
            ),
            40
        )
        XCTAssertEqual(
            PlaybackScrubber.seekTarget(
                startTime: 20,
                horizontalTranslation: 1_800,
                trackWidth: 1_800,
                duration: 120,
                sensitivity: PlaybackScrubber.tvOSDragSensitivity
            ),
            80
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
