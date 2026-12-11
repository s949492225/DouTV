import XCTest
@testable import DouTVCore

final class TVRouteFocusStackTests: XCTestCase {
    func testOnlyTopRouteIsActiveAndReceivesFocusUpdates() {
        var stack = TVRouteFocusStack()
        let root = stack.reset(
            to: "root.profile",
            focusScopeID: "profile.scope",
            lastFocusedControlID: "metric.followers"
        )
        let relations = stack.push(
            routeID: "relations.followers",
            focusScopeID: "relations.scope"
        )

        XCTAssertFalse(stack.isActive(root))
        XCTAssertTrue(stack.isActive(relations))
        XCTAssertFalse(
            stack.updateFocus(for: root, controlID: "metric.following")
        )
        XCTAssertTrue(
            stack.updateFocus(for: relations, controlID: "user.42")
        )
        XCTAssertEqual(
            stack.activeNode?.lastFocusedControlID,
            "user.42"
        )
    }

    func testPushAndPopRestoreSavedLogicalFocusAndInvalidateOldToken() {
        var stack = TVRouteFocusStack()
        _ = stack.reset(
            to: "root.profile",
            focusScopeID: "profile.scope"
        )
        let relations = stack.push(
            routeID: "relations.followers",
            focusScopeID: "relations.scope"
        )
        stack.updateFocus(for: relations, controlID: "user.9")
        let author = stack.push(
            routeID: "author.playback",
            focusScopeID: "author.scope"
        )

        XCTAssertFalse(stack.isActive(relations))
        XCTAssertTrue(stack.isActive(author))

        let result = stack.pop(matching: author)

        XCTAssertEqual(result?.popped.routeID, "author.playback")
        XCTAssertEqual(result?.restored?.routeID, "relations.followers")
        XCTAssertEqual(
            result?.restored?.lastFocusedControlID,
            "user.9"
        )
        XCTAssertEqual(
            stack.activeNode?.lastFocusedControlID,
            "user.9"
        )
        XCTAssertFalse(stack.isActive(author))
        XCTAssertFalse(stack.isActive(relations))
        XCTAssertTrue(stack.isActive(result!.restored!.token))
    }

    func testPopRejectsStaleInstanceAndAdvancesGeneration() throws {
        var stack = TVRouteFocusStack()
        _ = stack.reset(
            to: "root.profile",
            focusScopeID: "profile.scope"
        )
        let staleRelations = stack.push(
            routeID: "relations.following",
            focusScopeID: "relations.scope"
        )
        let author = stack.push(
            routeID: "author.playback",
            focusScopeID: "author.scope"
        )
        let pop = try XCTUnwrap(stack.pop(matching: author))
        let restored = try XCTUnwrap(pop.restored)

        XCTAssertGreaterThan(
            restored.focusRestorationGeneration,
            staleRelations.generation
        )
        XCTAssertNil(stack.pop(matching: staleRelations))
        XCTAssertFalse(stack.isActive(staleRelations))
        XCTAssertTrue(stack.isActive(restored.token))
    }
}
