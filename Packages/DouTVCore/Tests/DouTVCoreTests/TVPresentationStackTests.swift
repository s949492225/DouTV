import XCTest
@testable import DouTVCore

final class TVPresentationStackTests: XCTestCase {
    func testGlobalModalOutranksEverySidePanelDepth() {
        var stack = TVPresentationStack()
        stack.present(
            TVPresentationLayer(
                id: "comments",
                kind: .sidePanel,
                depth: 3,
                focusTarget: "comments.compose"
            )
        )
        stack.present(
            TVPresentationLayer(
                id: "login",
                kind: .globalModal,
                focusTarget: "login.qr"
            )
        )

        XCTAssertEqual(stack.focusOwner?.id, "login")
        XCTAssertFalse(stack.allowsPlaybackDirectionalCommands)
    }

    func testHigherSidePanelDepthOwnsAllFocus() {
        let stack = TVPresentationStack(
            layers: [
                TVPresentationLayer(
                    id: "author",
                    kind: .sidePanel,
                    depth: 1,
                    focusTarget: "author.following"
                ),
                TVPresentationLayer(
                    id: "relations",
                    kind: .sidePanel,
                    depth: 2,
                    focusTarget: "relations.first"
                )
            ]
        )

        XCTAssertEqual(stack.focusOwner?.id, "relations")
    }

    func testPageOverlayOwnsFocusAbovePlaybackControls() {
        let stack = TVPresentationStack(
            layers: [
                TVPresentationLayer(
                    id: "playback",
                    kind: .playback,
                    focusTarget: "video"
                ),
                TVPresentationLayer(
                    id: "controls",
                    kind: .playbackControls,
                    focusTarget: "controls.play"
                ),
                TVPresentationLayer(
                    id: "live-footer",
                    kind: .pageOverlay,
                    focusTarget: "footer.current"
                )
            ]
        )

        XCTAssertEqual(stack.focusOwner?.id, "live-footer")
        XCTAssertFalse(stack.allowsPlaybackDirectionalCommands)
    }

    func testPlaybackDirectionsRequirePlaybackAsFocusOwner() {
        var stack = TVPresentationStack()
        stack.present(
            TVPresentationLayer(
                id: "playback",
                kind: .playback,
                focusTarget: "video"
            )
        )

        XCTAssertTrue(stack.allowsPlaybackDirectionalCommands)

        stack.present(
            TVPresentationLayer(
                id: "controls",
                kind: .playbackControls,
                focusTarget: "controls.author"
            )
        )

        XCTAssertFalse(stack.allowsPlaybackDirectionalCommands)
    }

    func testDismissingTopmostLayerRestoresPreviousFocusOwner() {
        var stack = TVPresentationStack()
        stack.present(
            TVPresentationLayer(
                id: "playback",
                kind: .playback,
                focusTarget: "video"
            )
        )
        stack.present(
            TVPresentationLayer(
                id: "comments",
                kind: .sidePanel,
                focusTarget: "comments.compose"
            )
        )

        let dismissed = stack.dismissTopmost()

        XCTAssertEqual(dismissed?.id, "comments")
        XCTAssertEqual(stack.focusOwner?.id, "playback")
        XCTAssertTrue(stack.allowsPlaybackDirectionalCommands)
    }
}
