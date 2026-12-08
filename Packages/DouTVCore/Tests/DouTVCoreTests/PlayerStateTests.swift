import XCTest
@testable import DouTVCore

final class PlayerStateTests: XCTestCase {
    func testRemoteMapUsesVerticalFeedNavigationAndHorizontalSeeking() {
        let map = RemoteCommandMap()
        XCTAssertEqual(map.command(for: .up), .previous)
        XCTAssertEqual(map.command(for: .down), .next)
        XCTAssertEqual(map.command(for: .left), .seekBackward(seconds: 15))
        XCTAssertEqual(map.command(for: .right), .seekForward(seconds: 15))
        XCTAssertEqual(map.command(for: .select), .revealControls)
        XCTAssertEqual(map.command(for: .playPause), .refreshFeed)
    }

    func testControlsOnlyHideWhilePlaying() {
        var state = PlayerState()
        state.apply(.hideControls)
        XCTAssertTrue(state.controlsVisible)

        state.playingDidChange(true)
        state.apply(.hideControls)
        XCTAssertFalse(state.controlsVisible)

        state.apply(.revealControls)
        XCTAssertTrue(state.controlsVisible)
    }

    func testRefreshFeedShowsControlsWithoutTogglingPlayback() {
        var state = PlayerState()
        state.playingDidChange(true)
        state.dismissControls()

        state.apply(.refreshFeed)

        XCTAssertTrue(state.isPlaying)
        XCTAssertTrue(state.controlsVisible)
    }

    func testSeekingDoesNotRevealHiddenControls() {
        var state = PlayerState()
        state.playingDidChange(true)
        state.dismissControls()

        state.apply(.seekForward(seconds: 15))
        XCTAssertFalse(state.controlsVisible)

        state.apply(.seekBackward(seconds: 15))
        XCTAssertFalse(state.controlsVisible)
    }

    func testPagingPreservesHiddenPlaybackControls() {
        var state = PlayerState()
        state.dismissControls()
        state.playingDidChange(true, revealingControls: false)

        state.apply(.next)
        XCTAssertFalse(state.controlsVisible)

        state.apply(.previous)
        XCTAssertFalse(state.controlsVisible)
    }

    func testPlaybackReloadCanPreserveHiddenControls() {
        var state = PlayerState()
        state.dismissControls()

        state.playingDidChange(true, revealingControls: false)

        XCTAssertTrue(state.isPlaying)
        XCTAssertFalse(state.controlsVisible)
    }

    func testMenuDismissesVisibleControls() {
        var state = PlayerState()
        state.apply(.dismiss)
        XCTAssertFalse(state.controlsVisible)
    }

    func testExplicitFocusExitDismissesControlsEvenWhilePaused() {
        var state = PlayerState()
        state.dismissControls()
        XCTAssertFalse(state.controlsVisible)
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
