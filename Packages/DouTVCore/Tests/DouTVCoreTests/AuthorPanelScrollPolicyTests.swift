import DouTVCore
import XCTest

final class AuthorPanelScrollPolicyTests: XCTestCase {
    func testTopRowCurrentWorkKeepsAuthorHeaderVisible() {
        XCTAssertEqual(
            TVAuthorPanelScrollPolicy.destination(
                currentWorkID: "a",
                workIDs: ["a", "b", "c", "d"]
            ),
            .header
        )
        XCTAssertEqual(
            TVAuthorPanelScrollPolicy.destination(
                currentWorkID: "b",
                workIDs: ["a", "b", "c", "d"]
            ),
            .header
        )
    }

    func testDeeperCurrentWorkScrollsTheWorkIntoTheViewport() {
        XCTAssertEqual(
            TVAuthorPanelScrollPolicy.destination(
                currentWorkID: "c",
                workIDs: ["a", "b", "c", "d"]
            ),
            .work("c")
        )
    }

    func testMissingCurrentWorkFallsBackToExistingFocusFlow() {
        XCTAssertNil(
            TVAuthorPanelScrollPolicy.destination(
                currentWorkID: nil,
                workIDs: ["a", "b"]
            )
        )
        XCTAssertNil(
            TVAuthorPanelScrollPolicy.destination(
                currentWorkID: "missing",
                workIDs: ["a", "b"]
            )
        )
    }
}
