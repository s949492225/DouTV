import XCTest
@testable import DouTVCore

final class PlayerStateTests: XCTestCase {
    func testRemoteMapUsesTenSecondSeeks() {
        let map = RemoteCommandMap()
        XCTAssertEqual(map.command(for: .left), .seekBackward(seconds: 10))
        XCTAssertEqual(map.command(for: .right), .seekForward(seconds: 10))
        XCTAssertEqual(map.command(for: .playPause), .togglePlayback)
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

    func testMenuDismissesVisibleControls() {
        var state = PlayerState()
        state.apply(.dismiss)
        XCTAssertFalse(state.controlsVisible)
    }
}
